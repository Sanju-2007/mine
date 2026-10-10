import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // Import kIsWeb constant
import 'package:permission_handler/permission_handler.dart';
import '../widgets/route_transition.dart';
import 'home_screen.dart';

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  bool _notificationGranted = false;
  bool _locationGranted = false;
  bool _backgroundGranted = false;
  bool _contactsGranted = false;

  @override
  void initState() {
    super.initState();
    _checkInitialPermissions();
  }

  Future<void> _checkInitialPermissions() async {
    if (kIsWeb) {
      // Mock permissions state for web browser testing
      setState(() {
        _notificationGranted = true;
        _locationGranted = true;
        _backgroundGranted = false;
        _contactsGranted = false;
      });
      return;
    }

    try {
      final notification = await Permission.notification.status;
      final location = await Permission.locationWhenInUse.status;
      final background = await Permission.locationAlways.status;
      final contacts = await Permission.contacts.status;

      setState(() {
        _notificationGranted = notification.isGranted;
        _locationGranted = location.isGranted;
        _backgroundGranted = background.isGranted;
        _contactsGranted = contacts.isGranted;
      });
    } catch (e) {
      print("Error checking native permissions: $e");
    }
  }

  Future<void> _requestPermission(Permission permission, Function(bool) updateState) async {
    if (kIsWeb) {
      updateState(true);
      return;
    }

    try {
      final status = await permission.request();
      updateState(status.isGranted);
      
      if (status.isPermanentlyDenied) {
        _showSettingsSnackBar();
      }
    } catch (e) {
      print("Error requesting native permission: $e");
    }
  }

  void _showSettingsSnackBar() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Permission permanently denied. Please enable it in system settings."),
        action: SnackBarAction(
          label: "SETTINGS",
          onPressed: () => openAppSettings(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                "Permissions",
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Aura requires the following access privileges. Location tracking is only active when explicitly enabled by you.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF7E8B9B),
                ),
              ),
              const SizedBox(height: 32),
              
              // Notification Item
              _buildPermissionTile(
                icon: Icons.notifications_active_rounded,
                title: "Notifications",
                subtitle: "Required to receive urgent room messages and emergency SOS safety alerts.",
                isGranted: _notificationGranted,
                onTap: () => _requestPermission(Permission.notification, (v) {
                  setState(() => _notificationGranted = v);
                }),
              ),
              const SizedBox(height: 16),
              
              // Location Item
              _buildPermissionTile(
                icon: Icons.location_on_rounded,
                title: "Precise Location",
                subtitle: "Required to render your live avatar marker on active maps.",
                isGranted: _locationGranted,
                onTap: () => _requestPermission(Permission.locationWhenInUse, (v) {
                  setState(() => _locationGranted = v);
                }),
              ),
              const SizedBox(height: 16),

              // Background location Item
              _buildPermissionTile(
                icon: Icons.track_changes_rounded,
                title: "Always-on Background Tracking",
                subtitle: "Allows group members to view your safety position even when the app is closed.",
                isGranted: _backgroundGranted,
                onTap: () => _requestPermission(Permission.locationAlways, (v) {
                  setState(() => _backgroundGranted = v);
                }),
              ),
              const SizedBox(height: 16),

              // Contacts Item
              _buildPermissionTile(
                icon: Icons.contacts_rounded,
                title: "Contacts Integration (Optional)",
                subtitle: "Used to match and invite existing friends securely using hashed phone numbers.",
                isGranted: _contactsGranted,
                onTap: () => _requestPermission(Permission.contacts, (v) {
                  setState(() => _contactsGranted = v);
                }),
              ),
              
              const Spacer(),
              
              ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    AuraPageRoute(page: const HomeScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00F2FE),
                  foregroundColor: const Color(0xFF0A0D14),
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text("CONTINUE TO HOME", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF121824),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isGranted ? const Color(0xFF00F2FE).withOpacity(0.3) : const Color(0xFF1E2638),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: isGranted ? const Color(0xFF00F2FE) : const Color(0xFF7E8B9B), size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isGranted ? const Color(0xFF00F2FE).withOpacity(0.12) : const Color(0xFF1E2638),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isGranted ? "Granted" : "Grant",
                style: TextStyle(
                  color: isGranted ? const Color(0xFF00F2FE) : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
