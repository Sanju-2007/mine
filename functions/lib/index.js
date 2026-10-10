"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.sendMailboxInvitation = exports.onMemberWrite = exports.onBlockCreated = exports.acceptMailboxInvitation = exports.changeMemberRole = exports.removeMember = exports.leaveRoom = exports.createRoom = exports.reviewJoinRequest = exports.submitJoinRequest = exports.cleanupDeletedAccount = exports.triggerSOS = exports.joinRoomWithInvite = exports.updateLocation = void 0;
const https_1 = require("firebase-functions/v2/https");
const app_1 = require("firebase-admin/app");
const firestore_1 = require("firebase-admin/firestore");
const admin = require("firebase-admin");
const functions = require("firebase-functions");
const crypto = require("crypto");
(0, app_1.initializeApp)();
const db = (0, firestore_1.getFirestore)();
/**
 * Update Location Cloud Function
 * Fans out the user's location to the incomingLocations feed of authorized room members.
 */
exports.updateLocation = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { latitude, longitude, accuracy, timestamp, batteryPercentage, isCharging, speed, heading, altitude } = req.body;
        if (latitude === undefined || longitude === undefined || accuracy === undefined) {
            // Empty coordinate update is treated as a request to clear all active feeds
            await clearFeeds(uid);
            res.status(200).send({ status: "success", message: "Sharing is inactive. Feeds cleared.", targetsUpdated: 0 });
            return;
        }
        // Sanity validation: reject impossible GPS data
        if (Math.abs(latitude) > 90 || Math.abs(longitude) > 180 || accuracy > 200) {
            res.status(400).send({ error: "Invalid coordinate values or accuracy threshold exceeded (~200m)" });
            return;
        }
        // 1. Query rooms where this user is active and sharingStatus == "sharing"
        const membersSnap = await db.collectionGroup("members")
            .where("uid", "==", uid)
            .where("sharingStatus", "==", "sharing")
            .get();
        const roomIds = membersSnap.docs.map(doc => doc.ref.parent.parent.id);
        // If user is not actively sharing in any rooms, clean up coordinates from any previous feeds
        if (roomIds.length === 0) {
            await clearFeeds(uid);
            res.status(200).send({ status: "success", message: "Sharing is inactive. Feeds cleared.", targetsUpdated: 0 });
            return;
        }
        // 2. Fetch list of members in those rooms
        const activeViewers = new Set();
        for (const roomId of roomIds) {
            const roomMembersSnap = await db.collection("rooms").doc(roomId).collection("members").get();
            roomMembersSnap.forEach(doc => {
                const memberUid = doc.id;
                if (memberUid !== uid) {
                    activeViewers.add(memberUid);
                }
            });
        }
        // 3. Perform mutual blocking filtering
        // Get users blocked by this user
        const blocksSnap = await db.collection("users").doc(uid).collection("blocks").get();
        const blockedUids = new Set(blocksSnap.docs.map(doc => doc.id));
        // Get users who have blocked this user
        const activeViewerList = Array.from(activeViewers);
        const blockerUids = new Set();
        if (activeViewerList.length > 0) {
            const blockRefs = activeViewerList.map(viewerId => db.collection("users").doc(viewerId).collection("blocks").doc(uid));
            const blockSnaps = await db.getAll(...blockRefs);
            blockSnaps.forEach(snap => {
                if (snap.exists) {
                    const viewerId = snap.ref.parent.parent.id;
                    blockerUids.add(viewerId);
                }
            });
        }
        // Exclude blocked accounts
        const authorizedViewers = activeViewerList.filter(viewerId => !blockedUids.has(viewerId) && !blockerUids.has(viewerId));
        // Sync current feeds: delete any feeds that are no longer authorized
        const existingFeeds = await db.collectionGroup("incomingLocations")
            .where("senderId", "==", uid)
            .get();
        const syncBatch = db.batch();
        const authorizedSet = new Set(authorizedViewers);
        existingFeeds.forEach(doc => {
            const viewerId = doc.ref.parent.parent.id;
            if (!authorizedSet.has(viewerId)) {
                syncBatch.delete(doc.ref);
            }
        });
        await syncBatch.commit();
        if (authorizedViewers.length === 0) {
            res.status(200).send({ status: "success", message: "No active authorized viewers", targetsUpdated: 0 });
            return;
        }
        // 4. Batch updates to target feeds
        const batch = db.batch();
        const payload = {
            senderId: uid, // Authoritative tracker
            latitude: Number(latitude),
            longitude: Number(longitude),
            accuracy: Number(accuracy),
            deviceTimestamp: timestamp ? firestore_1.Timestamp.fromMillis(Number(timestamp)) : firestore_1.FieldValue.serverTimestamp(),
            serverTimestamp: firestore_1.FieldValue.serverTimestamp(),
            batteryPercentage: batteryPercentage !== undefined ? Number(batteryPercentage) : 100,
            isCharging: Boolean(isCharging),
            speed: speed !== undefined ? Number(speed) : null,
            heading: heading !== undefined ? Number(heading) : null,
            altitude: altitude !== undefined ? Number(altitude) : null,
            state: "live"
        };
        authorizedViewers.forEach(viewerId => {
            const feedRef = db.collection("users").doc(viewerId).collection("incomingLocations").doc(uid);
            batch.set(feedRef, payload, { merge: true });
        });
        await batch.commit();
        res.status(200).send({ status: "success", targetsUpdated: authorizedViewers.length });
    }
    catch (error) {
        res.status(500).send({ error: "Internal server error updating location." });
    }
});
/**
 * Validate Invite Code/Link & Join Room
 */
