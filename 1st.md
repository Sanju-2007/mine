# Implementation Plan - Aura (Privacy-First Location Sharing)

This implementation plan covers the complete design, architecture, and coding details for **Aura**, a production-grade live location-sharing app for iOS and Android. It uses Flutter/FlutterFlow for the UI, native Swift/Kotlin for OS-compliant background tracking, and Firebase for data storage, synchronization, and secure Cloud Functions.

## 1. Architectural Highlights & Privacy Core

To prevent location leakages and enforce strict user privacy (blocking, pausing, limits), we will not expose a raw, shared "room-location" collection to clients. Instead, we use an **Authorized Per-Viewer Feed** model:

```mermaid
graph TD
    A[Client UI: User updates location] -->|Uploads via Secure Endpoint| B(Cloud Function: updateLocation)
    B -->|Check Active Rooms & Blocks| C{Checks database}
    C -->|If mutual member & NOT blocked| D[Write to users/viewerUID/incomingLocations/senderUID]
    C -->|If paused or blocked| E[Do NOT write/update feed]
    F[Viewer App Map] -->|Listens to| G[users/viewerUID/incomingLocations]
```

- **Client location updates**: Uploaded via a Cloud Function v2 (`updateLocation`) or directly written to a private client document `users/{uid}/private/live_state` which triggers a Firestore Cloud Function.
- **Fan-out mapping**: The Cloud Function checks which rooms both the updater and target viewers share. It verifies that:
  - Both users are members of the same room.
  - The updater has location sharing turned "ON" for that room.
  - Neither user has blocked the other.
- **Result**: The updater's location is copied into `users/{viewerUid}/incomingLocations/{updaterUid}`. If blocked, the document is either deleted or never written, meaning the blocked user's client *never* receives the coordinates.

---

## 2. Secure Data Model (Firestore Schema)

```
users/
  {uid}/
    name: string
    avatarUrl: string
    phoneNumber: string (E.164 normalized)
    createdAt: timestamp
    lastActive: timestamp
    pushToken: string
    status: string ("online" | "offline")
    
    private/
      settings/
        globalSharingEnabled: boolean
        sosDndEnabled: boolean
        contactsConsent: boolean
        backgroundTrackingConsent: boolean
        
    blocks/
      {blockedUid}/
        blockedAt: timestamp
        
    incomingLocations/
      {senderUid}/
        latitude: number
        longitude: number
        accuracy: number
        timestamp: timestamp
        serverTimestamp: timestamp
        batteryPercentage: number
        isCharging: boolean
        speed: number (optional)
        heading: number (optional)
        altitude: number (optional)
        state: string ("live" | "stale" | "paused")

rooms/
  {roomId}/
    name: string
    iconUrl: string
    creatorId: string
    createdAt: timestamp
    memberLimit: number (default: 30)
    settings: map
    
    members/
      {uid}/
        role: string ("owner" | "admin" | "member")
        joinedAt: timestamp
        sharingStatus: string ("sharing" | "paused" | "not_sharing")
        
    invites/
      {inviteId}/
        type: string ("link" | "code" | "contact")
        createdBy: string
        expiresAt: timestamp
        maxUses: number
        usesCount: number
        code: string (nullable, indexed for short codes)
        signature: string (nullable, for universal links)
        revoked: boolean
        
    messages/
      {messageId}/
        senderId: string
        text: string (max 1000 chars)
        timestamp: timestamp
        deliveryState: string ("sent" | "delivered")
        
    sosEvents/
      {sosId}/
        senderId: string
        timestamp: timestamp
        resolved: boolean
        resolvedAt: timestamp
        resolvedBy: string
        location: geopoint
        accuracy: number
        acknowledgedBy: array[string]
```

---

## 3. Proposed Changes & Implementation Files

We will implement this in the following components:

### Component A: Native iOS Core Location

#### [NEW] [AuraLocationManager.swift](file:///Users/sanju/mine/ios/Runner/AuraLocationManager.swift)
Custom Swift class wrapping `CLLocationManager`.
- Implements background location updates using `allowsBackgroundLocationUpdates = true` and `showsBackgroundLocationIndicator = true`.
- Recovers location updates using deferred location updates or lifecycle hooks.
- Interfaces via Flutter Platform Channel `com.aura.app/location`.

