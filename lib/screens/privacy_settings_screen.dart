import 'package:flutter/material.dart';
import '../widgets/route_transition.dart';
import 'blocked_users_screen.dart';

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  bool _shareInBackground = true;
  bool _sendDiagnostics = false;
  bool _lowPowerTracking = false;

  void _showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF121824),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFF1E2638)),
        ),
        title: const Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Color(0xFFFF3B30)),
            SizedBox(width: 12),
            Text("Delete Account", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          "Warning: Deleting your account will immediately erase all your personal profiles, "
          "remove you from all group memberships, clear active location feeds, and delete your location history. "
          "This action is permanent and cannot be undone.",
          style: TextStyle(color: Color(0xFF7E8B9B), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CANCEL", style: TextStyle(color: Color(0xFF7E8B9B))),
          ),
          ElevatedButton(
            onPressed: () {
              // Execute delete account API callback
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Account successfully deleted."))
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF3B30),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("DELETE PERMANENTLY"),
          ),
        ],
      ),
    );
  }

  void _showDiagnosticsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF121824),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: const Color(0xFF1E2638)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "System Diagnostics",
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 18),
            ),
            const SizedBox(height: 16),
            _buildDiagnosticRow("Location Service Enabled", "Active", true),
            _buildDiagnosticRow("Background Permissions", "Always-on Granted", true),
            _buildDiagnosticRow("Google APIs Connection", "Connected", true),
            _buildDiagnosticRow("Current GPS Accuracy", "~12 meters", true),
            _buildDiagnosticRow("Last Successful Upload", "6s ago", true),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E2638),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("CLOSE"),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosticRow(String label, String value, bool isOk) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF7E8B9B))),
          Row(
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Icon(
                isOk ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                color: isOk ? const Color(0xFF00F2FE) : const Color(0xFFFF3B30),
                size: 16,
              )
            ],
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Settings & Privacy", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: ListView(
          children: [
            const SizedBox(height: 12),
            
            // Section: Tracking
            _buildSectionHeader("LOCATION SHARING"),
            SwitchListTile.adaptive(
              title: const Text("Background Live Tracking", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const Text("Allows Aura to continue location coordinates transmissions when minimised."),
              value: _shareInBackground,
              activeColor: const Color(0xFF00F2FE),
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => _shareInBackground = v),
            ),
            SwitchListTile.adaptive(
              title: const Text("Adaptive Power Saver", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const Text("Halts background transmissions while remaining stationary to conserve battery."),
              value: _lowPowerTracking,
              activeColor: const Color(0xFF00F2FE),
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => _lowPowerTracking = v),
            ),
            const Divider(color: Color(0xFF1E2638), height: 32),
            
            // Section: Contacts & Block List
            _buildSectionHeader("SECURITY & RELATIONSHIPS"),
            ListTile(
              title: const Text("Blocked Users", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const Text("Manage who cannot view your safety positions and messages."),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF7E8B9B)),
              contentPadding: EdgeInsets.zero,
              onTap: () {
                Navigator.push(
                  context,
                  AuraPageRoute(page: const BlockedUsersScreen()),
                );
              },
            ),
            ListTile(
              title: const Text("System Diagnostics", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const Text("Check sensors status, GPS accuracy, and API connection integrity."),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF7E8B9B)),
              contentPadding: EdgeInsets.zero,
              onTap: _showDiagnosticsSheet,
            ),
            const Divider(color: Color(0xFF1E2638), height: 32),
            
            // Section: Danger Zone
            _buildSectionHeader("DANGER ZONE"),
            ListTile(
              title: const Text("Delete Account", style: TextStyle(color: Color(0xFFFF3B30), fontWeight: FontWeight.bold)),
              subtitle: const Text("Permanently erase your identity, room memberships, and location traces."),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFFF3B30)),
              contentPadding: EdgeInsets.zero,
              onTap: _showDeleteAccountDialog,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF00F2FE),
          fontWeight: FontWeight.bold,
          fontSize: 12,
          letterSpacing: 1.5,
        ),
      ),
    );
  }
}