exports.joinRoomWithInvite = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { roomId, inviteCode } = req.body;
        if (!roomId || !inviteCode || typeof roomId !== "string" || typeof inviteCode !== "string") {
            res.status(400).send({ error: "Missing or invalid roomId or inviteCode" });
            return;
        }
        const roomRef = db.collection("rooms").doc(roomId);
        const inviteRef = roomRef.collection("invites").doc(inviteCode);
        const memberRef = roomRef.collection("members").doc(uid);
        const result = await db.runTransaction(async (transaction) => {
            const roomSnap = await transaction.get(roomRef);
            if (!roomSnap.exists) {
                throw new Error("Room not found");
            }
            const inviteSnap = await transaction.get(inviteRef);
            if (!inviteSnap.exists) {
                throw new Error("Invalid invitation code.");
            }
            const inviteData = inviteSnap.data();
            if (inviteData.revoked) {
                throw new Error("This invitation code has been revoked.");
            }
            const expiresAt = inviteData.expiresAt.toDate();
            if (new Date() > expiresAt) {
                throw new Error("This invitation has expired.");
            }
            if (inviteData.usesCount >= inviteData.maxUses) {
                throw new Error("This invitation has reached its maximum use limit.");
            }
            // Check if user is already a member
            const memberSnap = await transaction.get(memberRef);
            if (memberSnap.exists) {
                throw new Error("You are already a member of this room.");
            }
            const currentMemberCount = roomSnap.data()?.membersCount || 0;
            const limit = roomSnap.data()?.memberLimit || 30;
            if (currentMemberCount >= limit) {
                throw new Error("Room has reached its maximum member limit.");
            }
            // Fetch user profile name securely
            const userSnap = await transaction.get(db.collection("users").doc(uid));
            const userName = userSnap.data()?.name || "Room Member";
            // Execute updates
            transaction.set(memberRef, {
                uid: uid,
                role: "member",
                joinedAt: firestore_1.FieldValue.serverTimestamp(),
                sharingStatus: "paused",
                name: userName
            });
            transaction.update(inviteRef, {
                usesCount: firestore_1.FieldValue.increment(1)
            });
            transaction.update(roomRef, {
                membersCount: firestore_1.FieldValue.increment(1)
            });
            return { status: "success", message: "Joined room successfully." };
        });
        res.status(200).send(result);
    }
    catch (error) {
        res.status(400).send({ error: error.message });
    }
});
/**
 * Dispatch SOS Emergency System Notification
 */
