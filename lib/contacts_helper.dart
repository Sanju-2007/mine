import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cloud_functions/cloud_functions.dart';

class AuraContactsHelper {
  // Requests Permission to access user contacts. Returns false if denied.
  static Future<bool> requestContactsPermission() async {
    PermissionStatus status = await Permission.contacts.request();
    return status == PermissionStatus.granted;
  }

  // Normalizes numbers to E.164 format
  static String normalizePhoneNumber(String rawNumber, String defaultCountryCode) {
    // Remove all non-numeric characters except leading plus sign
    String cleaned = rawNumber.replaceAll(RegExp(r'[^\d+]'), '');
    
    if (cleaned.startsWith('+')) {
      return cleaned;
    }
    
    // Add default country prefix if number starts with local formats (e.g. 0)
    if (cleaned.startsWith('0')) {
      cleaned = cleaned.substring(1);
    }
    
    return '$defaultCountryCode$cleaned';
  }

  // Calculates SHA-256 string hash for a normalized phone number
  static String hashPhoneNumber(String normalizedNumber) {
    var bytes = utf8.encode(normalizedNumber);
    var digest = sha256.convert(bytes);
    return digest.toString();
  }

  // Queries Cloud Functions to perform contact matching
  // Takes a list of raw contact phone numbers, normalizes, hashes, and matches them
  static Future<List<Map<String, dynamic>>> matchContacts(
      List<String> rawPhoneNumbers, String defaultCountryCode) async {
    
    final List<String> hashedNumbers = [];
    for (var raw in rawPhoneNumbers) {
      if (raw.trim().isEmpty) continue;
      final normalized = normalizePhoneNumber(raw, defaultCountryCode);
      final hashed = hashPhoneNumber(normalized);
      hashedNumbers.add(hashed);
    }

    if (hashedNumbers.isEmpty) return [];

    try {
      // Calls Cloud Function v2 'matchContacts'
      final result = await FirebaseFunctions.instance
          .httpsCallable('matchContacts')
          .call({
        'contacts': hashedNumbers,
      });

      if (result.data != null && result.data is List) {
        return List<Map<String, dynamic>>.from(
          (result.data as List).map((item) => Map<String, dynamic>.from(item)),
        );
      }
    } catch (e) {
      print("Error executing contact match function: $e");
    }
    return [];
  }
}
