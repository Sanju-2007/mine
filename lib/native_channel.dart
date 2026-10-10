import 'dart:async';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'location_repository.dart';
import 'sync_manager.dart';

class AuraLocationChannel {
  static const MethodChannel _channel = MethodChannel('com.aura.app/location');
  
  static final AuraLocationChannel _instance = AuraLocationChannel._internal();
  factory AuraLocationChannel() => _instance;
  AuraLocationChannel._internal() {
    _channel.setMethodCallHandler(_handleMethodCall);
    
    // Auto-update native services with fresh bearer tokens on state/token shifts
    FirebaseAuth.instance.idTokenChanges().listen((user) async {
      if (user != null) {
        try {
          final token = await user.getIdToken();
          final uploadUrl = "${AuraSyncManager().functionsBaseUrl}/updateLocation";
          await _channel.invokeMethod('updateAuthToken', {
            'token': token,
            'uploadUrl': uploadUrl,
          });
        } catch (_) {}
      }
    });
  }

  final _locationController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onLocationUpdate => _locationController.stream;

  final _permissionController = StreamController<int>.broadcast();
  Stream<int> get onPermissionChanged => _permissionController.stream;

  Future<bool> startTracking({required bool background}) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final token = await user?.getIdToken() ?? "";
      final uploadUrl = "${AuraSyncManager().functionsBaseUrl}/updateLocation";
      
      final bool result = await _channel.invokeMethod('startTracking', {
        'background': background,
        'token': token,
        'uploadUrl': uploadUrl,
      });
      return result;
    } on PlatformException catch (e) {
      print("Failed to start tracking: ${e.message}");
      return false;
    }
  }

  Future<bool> stopTracking() async {
    try {
      final bool result = await _channel.invokeMethod('stopTracking');
      return result;
    } on PlatformException catch (e) {
      print("Failed to stop tracking: ${e.message}");
      return false;
    }
  }

  Future<bool> checkDndAccess() async {
    try {
      final bool result = await _channel.invokeMethod('checkDndAccess');
      return result;
    } on PlatformException {
      return true; // Non-supported platforms default to true
    }
  }

  Future<void> requestDndAccess() async {
    try {
      await _channel.invokeMethod('requestDndAccess');
    } on PlatformException catch (e) {
      print("Failed to request DND access: ${e.message}");
    }
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onLocationUpdate':
        final Map<dynamic, dynamic> data = call.arguments;
        final payload = Map<String, dynamic>.from(data);
        _locationController.add(payload);
        // Forward location update to Firebase Cloud Function via unified repository
        await LocationRepository().uploadLocationMap(payload);
        break;
      case 'onPermissionChanged':
        final int status = call.arguments;
        _permissionController.add(status);
        break;
      case 'onServiceStopped':
        print("Location service was stopped by user request via foreground notification");
        break;
      default:
        print("Unimplemented method: ${call.method}");
    }
  }
}