exports.triggerSOS = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const senderUid = decodedToken.uid;
        const { roomId, latitude, longitude, accuracy } = req.body;
        // 1. Fetch sender profile and emergency contacts list
        const senderProfileSnap = await db.collection("users").doc(senderUid).get();
        if (!senderProfileSnap.exists) {
            res.status(400).send({ error: "Sender profile not found." });
            return;
        }
        const senderData = senderProfileSnap.data();
        const senderName = senderData?.name || "A member";
        // Resolve multiple emergency contacts from the document.
        // Supports list structure: emergencyContacts: [ { name, phone, verified }, ... ]
        // Backward compatibility: fallback to emergencyPhone field if list is empty.
        const emergencyContacts = senderData?.emergencyContacts || [];
        const emergencyPhones = [];
        emergencyContacts.forEach((contact) => {
            if (contact.phone) {
                emergencyPhones.push(contact.phone);
            }
        });
        if (emergencyPhones.length === 0 && senderData?.emergencyPhone) {
            emergencyPhones.push(senderData.emergencyPhone);
        }
        // Resolve UIDs for the emergency contact phone numbers
        const resolvedEmergencyUids = new Set();
        for (const phone of emergencyPhones) {
            let contactUid = null;
            try {
                const userRecord = await admin.auth().getUserByPhoneNumber(phone);
                contactUid = userRecord.uid;
            }
            catch (authError) {
                console.error(`Auth lookup failed for phone ${phone}:`, authError);
            }
            if (!contactUid) {
                // Fallback: Query Firestore users private info collections
                const infoSnap = await db.collectionGroup("info").where("phoneNumber", "==", phone).limit(1).get();
                if (!infoSnap.empty) {
                    contactUid = infoSnap.docs[0].ref.parent.parent.id;
                }
            }
            if (contactUid && contactUid !== senderUid) {
                resolvedEmergencyUids.add(contactUid);
            }
        }
        const recipientUids = new Set();
        let roomName = "";
        let isUniversal = true;
        if (roomId && roomId !== "global" && roomId !== "universal") {
            isUniversal = false;
            // Verify sender is a member of the room
            const memberSnap = await db.collection("rooms").doc(roomId).collection("members").doc(senderUid).get();
            if (!memberSnap.exists) {
                res.status(403).send({ error: "Forbidden: You are not a member of this room." });
                return;
            }
            const roomSnap = await db.collection("rooms").doc(roomId).get();
            roomName = roomSnap.data()?.name || "Group";
            // Room SOS: Alert all room members (excluding the sender)
            const roomMembersSnap = await db.collection("rooms").doc(roomId).collection("members").get();
            roomMembersSnap.forEach(doc => {
                const memberUid = doc.id;
                if (memberUid !== senderUid) {
                    recipientUids.add(memberUid);
                }
            });
            // Also alert all resolved emergency contacts
            resolvedEmergencyUids.forEach(uid => {
                recipientUids.add(uid);
            });
        }
        else {
            // Universal SOS: Alert ONLY the resolved emergency contacts
            if (resolvedEmergencyUids.size > 0) {
                resolvedEmergencyUids.forEach(uid => {
                    recipientUids.add(uid);
                });
            }
            else {
                res.status(400).send({
                    error: "No registered emergency contacts found to alert. Please verify your emergency contacts have accounts."
                });
                return;
            }
        }
        // 4. Filter blocking rules mutually
        const recipientList = Array.from(recipientUids);
        const authorizedRecipients = [];
        if (recipientList.length > 0) {
            const blockRefs = recipientList.flatMap(recipientUid => [
                db.collection("users").doc(senderUid).collection("blocks").doc(recipientUid),
                db.collection("users").doc(recipientUid).collection("blocks").doc(senderUid)
            ]);
            const blockSnaps = await db.getAll(...blockRefs);
            for (let i = 0; i < recipientList.length; i++) {
                const recipientUid = recipientList[i];
                const sentBlockExists = blockSnaps[2 * i].exists;
                const receivedBlockExists = blockSnaps[2 * i + 1].exists;
                if (!sentBlockExists && !receivedBlockExists) {
                    authorizedRecipients.push(recipientUid);
                }
            }
        }
        // 5. Write immutable SOS record
        let sosId;
        const locationGeo = (latitude && longitude) ? new admin.firestore.GeoPoint(Number(latitude), Number(longitude)) : null;
        const sosPayload = {
            senderId: senderUid,
            senderName,
            timestamp: firestore_1.FieldValue.serverTimestamp(),
            resolved: false,
            location: locationGeo,
            accuracy: accuracy ? Number(accuracy) : null,
            acknowledgedBy: [],
            isUniversal,
            recipients: authorizedRecipients
        };
        if (isUniversal) {
            const sosRef = db.collection("sosEvents").doc();
            sosId = sosRef.id;
            await sosRef.set(sosPayload);
        }
        else {
            const sosRef = db.collection("rooms").doc(roomId).collection("sosEvents").doc();
            sosId = sosRef.id;
            await sosRef.set(sosPayload);
        }
        // 6. Send push notifications
        const tokenPromises = [];
        const notificationTitle = isUniversal ? `🚨 EMERGENCY: SOS Alert!` : `🚨 EMERGENCY: SOS Alert in "${roomName}"!`;
        const notificationBody = isUniversal
            ? `${senderName} has triggered a universal SOS alert. Tap to view location.`
            : `${senderName} has triggered an SOS alert in room "${roomName}". Tap to view location.`;
        for (const recipientUid of authorizedRecipients) {
            const p = db.collection("users").doc(recipientUid).get().then(userSnap => {
                const pushToken = userSnap.data()?.pushToken;
                if (pushToken) {
                    const message = {
                        token: pushToken,
                        notification: { title: notificationTitle, body: notificationBody },
                        data: {
                            click_action: "FLUTTER_NOTIFICATION_CLICK",
                            type: "sos",
                            roomId: isUniversal ? "" : roomId,
                            sosId: sosId,
                            senderId: senderUid,
                            isUniversal: String(isUniversal)
                        },
                        android: {
                            priority: "high",
                            notification: { channelId: "aura_sos_alerts", sound: "default", defaultSound: true }
                        },
                        apns: {
                            headers: { "apns-priority": "10", "apns-push-type": "alert" },
                            payload: {
                                aps: {
                                    alert: { title: notificationTitle, body: notificationBody },
                                    sound: {
                                        critical: true,
                                        name: "default",
                                        volume: 1.0
                                    },
                                    badge: 1
                                }
                            }
                        }
                    };
                    return admin.messaging().send(message);
                }
                return null;
            });
            tokenPromises.push(p);
        }
        await Promise.all(tokenPromises);
        res.status(200).send({ status: "success", sosId: sosId, isUniversal });
    }
    catch (error) {
        res.status(500).send({ error: "Failed to dispatch SOS alert." });
    }
});
/**
 * Remove coordinates from target incoming location feeds when stopped/paused
 */
