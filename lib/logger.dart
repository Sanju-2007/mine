import 'package:flutter/foundation.dart';

/// Logs a message to the console safely by redacting sensitive data.
void logSafe(String message) {
  if (kDebugMode) {
    // Regular expression to identify and redact sensitive information
    final sanitized = message
        .replaceAll(RegExp(r'\b\d{6}\b'), '[OTP REDACTED]') // OTPs
        .replaceAll(RegExp(r'AIzaSy[A-Za-z0-9_-]{33}'), '[API_KEY REDACTED]') // API Keys
        .replaceAll(RegExp(r'Bearer\s+[A-Za-z0-9\-\._~\+\/]+={0,2}'), 'Bearer [TOKEN REDACTED]') // Bearer tokens
        .replaceAll(RegExp(r'-?\d{1,3}\.\d{4,15}'), '[COORD REDACTED]'); // Precise Coordinates

    debugPrint(sanitized);
  }
}
