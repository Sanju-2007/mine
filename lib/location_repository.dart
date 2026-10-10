import 'dart:async';
import 'dart:convert';
import 'package:battery_plus/battery_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'sync_manager.dart';
import 'logger.dart';

class LocationRepository {
  static final LocationRepository _instance = LocationRepository._internal();
  factory LocationRepository() => _instance;
  LocationRepository._internal();

  final Battery _battery = Battery();
  
  // Track last uploaded position and time for throttling
  Position? _lastUploadedPosition;
  DateTime? _lastUploadTime;

  // Throttling thresholds
  static const double _minDistanceMeters = 5.0; // throttle distance
  static const Duration _minInterval = Duration(seconds: 10); // throttle time

  Future<void> uploadPosition(Position position) async {
    final syncMgr = AuraSyncManager();
    
    // In sandbox, we don't need to invoke Cloud Functions
    if (syncMgr.isSandbox) {
      return;
    }

    // 1. Check if user is sharing in any rooms
    final isSharingNatively = syncMgr.rooms.any((room) {
      final members = syncMgr.getRoomMembers(room['id']);
      final myUid = FirebaseAuth.instance.currentUser?.uid;
      final me = members.firstWhere((m) => m['uid'] == myUid, orElse: () => {});
      return me['status'] == 'sharing' || me['sharingStatus'] == 'sharing';
    });

    if (!isSharingNatively) {
      // Sharing is disabled across all rooms, clear location feeds on the server
      await clearFeedsOnServer();
      return;
    }

    // 2. Throttling checks
    final now = DateTime.now();
    if (_lastUploadedPosition != null && _lastUploadTime != null) {
      final double distance = Geolocator.distanceBetween(
        _lastUploadedPosition!.latitude,
        _lastUploadedPosition!.longitude,
        position.latitude,
        position.longitude,
      );
      final duration = now.difference(_lastUploadTime!);

      // Check battery state for aggressive throttling
      int batteryLevel = 100;
      try {
        batteryLevel = await _battery.batteryLevel;
      } catch (_) {}

      final minInterval = batteryLevel < 15 ? const Duration(seconds: 30) : _minInterval;
      final minDistance = batteryLevel < 15 ? 15.0 : _minDistanceMeters;

      if (distance < minDistance && duration < minInterval) {
        // Throttle this upload
        return;
      }
    }

    // Update trackers
    _lastUploadedPosition = position;
    _lastUploadTime = now;

    // Get battery information
    int batteryLevel = 100;
    bool isCharging = false;
    try {
      batteryLevel = await _battery.batteryLevel;
      final state = await _battery.batteryState;
      isCharging = state == BatteryState.charging;
    } catch (_) {}

    final payload = {
      'latitude': position.latitude,
      'longitude': position.longitude,
      'accuracy': position.accuracy,
      'speed': position.speed,
      'heading': position.heading,
      'altitude': position.altitude,
      'timestamp': position.timestamp.millisecondsSinceEpoch,
      'batteryPercentage': batteryLevel,
      'isCharging': isCharging,
    };

    await _executeUpload(payload);
  }

  Future<void> uploadLocationMap(Map<String, dynamic> locationData) async {
    final lat = (locationData['latitude'] ?? 0.0) as double;
    final lng = (locationData['longitude'] ?? 0.0) as double;
    final accuracy = (locationData['accuracy'] ?? 0.0) as double;
    final speed = (locationData['speed'] ?? 0.0) as double;
    final heading = (locationData['heading'] ?? 0.0) as double;
    final altitude = (locationData['altitude'] ?? 0.0) as double;
    final timestampVal = locationData['timestamp'];
    final timestamp = timestampVal is int 
        ? DateTime.fromMillisecondsSinceEpoch(timestampVal) 
        : DateTime.now();

    final position = Position(
      latitude: lat,
      longitude: lng,
      accuracy: accuracy,
      speed: speed,
      heading: heading,
      altitude: altitude,
      timestamp: timestamp,
      speedAccuracy: 0,
      headingAccuracy: 0,
      altitudeAccuracy: 0,
    );

    await uploadPosition(position);
  }

  Future<void> clearFeedsOnServer() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final token = await user.getIdToken();
    if (token == null) return;

    final url = Uri.parse('${AuraSyncManager().functionsBaseUrl}/updateLocation');
    try {
      await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          // Empty body triggers clearFeeds(uid) on the server
        }),
      );
    } catch (_) {}
  }

  Future<void> _executeUpload(Map<String, dynamic> payload, {int retryCount = 0}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final token = await user.getIdToken(true); // Force token refresh
    if (token == null) return;

    final url = Uri.parse('${AuraSyncManager().functionsBaseUrl}/updateLocation');
    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode(payload),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        logSafe("Failed to upload location (status ${response.statusCode})");
        if (response.statusCode >= 500 && retryCount < 3) {
          await Future.delayed(Duration(seconds: 2 * (retryCount + 1)));
          await _executeUpload(payload, retryCount: retryCount + 1);
        }
      }
    } catch (e) {
      logSafe("Network error uploading location update: $e");
      if (retryCount < 3) {
        await Future.delayed(Duration(seconds: 2 * (retryCount + 1)));
        await _executeUpload(payload, retryCount: retryCount + 1);
      }
    }
  }
}