async function clearFeeds(uid) {
    // Query existing location feeds for this sender
    const feedsSnap = await db.collectionGroup("incomingLocations")
        .where("senderId", "==", uid)
        .get();
    if (feedsSnap.empty)
        return;
    const batch = db.batch();
    feedsSnap.docs.forEach(doc => {
        batch.delete(doc.ref);
    });
    await batch.commit();
}
/**
 * Auth trigger to clean up user data when user deletes their account.
 */
exports.cleanupDeletedAccount = functions.auth.user().onDelete(async (user) => {
    const uid = user.uid;
    console.log(`Starting cleanup for deleted user: ${uid}`);
    try {
        const membersSnap = await db.collectionGroup("members")
            .where("uid", "==", uid)
            .get();
        for (const doc of membersSnap.docs) {
            const roomId = doc.ref.parent.parent.id;
            const roomRef = db.collection("rooms").doc(roomId);
            const isSharing = doc.data()?.sharingStatus === "sharing";
            const userRole = doc.data()?.role;
            const otherMembersSnap = await roomRef.collection("members").get();
            const otherMembers = otherMembersSnap.docs.filter(m => m.id !== uid);
            const batch = db.batch();
            batch.delete(doc.ref);
            const updateData = { membersCount: firestore_1.FieldValue.increment(-1) };
            if (isSharing) {
                updateData.sharingCount = firestore_1.FieldValue.increment(-1);
            }
            if (userRole === "owner" || userRole === "creator") {
                if (otherMembers.length > 0) {
                    const newOwnerRef = roomRef.collection("members").doc(otherMembers[0].id);
                    batch.update(newOwnerRef, { role: "owner" });
                    batch.update(roomRef, { ...updateData, creatorId: otherMembers[0].id });
                }
                else {
                    batch.delete(roomRef);
                    const invitesSnap = await roomRef.collection("invites").get();
                    invitesSnap.docs.forEach(inviteDoc => batch.delete(inviteDoc.ref));
                    const messagesSnap = await roomRef.collection("messages").get();
                    messagesSnap.docs.forEach(msgDoc => batch.delete(msgDoc.ref));
                    const sosSnap = await roomRef.collection("sosEvents").get();
                    sosSnap.docs.forEach(sosDoc => batch.delete(sosDoc.ref));
                }
            }
            else {
                batch.update(roomRef, updateData);
            }
            otherMembers.forEach(member => {
                const feedRef = db.collection("users").doc(member.id).collection("incomingLocations").doc(uid);
                batch.delete(feedRef);
            });
            await batch.commit();
        }
        const userRef = db.collection("users").doc(uid);
        // Delete incomingLocations
        const incomingSnap = await userRef.collection("incomingLocations").get();
        const incomingBatch = db.batch();
        incomingSnap.docs.forEach(d => incomingBatch.delete(d.ref));
        await incomingBatch.commit();
        // Delete blocks
        const blocksSnap = await userRef.collection("blocks").get();
        const blocksBatch = db.batch();
        blocksSnap.docs.forEach(d => blocksBatch.delete(d.ref));
        await blocksBatch.commit();
        // Delete private info, settings, and profile
        const privateInfoRef = userRef.collection("private").doc("info");
        const privateSettingsRef = userRef.collection("private").doc("settings");
        const finalBatch = db.batch();
        finalBatch.delete(privateInfoRef);
        finalBatch.delete(privateSettingsRef);
        finalBatch.delete(userRef);
        await finalBatch.commit();
        console.log(`Successfully completed cleanup for user: ${uid}`);
    }
    catch (error) {
        console.error(`Error during cleanup for user ${uid}:`, error);
    }
});
/**
 * Submit Request to Join Room
 */
