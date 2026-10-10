# Walkthrough - Aura Location-Sharing App

We have completed the implementation of the backend and native client codebase for **Aura**, the privacy-first live location-sharing application.

---

## 🧩 Architectural Implementation & File Map

Here is the list of files built in the workspace:

### 1. Flutter Client Bridge (Dart)
- [pubspec.yaml](file:///Users/sanju/mine/pubspec.yaml): Project properties and dependencies (Firebase, Maps, Rive, Crypto).
- [main.dart](file:///Users/sanju/mine/lib/main.dart): Main app entry point, Dark/Light visual styling, and live coordinate display.
- [native_channel.dart](file:///Users/sanju/mine/lib/native_channel.dart): Method Channel bridge mapping events from native iOS/Android services.
- [location_service.dart](file:///Users/sanju/mine/lib/location_service.dart): Logic for updating status within rooms, handling permission checks, and database updates.
- [contacts_helper.dart](file:///Users/sanju/mine/lib/contacts_helper.dart): Normalization and SHA-256 phone number hashing to protect contact privacy.
- [rive_hero.dart](file:///Users/sanju/mine/lib/rive_hero.dart): Custom Rive widget displaying holographic globe animation, complete with design fallbacks.
- [sos_service.dart](file:///Users/sanju/mine/lib/sos_service.dart): Initiator for emergency SOS, checking accuracy, and handling hold-to-send timers.

### 2. iOS Core Location Background Manager (Swift)
- [AuraLocationManager.swift](file:///Users/sanju/mine/ios/Runner/AuraLocationManager.swift): Background tracking using Core Location, battery status monitoring, and delegate callbacks.
- [AppDelegate.swift](file:///Users/sanju/mine/ios/Runner/AppDelegate.swift): Initializer binding method channels and listening to background relaunch signals.
- [Info.plist](file:///Users/sanju/mine/ios/Runner/Info.plist): Setup for permissions descriptions and background execution modes.

### 3. Android Foreground Service & Permissions (Kotlin)
- [LocationForegroundService.kt](file:///Users/sanju/mine/android/app/src/main/kotlin/com/aura/app/LocationForegroundService.kt): Persistent background tracker of type `location`, including Ongoing Notification action bindings and high-importance SOS sound channels.
- [MainActivity.kt](file:///Users/sanju/mine/android/app/src/main/kotlin/com/aura/app/MainActivity.kt): Coordinator dispatching service coordinates back to Dart and checking DND bypass permissions.
- [AndroidManifest.xml](file:///Users/sanju/mine/android/app/src/main/AndroidManifest.xml): Platform permissions, location foreground types, and universal links receiver.

### 4. Secure Backend (TypeScript & Security Rules)
- [index.ts](file:///Users/sanju/mine/functions/src/index.ts): Firebase Cloud Functions v2 for locations update (per-viewer block filtering), invitation checks, and multiplatform SOS notifications.
- [firestore.rules](file:///Users/sanju/mine/firestore.rules): Database constraints guarding direct coordinate access, text chat message size, and blocking restrictions.

---

## ⚡ Setup & Verification Instructions

### Environment Setup
1. Duplicate and configure the template:
   ```bash
   cp .env.example .env
   ```
2. See the details in the [README.md](file:///Users/sanju/mine/README.md) for deploying security rules, local functions compiling, and integrating restricted API keys for Android/iOS Google Maps SDKs.
