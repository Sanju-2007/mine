"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const app_1 = require("firebase-admin/app");
const firestore_1 = require("firebase-admin/firestore");
process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
(0, app_1.initializeApp)({ projectId: "aura-sync-59c3f" });
const db = (0, firestore_1.getFirestore)();
async function main() {
    console.log("=== USERS ===");
    const usersSnap = await db.collection("users").get();
    for (const doc of usersSnap.docs) {
        console.log(`User ID: ${doc.id}, Data:`, doc.data());
        console.log("  -- Private Info --");
        const infoSnap = await doc.ref.collection("private").get();
        infoSnap.forEach(iDoc => {
            console.log(`    Doc: ${iDoc.id}, Data:`, iDoc.data());
        });
        console.log("  -- Incoming Locations --");
        const incomingSnap = await doc.ref.collection("incomingLocations").get();
        incomingSnap.forEach(lDoc => {
            console.log(`    Doc: ${lDoc.id}, Data:`, lDoc.data());
        });
        console.log("  -- Invitations --");
        const invitesSnap = await doc.ref.collection("invitations").get();
        invitesSnap.forEach(iDoc => {
            console.log(`    Doc: ${iDoc.id}, Data:`, iDoc.data());
        });
    }
    console.log("=== ROOMS ===");
    const roomsSnap = await db.collection("rooms").get();
    for (const doc of roomsSnap.docs) {
        console.log(`Room ID: ${doc.id}, Data:`, doc.data());
        console.log("  -- Members --");
        const membersSnap = await doc.ref.collection("members").get();
        membersSnap.forEach(mDoc => {
            console.log(`    Member: ${mDoc.id}, Data:`, mDoc.data());
        });
        console.log("  -- Invites --");
        const invitesSnap = await doc.ref.collection("invites").get();
        invitesSnap.forEach(iDoc => {
            console.log(`    Invite: ${iDoc.id}, Data:`, iDoc.data());
        });
        console.log("  -- Join Requests --");
        const requestsSnap = await doc.ref.collection("joinRequests").get();
        requestsSnap.forEach(rDoc => {
            console.log(`    Request: ${rDoc.id}, Data:`, rDoc.data());
        });
    }
}
main().catch(console.error);
//# sourceMappingURL=print_db.js.map