exports.submitJoinRequest = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { roomId, inviteCode } = req.body;
        let targetRoomId = roomId;
        if (!targetRoomId && inviteCode) {
            const invitesSnap = await db.collectionGroup("invites")
                .where("code", "==", inviteCode)
                .limit(1)
                .get();
            if (invitesSnap.empty) {
                res.status(404).send({ error: "Invalid invitation code." });
                return;
            }
            const inviteDoc = invitesSnap.docs[0];
            const inviteData = inviteDoc.data();
            if (inviteData.revoked) {
                res.status(400).send({ error: "This invitation code has been revoked." });
                return;
            }
            if (inviteData.expiresAt.toDate() < new Date()) {
                res.status(400).send({ error: "This invitation code has expired." });
                return;
            }
            targetRoomId = inviteDoc.ref.parent.parent.id;
        }
        if (!targetRoomId) {
            res.status(400).send({ error: "Missing roomId or inviteCode" });
            return;
        }
        const roomRef = db.collection("rooms").doc(targetRoomId);
        const roomSnap = await roomRef.get();
        if (!roomSnap.exists) {
            res.status(404).send({ error: "Room not found" });
            return;
        }
        // Check if user is already a member
        const memberSnap = await roomRef.collection("members").doc(uid).get();
        if (memberSnap.exists) {
            res.status(400).send({ error: "You are already a member of this room." });
            return;
        }
        // Fetch user details from profile securely
        const userSnap = await db.collection("users").doc(uid).get();
        const userData = userSnap.data() || {};
        const userName = userData.name || "A member";
        // Fetch private info phone securely
        const infoSnap = await db.collection("users").doc(uid).collection("private").doc("info").get();
        const userPhone = infoSnap.data()?.phoneNumber || "";
        const requestRef = roomRef.collection("joinRequests").doc(uid);
        await requestRef.set({
            uid: uid,
            userName: userName,
            userPhone: userPhone,
            status: "pending",
            requestedAt: firestore_1.FieldValue.serverTimestamp()
        });
        res.status(200).send({ status: "success", roomId: targetRoomId, message: "Join request submitted successfully." });
    }
    catch (error) {
        console.error("Error in submitJoinRequest:", error);
        res.status(500).send({ error: "Failed to submit join request." });
    }
});
/**
 * Review Join Request (Approve / Decline)
 */
exports.reviewJoinRequest = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const adminUid = decodedToken.uid;
        const { roomId, requesterUid, action } = req.body;
        if (!roomId || !requesterUid || !action) {
            res.status(400).send({ error: "Missing roomId, requesterUid, or action" });
            return;
        }
        if (action !== "approve" && action !== "decline") {
            res.status(400).send({ error: "Invalid action. Must be 'approve' or 'decline'." });
            return;
        }
        const roomRef = db.collection("rooms").doc(roomId);
        // Verify caller is owner or admin
        const callerMemberSnap = await roomRef.collection("members").doc(adminUid).get();
        if (!callerMemberSnap.exists) {
            res.status(403).send({ error: "Forbidden: You are not a member of this room." });
            return;
        }
        const callerRole = callerMemberSnap.data()?.role;
        if (callerRole !== "owner" && callerRole !== "admin") {
            res.status(403).send({ error: "Forbidden: Only room owners and admins can review join requests." });
            return;
        }
        const requestRef = roomRef.collection("joinRequests").doc(requesterUid);
        const requestSnap = await requestRef.get();
        if (!requestSnap.exists) {
            res.status(404).send({ error: "Join request not found." });
            return;
        }
        if (action === "approve") {
            const result = await db.runTransaction(async (transaction) => {
                const roomSnap = await transaction.get(roomRef);
                const limit = roomSnap.data()?.memberLimit || 30;
                const currentMemberCount = roomSnap.data()?.membersCount || 0;
                if (currentMemberCount >= limit) {
                    throw new Error("Room has reached its maximum member limit.");
                }
                const memberRef = roomRef.collection("members").doc(requesterUid);
                const memberSnap = await transaction.get(memberRef);
                if (memberSnap.exists) {
                    throw new Error("Requester is already a member of this room.");
                }
                // Add user to room members
                transaction.set(memberRef, {
                    uid: requesterUid,
                    role: "member",
                    joinedAt: firestore_1.FieldValue.serverTimestamp(),
                    sharingStatus: "paused",
                    name: requestSnap.data()?.userName || "Room Member"
                });
                // Update members count
                transaction.update(roomRef, {
                    membersCount: firestore_1.FieldValue.increment(1)
                });
                // Mark request approved
                transaction.update(requestRef, {
                    status: "approved",
                    reviewedAt: firestore_1.FieldValue.serverTimestamp()
                });
                return { status: "success", message: "Join request approved successfully." };
            });
            res.status(200).send(result);
        }
        else {
            // Decline request
            await requestRef.update({
                status: "declined",
                reviewedAt: firestore_1.FieldValue.serverTimestamp()
            });
            res.status(200).send({ status: "success", message: "Join request declined successfully." });
        }
    }
    catch (error) {
        res.status(400).send({ error: error.message });
    }
});
/**
 * Create Room server endpoint
 */