```swift
import Foundation
import CoreLocation
import Flutter

class AuraLocationManager: NSObject, CLLocationManagerDelegate {
    static let shared = AuraLocationManager()
    private let locationManager = CLLocationManager()
    private var channel: FlutterMethodChannel?
    private var isSharing = false
    
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10 // Update every 10 meters change
        locationManager.pausesLocationUpdatesAutomatically = true
        locationManager.activityType = .fitness
    }
    
    func setup(channel: FlutterMethodChannel) {
        self.channel = channel
    }
    
    func startTracking(background: Bool) {
        isSharing = true
        if background {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.showsBackgroundLocationIndicator = true
        } else {
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.showsBackgroundLocationIndicator = false
        }
        locationManager.startUpdatingLocation()
    }
    
    func stopTracking() {
        isSharing = false
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        locationManager.showsBackgroundLocationIndicator = false
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, isSharing else { return }
        let payload: [String: Any] = [
            "latitude": location.coordinate.latitude,
            "longitude": location.coordinate.longitude,
            "accuracy": location.horizontalAccuracy,
            "timestamp": Int(location.timestamp.timeIntervalSince1970 * 1000),
            "speed": location.speed,
            "heading": location.course,
            "altitude": location.altitude
        ]
        channel?.invokeMethod("onLocationUpdate", arguments: payload)
    }
}
```

---

### Component B: Native Android Location Foreground Service

#### [NEW] [LocationForegroundService.kt](file:///Users/sanju/mine/android/app/src/main/kotlin/com/aura/app/LocationForegroundService.kt)
Android Service running in the foreground to keep location tracking active.
- Declared with service type `location` in `AndroidManifest.xml`.
- Displays an ongoing, user-visible notification containing a button to **"Pause Sharing"**.
- Emits updates via the Fused Location Provider client and passes them to Dart using platform channels or writes directly.

```kotlin
package com.aura.app

import android.app.*
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.*

class LocationForegroundService : Service() {
    private lateinit var fusedLocationClient: FusedLocationProviderClient
    private lateinit var locationCallback: LocationCallback
    
    companion object {
        const val CHANNEL_ID = "aura_location_service"
        const val NOTIFICATION_ID = 101
        const val ACTION_STOP = "com.aura.app.ACTION_STOP"
    }

    override fun onCreate() {
        super.onCreate()
        fusedLocationClient = LocationServices.getFusedLocationProviderClient(this)
        
        locationCallback = object : LocationCallback() {
            override fun onLocationResult(locationResult: LocationResult) {
                for (location in locationResult.locations) {
                    val intent = Intent("com.aura.app.LOCATION_UPDATE")
                    intent.putExtra("latitude", location.latitude)
                    intent.putExtra("longitude", location.longitude)
                    intent.putExtra("accuracy", location.accuracy)
                    intent.putExtra("speed", location.speed)
                    intent.putExtra("bearing", location.bearing)
                    intent.putExtra("altitude", location.altitude)
                    intent.putExtra("timestamp", location.time)
                    sendBroadcast(intent)
                }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        
        createNotificationChannel()
        val pauseIntent = Intent(this, LocationForegroundService::class.java).apply {
            action = ACTION_STOP
        }
        val pendingPauseIntent = PendingIntent.getService(
            this, 0, pauseIntent, PendingIntent.FLAG_IMMUTABLE
        )
        
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Aura Live Location")
            .setContentText("Sharing location with your active rooms")
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "Pause Sharing", pendingPauseIntent)
            .build()

        startForeground(NOTIFICATION_ID, notification)
        requestLocationUpdates()
        
        return START_STICKY
    }

    private fun requestLocationUpdates() {
        val locationRequest = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 10000)
            .setMinUpdateIntervalMillis(5000)
            .build()
        try {
            fusedLocationClient.requestLocationUpdates(
                locationRequest, locationCallback, Looper.getMainLooper()
            )
        } catch (unlikely: SecurityException) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        fusedLocationClient.removeLocationUpdates(locationCallback)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            let {
                val serviceChannel = NotificationChannel(
                    CHANNEL_ID,
                    "Location Tracking Service",
                    NotificationManager.IMPORTANCE_LOW
                )
                val manager = getSystemService(NotificationManager::class.java)
                manager.createNotificationChannel(serviceChannel)
            }
        }
    }
}
```

---

### Component C: Firebase Cloud Functions (v2 TypeScript)

