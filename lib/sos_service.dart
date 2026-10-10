import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'sync_manager.dart';

class AuraSosService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  // Triggers SOS alert sequence
  Future<String?> initiateSos(String roomId) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    final token = await user.getIdToken();
    if (token == null) return null;

    // Trigger immediate high-accuracy location capture (up to 5 seconds timeout)
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 5),
      );
    } catch (e) {
      print("Could not obtain high-accuracy GPS for emergency: $e");
    }

    // Heavy haptic feedback pattern representing critical action
    await HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 150));
    await HapticFeedback.heavyImpact();

    // Fire Cloud Function
    final url = Uri.parse('${AuraSyncManager().functionsBaseUrl}/triggerSOS');
    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'roomId': roomId,
          'latitude': position?.latitude,
          'longitude': position?.longitude,
          'accuracy': position?.accuracy,
        }),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        return data['sosId'] as String?;
      } else {
        print("Failed to dispatch SOS: ${response.body}");
      }
    } catch (e) {
      print("Network failure sending SOS request: $e");
    }
    return null;
  }

  // Resolves/Cancels an active SOS state
  Future<void> resolveSos(String roomId, String sosId) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final docRef = roomId == "universal" || roomId == "global" || roomId.isEmpty
        ? _firestore.collection('sosEvents').doc(sosId)
        : _firestore.collection('rooms').doc(roomId).collection('sosEvents').doc(sosId);

    await docRef.update({
      'resolved': true,
      'resolvedAt': FieldValue.serverTimestamp(),
      'resolvedBy': user.uid,
    });
  }

  // Acknowledges an active SOS alert (letting sender know they saw it)
  Future<void> acknowledgeSos(String roomId, String sosId) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final docRef = roomId == "universal" || roomId == "global" || roomId.isEmpty
        ? _firestore.collection('sosEvents').doc(sosId)
        : _firestore.collection('rooms').doc(roomId).collection('sosEvents').doc(sosId);

    await docRef.update({
      'acknowledgedBy': FieldValue.arrayUnion([user.uid]),
    });
  }

  // Stream active SOS alerts in a room
  Stream<QuerySnapshot<Map<String, dynamic>>> getActiveSosStream(String roomId) {
    if (roomId == "universal" || roomId == "global" || roomId.isEmpty) {
      return _firestore
          .collection('sosEvents')
          .where('resolved', isEqualTo: false)
          .snapshots();
    }
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('sosEvents')
        .where('resolved', isEqualTo: false)
        .snapshots();
  }
}