exports.createRoom = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { name, memberLimit } = req.body;
        if (!name || typeof name !== "string" || name.trim().length === 0 || name.length > 100) {
            res.status(400).send({ error: "Invalid room name. Must be a non-empty string up to 100 characters." });
            return;
        }
        const limit = Number(memberLimit);
        if (isNaN(limit) || !isFinite(limit) || limit < 2 || limit > 100) {
            res.status(400).send({ error: "Invalid member limit. Must be a number between 2 and 100." });
            return;
        }
        const creatorProfileSnap = await db.collection("users").doc(uid).get();
        const creatorName = creatorProfileSnap.data()?.name || "Room Owner";
        const roomId = `room_${crypto.randomBytes(8).toString("hex")}`;
        const inviteCode = crypto.randomBytes(16).toString("hex");
        const roomRef = db.collection("rooms").doc(roomId);
        const memberRef = roomRef.collection("members").doc(uid);
        const inviteRef = roomRef.collection("invites").doc(inviteCode);
        const batch = db.batch();
        batch.set(roomRef, {
            name: name.trim(),
            inviteCode: inviteCode,
            memberLimit: limit,
            createdAt: firestore_1.FieldValue.serverTimestamp(),
            creatorId: uid,
            membersCount: 1,
        });
        batch.set(memberRef, {
            uid: uid,
            role: "owner",
            joinedAt: firestore_1.FieldValue.serverTimestamp(),
            sharingStatus: "paused",
            name: creatorName,
        });
        batch.set(inviteRef, {
            code: inviteCode,
            createdBy: uid,
            expiresAt: firestore_1.Timestamp.fromDate(new Date(Date.now() + 24 * 60 * 60 * 1000)), // 24 hours
            maxUses: limit,
            usesCount: 0,
            revoked: false,
        });
        await batch.commit();
        res.status(200).send({ status: "success", roomId, inviteCode });
    }
    catch (error) {
        console.error("Error creating room:", error);
        res.status(500).send({ error: "Failed to create room due to an internal server error." });
    }
});
/**
 * Leave Room server endpoint
 */
exports.leaveRoom = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { roomId } = req.body;
        if (!roomId || typeof roomId !== "string") {
            res.status(400).send({ error: "Missing or invalid roomId" });
            return;
        }
        const roomRef = db.collection("rooms").doc(roomId);
        const memberRef = roomRef.collection("members").doc(uid);
        await db.runTransaction(async (transaction) => {
            const memberSnap = await transaction.get(memberRef);
            if (!memberSnap.exists) {
                throw new Error("You are not a member of this room.");
            }
            const role = memberSnap.data()?.role;
            const otherMembersSnap = await roomRef.collection("members").get();
            const otherMembers = otherMembersSnap.docs.filter(m => m.id !== uid);
            transaction.delete(memberRef);
            if (role === "owner") {
                if (otherMembers.length > 0) {
                    const nextOwnerId = otherMembers[0].id;
                    transaction.update(roomRef.collection("members").doc(nextOwnerId), {
                        role: "owner"
                    });
                    transaction.update(roomRef, {
                        membersCount: firestore_1.FieldValue.increment(-1),
                        creatorId: nextOwnerId
                    });
                }
                else {
                    transaction.delete(roomRef);
                }
            }
            else {
                transaction.update(roomRef, {
                    membersCount: firestore_1.FieldValue.increment(-1)
                });
            }
        });
        res.status(200).send({ status: "success", message: "Left room successfully." });
    }
    catch (error) {
        console.error("Error leaving room:", error);
        res.status(400).send({ error: error.message });
    }
});
/**
 * Remove Member server endpoint (Kick)
 */
exports.removeMember = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const callerUid = decodedToken.uid;
        const { roomId, memberUid } = req.body;
        if (!roomId || !memberUid || typeof roomId !== "string" || typeof memberUid !== "string") {
            res.status(400).send({ error: "Missing or invalid roomId or memberUid" });
            return;
        }
        const roomRef = db.collection("rooms").doc(roomId);
        await db.runTransaction(async (transaction) => {
            const callerSnap = await transaction.get(roomRef.collection("members").doc(callerUid));
            if (!callerSnap.exists) {
                throw new Error("You are not a member of this room.");
            }
            const callerRole = callerSnap.data()?.role;
            if (callerRole !== "owner" && callerRole !== "admin") {
                throw new Error("Only owners and admins can remove members.");
            }
            const targetRef = roomRef.collection("members").doc(memberUid);
            const targetSnap = await transaction.get(targetRef);
            if (!targetSnap.exists) {
                throw new Error("Target is not a member of this room.");
            }
            const targetRole = targetSnap.data()?.role;
            if (targetRole === "owner") {
                throw new Error("Cannot remove the room owner.");
            }
            if (callerRole === "admin" && targetRole === "admin") {
                throw new Error("Admins cannot remove other admins.");
            }
            transaction.delete(targetRef);
            transaction.update(roomRef, {
                membersCount: firestore_1.FieldValue.increment(-1)
            });
        });
        res.status(200).send({ status: "success", message: "Member removed successfully." });
    }
    catch (error) {
        console.error("Error removing member:", error);
        res.status(400).send({ error: error.message });
    }
});
/**
 * Change Member Role server endpoint
 */
