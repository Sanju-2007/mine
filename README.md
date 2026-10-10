# Aura - Privacy-First Live Location Sharing

Aura is a production-grade live location-sharing application built for trusted groups (family, travel teams, friends). Aura guarantees strict user privacy controls (such as unilateral blocking and pause controls) using an **Authorized Per-Viewer Feed** architecture. Blocked users never receive location coordinates in their client-side database.

---

## 📱 Technology Stack & Platform Bridges

- **UI Framework**: Flutter / FlutterFlow
- **Database**: Cloud Firestore (Real-time updates)
- **Push Services**: Firebase Cloud Messaging (FCM) & Apple Push Notification service (APNs)
- **Maps**: Google Maps SDK & Google Routes API
- **iOS Location Bridge**: Core Location with custom Swift background recovery (`AuraLocationManager.swift`)
- **Android Location Bridge**: Fused Location Provider with custom Kotlin location foreground service (`LocationForegroundService.kt`)
- **Secure Backend**: Node.js Firebase Functions v2 in TypeScript

---

## 📁 Repository Directory Structure

```
├── android/
│   └── app/
│       src/main/
│           ├── AndroidManifest.xml (Permissions & Foreground service config)
│           └── kotlin/com/aura/app/
│               ├── LocationForegroundService.kt (Foreground location tracking)
│               └── MainActivity.kt (Method channel mapping & DND controls)
├── ios/
│   └── Runner/
│       ├── AppDelegate.swift (Platform channels launch setup)
│       ├── AuraLocationManager.swift (CoreLocation background tracking)
│       └── Info.plist (Permissions descriptions & background modes)
├── functions/
│   ├── src/
│   │   └── index.ts (v2 Cloud Functions: Location Fan-out, SOS Alerts)
│   ├── package.json
│   └── tsconfig.json
├── lib/
│   ├── contacts_helper.dart (SHA-256 phone normalization & matching)
│   ├── location_service.dart (Firestore room status toggles)
│   ├── main.dart (UI home page & visual states)
│   ├── native_channel.dart (Flutter-to-Native method channel)
│   ├── rive_hero.dart (Rive onboarding animations loader widget)
│   └── sos_service.dart (Hold-to-send SOS dispatcher)
├── firestore.rules (Strict membership & blocking access rules)
├── pubspec.yaml (Flutter project dependencies)
└── .env.example (Environment keys and template)
```

---

## 🛠️ Local Setup & Installations

### Prerequisites
- Flutter SDK (v3.0.0+)
- Node.js (v18+)
- Firebase CLI (`npm install -g firebase-tools`)

### Setup Instructions

1. **Get Flutter Dependencies**:
   ```bash
   flutter pub get
   ```

2. **Configure Native API Keys**:
   - **Android**: Replace your key inside `android/app/src/main/AndroidManifest.xml` or inject it via Gradle.
   - **iOS**: Add your key inside `ios/Runner/AppDelegate.swift` or `Info.plist`.

3. **Install Functions Dependencies**:
   ```bash
   cd functions
   npm install
   ```

4. **Build and Start Firebase Local Emulator**:
   ```bash
   npm run serve
   ```

---

## 🚀 Firebase Deployment

### Deploy Security Rules
```bash
firebase deploy --only firestore:rules
```

### Deploy Cloud Functions
```bash
cd functions
npm run build
firebase deploy --only functions
```

---

## 🔒 Security & Privacy Implementation Details

### 1. Authorized Per-Viewer Feed
Aura does *not* write location data into shared room subcollections. Location is written by a secure endpoint (`updateLocation`) that fetches active rooms, resolves members, filters blocks mutually, and writes only to the authorized members' `incomingLocations` subcollections.
A blocked user's document in the feed is deleted instantly, preventing coordinate leaks.

### 2. SOS Emergency Alerts
- **Hold-to-send**: Triggers only when held for 1.5 seconds.
- **Android DND Bypass**: Emits notification on `aura_sos_alerts` channel with high-priority attributes. If the user grants "Notification Policy Access," the sound will play even if the device is set to Do Not Disturb.
- **iOS Critical Alerts**: Triggers APNs payloads with `"sound": "critical"`. Note that this requires the Apple Critical Alerts entitlement (`com.apple.developer.usernotifications.critical-alerts`) approved on your Apple Developer Account. If not approved, it falls back to a normal high-priority notification channel.