#### [NEW] [functions/src/index.ts](file:///Users/sanju/mine/functions/src/index.ts)
Cloud Functions handle:
- **`updateLocation`**: Receives latitude, longitude, speed, battery, etc., resolves active mutual rooms, performs block checks, and writes coordinates into target viewers' feeds.
- **`validateInvite`**: Validates a signed invitation link or short invite code.
- **`triggerSOS`**: Dispatches high-priority push notifications and bypasses standard limits for active emergency feeds.
- **`cleanupDeletedAccount`**: Removes all references, leaves rooms, removes active feeds, and deletes user documents.

```typescript
import { onRequest, HttpsError } from "firebase-functions/v2/https";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import * as admin from "firebase-admin";

initializeApp();
const db = getFirestore();

export const updateLocation = onRequest(async (req, res) => {
  const token = req.headers.authorization?.split("Bearer ")[1];
  if (!token) {
    res.status(401).send("Unauthorized");
    return;
  }
  
  try {
    const decodedToken = await admin.auth().verifyIdToken(token);
    const uid = decodedToken.uid;
    const { latitude, longitude, accuracy, batteryPercentage, isCharging, speed, heading, altitude } = req.body;

    if (!latitude || !longitude || !accuracy) {
      res.status(400).send("Missing parameters");
      return;
    }

    // 1. Find all rooms where user is active and sharingStatus == "sharing"
    const userRoomsSnap = await db.collectionGroup("members")
      .where("uid", "==", uid)
      .where("sharingStatus", "==", "sharing")
      .get();
      
    const roomIds = userRoomsSnap.docs.map(doc => doc.ref.parent.parent!.id);
    if (roomIds.length === 0) {
      res.status(200).send({ status: "success", targetsUpdated: 0 });
      return;
    }

    // 2. Fetch list of members in those rooms
    const activeViewers = new Set<string>();
    for (const roomId of roomIds) {
      const membersSnap = await db.collection("rooms").doc(roomId).collection("members").get();
      membersSnap.forEach(doc => {
        if (doc.id !== uid) {
          activeViewers.add(doc.id);
        }
      });
    }

    // 3. Remove blocked users from target viewers
    const blocksSnap = await db.collection("users").doc(uid).collection("blocks").get();
    const blockedUids = new Set(blocksSnap.docs.map(doc => doc.id));
    
    // Also check who has blocked the sender
    const blockedBySnap = await db.collectionGroup("blocks").where(admin.firestore.FieldPath.documentId(), "==", uid).get();
    const blockerUids = new Set(blockedBySnap.docs.map(doc => doc.ref.parent.parent!.id));

    const finalViewers = Array.from(activeViewers).filter(
      viewerId => !blockedUids.has(viewerId) && !blockerUids.has(viewerId)
    );

    // 4. Batch write updates to viewer incoming feeds
    const batch = db.batch();
    const payload = {
      latitude,
      longitude,
      accuracy,
      timestamp: FieldValue.serverTimestamp(),
      serverTimestamp: FieldValue.serverTimestamp(),
      batteryPercentage,
      isCharging,
      speed: speed || null,
      heading: heading || null,
      altitude: altitude || null,
      state: "live"
    };

    finalViewers.forEach(viewerId => {
      const feedRef = db.collection("users").doc(viewerId).collection("incomingLocations").doc(uid);
      batch.set(feedRef, payload, { merge: true });
    });

    await batch.commit();
    res.status(200).send({ status: "success", targetsUpdated: finalViewers.length });
  } catch (error) {
    res.status(500).send({ error: (error as Error).message });
  }
});
```

---

### Component D: Firestore Security Rules

