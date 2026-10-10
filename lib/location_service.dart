import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'; // Import kIsWeb constant
import 'package:permission_handler/permission_handler.dart';
import 'native_channel.dart';
import 'location_repository.dart';

class AuraLocationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final AuraLocationChannel _nativeChannel = AuraLocationChannel();

  // Streams active incoming locations for the logged in user
  Stream<QuerySnapshot<Map<String, dynamic>>> getIncomingLocationsStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception("User must be authenticated to stream locations.");
    }
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('incomingLocations')
        .snapshots();
  }

  // Requests permission. Resolves to false if denied.
  Future<bool> requestLocationPermissions() async {
    if (kIsWeb) return true; // Bypass on web
    
    // Request precise location permission
    PermissionStatus whenInUseStatus = await Permission.locationWhenInUse.request();
    if (whenInUseStatus != PermissionStatus.granted) {
      return false;
    }
    return true;
  }

  // Request background/always permission explicitly
  Future<bool> requestBackgroundLocationPermission() async {
    if (kIsWeb) return true; // Bypass on web
    
    PermissionStatus alwaysStatus = await Permission.locationAlways.request();
    return alwaysStatus == PermissionStatus.granted;
  }

  // Toggle location sharing status in a specific room
  Future<void> toggleRoomSharing(String roomId, bool enableSharing) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    final String targetStatus = enableSharing ? "sharing" : "paused";

    // 1. Update the status in the room's members subcollection
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('members')
        .doc(uid)
        .update({
      'sharingStatus': targetStatus,
    });

    // 2. Adjust local background tracking state based on active rooms
    await _evaluateLocalTrackingState();

    // 3. If sharing was disabled, immediately clear remote feeds if no active sharing remains
    if (!enableSharing) {
      final sharingRoomsQuery = await _firestore
          .collectionGroup('members')
          .where('uid', isEqualTo: uid)
          .where('sharingStatus', isEqualTo: 'sharing')
          .limit(1)
          .get();

      if (sharingRoomsQuery.docs.isEmpty) {
        await LocationRepository().clearFeedsOnServer();
      }
    }
  }

  // Evaluates if the native services need to be active
  Future<void> _evaluateLocalTrackingState() async {
    if (kIsWeb) return; // Native services are only supported on native mobile apps
    
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      await _nativeChannel.stopTracking();
      return;
    }

    // Check if user is sharing in any rooms
    final sharingRoomsQuery = await _firestore
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .where('sharingStatus', isEqualTo: 'sharing')
        .limit(1)
        .get();

    if (sharingRoomsQuery.docs.isNotEmpty) {
      // Check if user has consented to background tracking
      final settingsSnap = await _firestore
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc('settings')
          .get();

      final backgroundConsent = settingsSnap.data()?['backgroundTrackingConsent'] ?? false;
      
      // Start tracking natively
      await _nativeChannel.startTracking(background: backgroundConsent);
    } else {
      // Stop tracking since no rooms are actively sharing
      await _nativeChannel.stopTracking();
    }
  }

  // Set unilateral block between users
  Future<void> blockUser(String targetUid) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    final batch = _firestore.batch();
    
    // 1. Add to blockers collection
    final blockRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('blocks')
        .doc(targetUid);
        
    batch.set(blockRef, {
      'blockedAt': FieldValue.serverTimestamp(),
    });

    // 2. Delete the blocked user's coordinate from the blocker's feed
    final blockerFeedRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('incomingLocations')
        .doc(targetUid);
    batch.delete(blockerFeedRef);

    // 3. Delete the blocker's location from the blocked user's feed
    final blockedFeedRef = _firestore
        .collection('users')
        .doc(targetUid)
        .collection('incomingLocations')
        .doc(uid);
    batch.delete(blockedFeedRef);

    await batch.commit();
  }

  // Remove blocks
  Future<void> unblockUser(String targetUid) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('blocks')
        .doc(targetUid)
        .delete();
  }
}