exports.changeMemberRole = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const callerUid = decodedToken.uid;
        const { roomId, memberUid, newRole } = req.body;
        if (!roomId || !memberUid || !newRole || typeof roomId !== "string" || typeof memberUid !== "string" || typeof newRole !== "string") {
            res.status(400).send({ error: "Missing or invalid parameters" });
            return;
        }
        if (newRole !== "owner" && newRole !== "admin" && newRole !== "member") {
            res.status(400).send({ error: "Invalid role specified. Must be 'owner', 'admin', or 'member'." });
            return;
        }
        const roomRef = db.collection("rooms").doc(roomId);
        await db.runTransaction(async (transaction) => {
            const callerSnap = await transaction.get(roomRef.collection("members").doc(callerUid));
            if (!callerSnap.exists) {
                throw new Error("You are not a member of this room.");
            }
            if (callerSnap.data()?.role !== "owner") {
                throw new Error("Only the room owner can change roles.");
            }
            const targetRef = roomRef.collection("members").doc(memberUid);
            const targetSnap = await transaction.get(targetRef);
            if (!targetSnap.exists) {
                throw new Error("Target is not a member of this room.");
            }
            if (newRole === "owner") {
                transaction.update(roomRef.collection("members").doc(callerUid), {
                    role: "admin"
                });
                transaction.update(roomRef, {
                    creatorId: memberUid
                });
            }
            transaction.update(targetRef, {
                role: newRole
            });
        });
        res.status(200).send({ status: "success", message: `Member role updated to ${newRole} successfully.` });
    }
    catch (error) {
        console.error("Error changing member role:", error);
        res.status(400).send({ error: error.message });
    }
});
/**
 * Accept Mailbox Invitation server endpoint
 */
exports.acceptMailboxInvitation = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const uid = decodedToken.uid;
        const { inviteId } = req.body;
        if (!inviteId || typeof inviteId !== "string") {
            res.status(400).send({ error: "Missing or invalid inviteId" });
            return;
        }
        const invitationRef = db.collection("users").doc(uid).collection("invitations").doc(inviteId);
        await db.runTransaction(async (transaction) => {
            const invitationSnap = await transaction.get(invitationRef);
            if (!invitationSnap.exists) {
                throw new Error("Invitation not found in mailbox.");
            }
            const roomId = invitationSnap.data()?.roomId || inviteId;
            const roomRef = db.collection("rooms").doc(roomId);
            const roomSnap = await transaction.get(roomRef);
            if (!roomSnap.exists) {
                throw new Error("Room no longer exists.");
            }
            const currentMemberCount = roomSnap.data()?.membersCount || 0;
            const limit = roomSnap.data()?.memberLimit || 30;
            if (currentMemberCount >= limit) {
                throw new Error("Room is full.");
            }
            const memberRef = roomRef.collection("members").doc(uid);
            const memberSnap = await transaction.get(memberRef);
            if (memberSnap.exists) {
                throw new Error("Already a member of this room.");
            }
            const userSnap = await transaction.get(db.collection("users").doc(uid));
            const userName = userSnap.data()?.name || "Room Member";
            transaction.set(memberRef, {
                uid: uid,
                role: "member",
                joinedAt: firestore_1.FieldValue.serverTimestamp(),
                sharingStatus: "paused",
                name: userName
            });
            transaction.update(roomRef, {
                membersCount: firestore_1.FieldValue.increment(1)
            });
            transaction.delete(invitationRef);
        });
        res.status(200).send({ status: "success", message: "Joined room and cleared invitation." });
    }
    catch (error) {
        console.error("Error accepting mailbox invitation:", error);
        res.status(400).send({ error: error.message });
    }
});
/**
 * Block collection trigger: immediately deletes location feeds in both directions when a block is created.
 */
exports.onBlockCreated = functions.firestore
    .document("users/{uid}/blocks/{blockedUid}")
    .onCreate(async (snap, context) => {
    const uid = snap.ref.parent.parent.id;
    const blockedUid = snap.id;
    const batch = db.batch();
    const feed1 = db.collection("users").doc(uid).collection("incomingLocations").doc(blockedUid);
    const feed2 = db.collection("users").doc(blockedUid).collection("incomingLocations").doc(uid);
    batch.delete(feed1);
    batch.delete(feed2);
    await batch.commit();
    console.log(`Block trigger executed: Deleted location feeds between ${uid} and ${blockedUid}`);
});
/**
 * Member write trigger: syncs location feeds if a member is deleted or sharingStatus changes.
 */