#### [NEW] [firestore.rules](file:///Users/sanju/mine/firestore.rules)
Rules designed to protect the schema:
- Normal users can only read their own `incomingLocations` subcollection.
- Room messages can only be read/written by current room members, with text limits.
- Block lists can only be edited/viewed by the owner.

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    
    function isAuthenticated() {
      return request.auth != null;
    }
    
    function isOwner(uid) {
      return isAuthenticated() && request.auth.uid == uid;
    }
    
    function isRoomMember(roomId) {
      return isAuthenticated() && 
        exists(/databases/$(database)/documents/rooms/$(roomId)/members/$(request.auth.uid));
    }

    // User profiles & settings
    match /users/{uid} {
      allow read: if isAuthenticated();
      allow write: if isOwner(uid);
      
      match /private/settings {
        allow read, write: if isOwner(uid);
      }
      
      match /blocks/{blockedUid} {
        allow read, write: if isOwner(uid);
      }
      
      match /incomingLocations/{senderUid} {
        // Only read is allowed; writes are performed exclusively by server Cloud Functions
        allow read: if isOwner(uid);
        allow write: if false;
      }
    }
    
    // Rooms
    match /rooms/{roomId} {
      allow read: if isRoomMember(roomId);
      allow create: if isAuthenticated();
      allow update, delete: if isRoomMember(roomId) && 
        get(/databases/$(database)/documents/rooms/$(roomId)/members/$(request.auth.uid)).data.role == "owner";

      match /members/{memberId} {
        allow read: if isRoomMember(roomId);
        allow write: if isAuthenticated() && (
          isOwner(memberId) || 
          get(/databases/$(database)/documents/rooms/$(roomId)/members/$(request.auth.uid)).data.role in ["owner", "admin"]
        );
      }
      
      match /invites/{inviteId} {
        allow read: if isAuthenticated();
        allow write: if isRoomMember(roomId) && 
          get(/databases/$(database)/documents/rooms/$(roomId)/members/$(request.auth.uid)).data.role in ["owner", "admin"];
      }

      match /messages/{messageId} {
        allow read: if isRoomMember(roomId);
        allow create: if isRoomMember(roomId) 
          && request.resource.data.senderId == request.auth.uid
          && request.resource.data.text.size() <= 1000;
        allow update, delete: if false;
      }
      
      match /sosEvents/{sosId} {
        allow read: if isRoomMember(roomId);
        allow create: if isRoomMember(roomId) && request.resource.data.senderId == request.auth.uid;
        allow update: if isRoomMember(roomId) && (
          request.resource.data.resolved == true ||
          request.resource.data.acknowledgedBy.size() > resource.data.acknowledgedBy.size()
        );
        allow delete: if false;
      }
    }
  }
}
```

---

## 4. UI/UX Design System & Rive Illustrative Hero Animation

### Premium UI Colors & Fonts
- **Theme**: Dark-first default with elegant glassmorphism and soft shadows.
- **Palette**:
  - Primary Background: `#0A0D14` (Deep Space / Navy Black)
  - Secondary Card: `#121824` (Semi-transparent with `backdrop-filter: blur(16px)`)
  - Accent / Sharing Active: `#00F2FE` to `#4FACFE` (Neon Cyan/Blue gradient)
  - Attention / Stale Warning: `#FFB300` (Warm Amber)
  - Emergency / SOS: `#FF3B30` (Crimson Red)
- **Typography**: `Outfit` or `Inter` for clean readability.
- **Haptics**: Smooth medium haptics on status changes (sharing toggled on/off), and heavy persistent vibration patterns on SOS broadcast.

### Rive Animation Spec
- **Asset**: `aura_onboarding_globe.riv`
- **Concept**: A glowing transparent holographic globe with clean, thin neon connections.
- **Inputs**:
  - `onboarding_step` (Integer, ranges `1` to `4` to control camera zoom/focus).
  - `sharing_active` (Boolean, triggers pulse waves and changes beacon colors to cyan).
  - `sos_active` (Boolean, flashes beacon color to crimson red with fast expansion waves).

---

## 5. Verification & Test Plan

### E2E Device QA Checklist
- [ ] **Auth**: Login with OTP, verify incorrect code, test account deletion (deletes user, memberships, and clears active feeds).
- [ ] **Background Tracking**: Minimalized app state on iOS & Android. Confirm status bars display green background indicators on iOS and notification persistent status on Android.
- [ ] **Blocking Verification**:
  - User A blocks User B.
  - Verify B sees A as "Location unavailable" instantly.
  - Verify B's document in A's incomingLocations ceases to receive updates.
  - Verify Firestore Security rules reject B requesting A's collection directly.
- [ ] **SOS Dispatch**:
  - Verify 1.5-second long press sends the alert.
  - Confirm SOS message delivery bypasses silent modes (where DND/Critical notifications permitted).

---

## 6. Open Questions for the User

> [!IMPORTANT]
> Please review the following key decisions before we proceed:
> 1. **Universal Link Domain**: What domain or hosting endpoint will you use for the App Links / Universal Links (`invite.aura.app` or Firebase dynamic links)?
> 2. **Map Provider Key**: Do you have existing Google Maps API Keys for iOS & Android ready, or should we document the exact restricted scopes for setup?
> 3. **Apple Critical Alerts Entitlement**: Has your developer account already requested and been granted the `com.apple.developer.usernotifications.critical-alerts` entitlement by Apple? If not, we will default to high-priority alerts.