exports.onMemberWrite = functions.firestore
    .document("rooms/{roomId}/members/{memberId}")
    .onWrite(async (change, context) => {
    const roomId = context.params.roomId;
    const memberId = context.params.memberId;
    console.log(`Member write trigger executed for user ${memberId} in room ${roomId}`);
    // Always sync feeds for the member whose state changed
    await syncFeedsForUser(memberId);
    // If a member was deleted (removed from the room)
    if (!change.after.exists) {
        // Get all other members of this room
        const roomMembersSnap = await db.collection("rooms").doc(roomId).collection("members").get();
        const otherMemberIds = roomMembersSnap.docs.map(doc => doc.id);
        // Clean up both directions by syncing other members' outgoing feeds
        for (const otherId of otherMemberIds) {
            await syncFeedsForUser(otherId);
        }
        console.log(`Cleaned up mutual location feeds for removed member ${memberId} in room ${roomId}`);
    }
});
/**
 * Sync logic to clean up feeds of users no longer authorized to see a user's location
 */
async function syncFeedsForUser(uid) {
    const membersSnap = await db.collectionGroup("members")
        .where("uid", "==", uid)
        .where("sharingStatus", "==", "sharing")
        .get();
    const roomIds = membersSnap.docs.map(doc => doc.ref.parent.parent.id);
    const activeViewers = new Set();
    for (const roomId of roomIds) {
        const roomMembersSnap = await db.collection("rooms").doc(roomId).collection("members").get();
        roomMembersSnap.forEach(doc => {
            const memberUid = doc.id;
            if (memberUid !== uid) {
                activeViewers.add(memberUid);
            }
        });
    }
    const activeViewerList = Array.from(activeViewers);
    const authorizedViewers = new Set();
    if (activeViewerList.length > 0) {
        const blocksSnap = await db.collection("users").doc(uid).collection("blocks").get();
        const blockedUids = new Set(blocksSnap.docs.map(doc => doc.id));
        const blockRefs = activeViewerList.map(viewerId => db.collection("users").doc(viewerId).collection("blocks").doc(uid));
        const blockSnaps = await db.getAll(...blockRefs);
        const blockerUids = new Set();
        blockSnaps.forEach(snap => {
            if (snap.exists) {
                const viewerId = snap.ref.parent.parent.id;
                blockerUids.add(viewerId);
            }
        });
        activeViewerList.forEach(viewerId => {
            if (!blockedUids.has(viewerId) && !blockerUids.has(viewerId)) {
                authorizedViewers.add(viewerId);
            }
        });
    }
    const existingFeeds = await db.collectionGroup("incomingLocations")
        .where("senderId", "==", uid)
        .get();
    const batch = db.batch();
    let hasDeletes = false;
    existingFeeds.forEach(doc => {
        const viewerId = doc.ref.parent.parent.id;
        if (!authorizedViewers.has(viewerId)) {
            batch.delete(doc.ref);
            hasDeletes = true;
        }
    });
    if (hasDeletes) {
        await batch.commit();
        console.log(`Synced location feeds for ${uid}: deleted stale/unauthorized feed documents.`);
    }
}
/**
 * Send Mailbox Invitation secure backend cloud function
 */
exports.sendMailboxInvitation = (0, https_1.onRequest)({ cors: true }, async (req, res) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        res.status(401).send({ error: "Missing or malformed Authorization header" });
        return;
    }
    const token = authHeader.split("Bearer ")[1];
    try {
        const decodedToken = await admin.auth().verifyIdToken(token);
        const senderUid = decodedToken.uid;
        const { recipientUid, roomId } = req.body;
        if (!recipientUid || !roomId || typeof recipientUid !== "string" || typeof roomId !== "string") {
            res.status(400).send({ error: "Missing or invalid recipientUid or roomId" });
            return;
        }
        // 1. Verify sender is a member of the room
        const senderMemberSnap = await db.collection("rooms").doc(roomId).collection("members").doc(senderUid).get();
        if (!senderMemberSnap.exists) {
            res.status(403).send({ error: "Forbidden: You are not a member of this room." });
            return;
        }
        // 2. Fetch room details
        const roomSnap = await db.collection("rooms").doc(roomId).get();
        if (!roomSnap.exists) {
            res.status(404).send({ error: "Room not found." });
            return;
        }
        const roomName = roomSnap.data()?.name || "Room";
        // 3. Fetch sender's name
        const senderProfileSnap = await db.collection("users").doc(senderUid).get();
        const senderName = senderProfileSnap.data()?.name || "Someone";
        // 4. Create the invitation in recipient's mailbox
        const invitationRef = db.collection("users").doc(recipientUid).collection("invitations").doc(roomId);
        await invitationRef.set({
            roomId: roomId,
            roomName: roomName,
            invitedBy: senderName,
            invitedAt: firestore_1.FieldValue.serverTimestamp(),
            status: "pending"
        });
        res.status(200).send({ status: "success", message: "Invitation sent successfully." });
    }
    catch (error) {
        console.error("Error sending mailbox invitation:", error);
        res.status(500).send({ error: "Failed to send invitation." });
    }
});
//# sourceMappingURL=index.js.map