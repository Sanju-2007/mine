import 'dart:async';
import 'package:flutter/material.dart';
import 'package:battery_plus/battery_plus.dart';
import '../widgets/route_transition.dart';
import '../room_store.dart';
import '../sync_manager.dart';
import '../location_service.dart';
import 'create_room_screen.dart';
import 'room_map_screen.dart';
import 'privacy_settings_screen.dart';
import 'sos_screen.dart';
import '../rive_hero.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _globalSharing = true;

  final Battery _battery = Battery();
  int _batteryLevel = 100;
  StreamSubscription<BatteryState>? _batteryStateSub;

  // Rooms list dynamically populated from AuraSyncManager
  List<Map<String, dynamic>> get _rooms => AuraSyncManager().rooms;

  // Live activity status feed
  final List<Map<String, dynamic>> _activities = [
    {"user": "GPS Service", "action": "live location active", "time": "now", "icon": Icons.my_location_rounded, "color": const Color(0xFF00F2FE)},
    {"user": "Security Shield", "action": "SOS DND bypass enabled", "time": "ready", "icon": Icons.security_rounded, "color": const Color(0xFF4FACFE)},
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    RoomStore().addListener(_onRoomStoreUpdated);
    AuraSyncManager().addListener(_onRoomStoreUpdated);
    _initBattery();
  }

  Future<void> _initBattery() async {
    try {
      final level = await _battery.batteryLevel;
      if (mounted) {
        setState(() {
          _batteryLevel = level;
        });
      }
    } catch (_) {}

    _batteryStateSub = _battery.onBatteryStateChanged.listen((_) async {
      try {
        final level = await _battery.batteryLevel;
        if (mounted) {
          setState(() {
            _batteryLevel = level;
          });
        }
      } catch (_) {}
    });
  }

  void _onRoomStoreUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _batteryStateSub?.cancel();
    RoomStore().removeListener(_onRoomStoreUpdated);
    AuraSyncManager().removeListener(_onRoomStoreUpdated);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final int sharingNowCount = _globalSharing 
        ? _rooms.fold(0, (sum, room) => sum + (room['sharingCount'] as int? ?? 0))
        : 0;

    final incomingInvitations = AuraSyncManager().incomingInvitations;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "AURA",
          style: TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          // Pending Invitations Mailbox Notification Badge
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: Icon(
                  Icons.mark_email_unread_outlined,
                  color: incomingInvitations.isNotEmpty ? const Color(0xFF00F2FE) : Colors.white,
                ),
                onPressed: () => _showPendingRequestsDialog(context),
              ),
              if (incomingInvitations.isNotEmpty)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xFF00F2FE),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      "${incomingInvitations.length}",
                      style: const TextStyle(
                        color: Color(0xFF0A0D14),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.shield_outlined, color: Color(0xFFFF3B30)),
            onPressed: () {
              Navigator.push(
                context,
                AuraPageRoute(page: const SosScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: Colors.white),
            onPressed: () {
              Navigator.push(
                context,
                AuraPageRoute(page: const PrivacySettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            
            // Safety Command Center HUD Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF121824).withOpacity(0.55),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: _globalSharing 
                      ? const Color(0xFF00F2FE).withOpacity(0.2) 
                      : const Color(0xFFFFB300).withOpacity(0.2),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 20,
                  )
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Mini-globe HUD indicator
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0A0D14),
                          border: Border.all(color: const Color(0xFF1E2638)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(35),
                          child: AuraRiveHero(
                            onboardingProgress: 0,
                            isSharing: _globalSharing,
                            sosActive: false,
                            connectionsCount: 3,
                            isMiniGlobe: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      
                      // Active tracking info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "SAFETY COVERAGE",
                              style: TextStyle(
                                color: Color(0xFF7E8B9B),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedBuilder(
                              animation: _pulseController,
                              builder: (context, child) {
                                return Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _globalSharing 
                                            ? const Color(0xFF00F2FE).withOpacity(0.5 + (_pulseController.value * 0.5))
                                            : const Color(0xFFFFB300),
                                        boxShadow: _globalSharing ? [
                                          BoxShadow(
                                            color: const Color(0xFF00F2FE).withOpacity(0.3 * _pulseController.value),
                                            blurRadius: 8,
                                            spreadRadius: 2,
                                          )
                                        ] : [],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _globalSharing ? "Sharing Live" : "Location Paused",
                                      style: TextStyle(
                                        color: _globalSharing ? const Color(0xFF00F2FE) : const Color(0xFFFFB300),
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      
                      // Safety Switch
                      Switch.adaptive(
                        value: _globalSharing,
                        activeColor: const Color(0xFF00F2FE),
                        onChanged: (value) async {
                          setState(() {
                            _globalSharing = value;
                          });
                          final rooms = AuraSyncManager().rooms;
                          for (final r in rooms) {
                            await AuraLocationService().toggleRoomSharing(r["id"], value);
                          }
                        },
                      ),
                    ],
                  ),
                  const Divider(color: Color(0xFF1E2638), height: 32),
                  
                  // Glowing Stats grid cards
                  Row(
                    children: [
                      _buildGlowingStatCard("Active Rooms", "${_rooms.length}", Icons.grid_view_rounded, const Color(0xFF00F2FE)),
                      const SizedBox(width: 12),
                      _buildGlowingStatCard("Sharing Now", "$sharingNowCount", Icons.sensors_rounded, const Color(0xFF4FACFE)),
                      const SizedBox(width: 12),
                      _buildGlowingStatCard("Battery Status", "$_batteryLevel%", Icons.battery_saver_rounded, const Color(0xFF00F2FE)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            
            // Recent Alerts Ticker
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF121824).withOpacity(0.4),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E2638)),
              ),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _activities.length,
                itemBuilder: (context, index) {
                  final act = _activities[index];
                  return Container(
                    margin: const EdgeInsets.only(right: 24),
                    child: Row(
                      children: [
                        Icon(act["icon"], color: act["color"], size: 14),
                        const SizedBox(width: 8),
                        Text(
                          "${act["user"]} ${act["action"]}",
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          act["time"],
                          style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            
            // Rooms Section Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Trusted Rooms",
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.8,
                  ),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => _showJoinRoomDialog(context),
                      icon: const Icon(Icons.group_add_rounded, color: Color(0xFF4FACFE), size: 16),
                      label: const Text(
                        "JOIN",
                        style: TextStyle(color: Color(0xFF4FACFE), fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          AuraPageRoute(page: const CreateRoomScreen()),
                        );
                      },
                      icon: const Icon(Icons.add, color: Color(0xFF00F2FE), size: 16),
                      label: const Text(
                        "CREATE",
                        style: TextStyle(color: Color(0xFF00F2FE), fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            
            // Rooms glassmorphic list or empty state banner
            Expanded(
              child: _rooms.isEmpty
                  ? Center(
                      child: Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121824).withOpacity(0.6),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFF1E2638)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.shield_moon_outlined, size: 48, color: Color(0xFF00F2FE)),
                            const SizedBox(height: 16),
                            const Text(
                              "No Trusted Rooms Yet",
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              "You are User #1! Create your first room to start live location sharing.",
                              style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  AuraPageRoute(page: const CreateRoomScreen()),
                                );
                              },
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text("CREATE YOUR FIRST ROOM", style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF00F2FE),
                                foregroundColor: const Color(0xFF0A0D14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            )
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _rooms.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                  final room = _rooms[index];
                  final isSharing = (room['sharingCount'] ?? 0) > 0;
                  final borderGlow = room['color'] is Color ? room['color'] as Color : const Color(0xFF00F2FE);
                  final icon = room['icon'] is IconData ? room['icon'] as IconData : Icons.security_rounded;
                  final lastUpdate = room['lastUpdate'] ?? "Just synced";
                  
                  return Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF121824).withOpacity(0.5),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSharing ? borderGlow.withOpacity(0.25) : const Color(0xFF1E2638),
                        width: 1.2,
                      ),
                    ),
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          AuraPageRoute(
                            page: RoomMapScreen(
                              roomId: room['id'],
                              roomName: room['name'],
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        child: Row(
                          children: [
                            // Room avatar with glowing state rings
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSharing ? borderGlow.withOpacity(0.4) : const Color(0xFF1E2638),
                                  width: 1.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFF1E2638),
                                child: Icon(icon, color: borderGlow, size: 22),
                              ),
                            ),
                            const SizedBox(width: 16),
                            
                            // Room text stats
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    room['name'],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold, 
                                      color: Colors.white, 
                                      fontSize: 16,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Text(
                                        "${room['sharingCount']} sharing",
                                        style: TextStyle(
                                          color: isSharing ? borderGlow : const Color(0xFF7E8B9B),
                                          fontSize: 12,
                                          fontWeight: isSharing ? FontWeight.bold : FontWeight.normal,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Text("•", style: TextStyle(color: Color(0xFF1E2638))),
                                      const SizedBox(width: 6),
                                      Text(
                                        "${room['membersCount']} members",
                                        style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            
                            // Chevron trigger & time
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: borderGlow.withOpacity(0.7)),
                                const SizedBox(height: 8),
                                Text(
                                  lastUpdate,
                                  style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Glowing micro cards inside safety HUD
  Widget _buildGlowingStatCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0D14).withOpacity(0.8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E2638)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 9, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // Join Room Modal Dialog Sheet
  void _showJoinRoomDialog(BuildContext context) {
    final TextEditingController codeController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: const Color(0xFF121824),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: const Color(0xFF1E2638)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Join Trusted Room",
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF7E8B9B)),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  "Enter the 6-digit Invite Code or Room ID provided by the room owner.",
                  style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: codeController,
                  style: const TextStyle(color: Colors.white, letterSpacing: 2, fontWeight: FontWeight.bold),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: "e.g., 684912",
                    hintStyle: const TextStyle(color: Color(0xFF7E8B9B), letterSpacing: 0),
                    prefixIcon: const Icon(Icons.vpn_key_outlined, color: Color(0xFF00F2FE)),
                    filled: true,
                    fillColor: const Color(0xFF0A0D14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFF1E2638)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFF00F2FE)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    final code = codeController.text.trim();
                    if (code.isEmpty) return;

                    AuraSyncManager().submitJoinRequest(code);
                    Navigator.pop(context);

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("⏳ Request sent to Room Owner ($code)! Waiting for approval..."),
                        backgroundColor: const Color(0xFF00F2FE),
                        duration: const Duration(seconds: 4),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F2FE),
                    foregroundColor: const Color(0xFF0A0D14),
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text("SEND JOIN REQUEST", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Pending Room Invitations Mailbox Dialog Sheet
  void _showPendingRequestsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final invitations = AuraSyncManager().incomingInvitations;

            return Container(
              padding: const EdgeInsets.all(28),
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.65,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF121824),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(color: const Color(0xFF1E2638)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Room Invitations",
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF7E8B9B)),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Accept invitations from users inviting you to join their trusted rooms.",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: invitations.isEmpty
                        ? const Center(
                            child: Text(
                              "No invitations at the moment.",
                              style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: invitations.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final invite = invitations[index];
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A0D14),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFF1E2638)),
                                ),
                                child: Row(
                                  children: [
                                    const CircleAvatar(
                                      backgroundColor: Color(0xFF1E2638),
                                      child: Icon(Icons.mail_outline_rounded, color: Color(0xFF00F2FE)),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            invite["roomName"] ?? "Room Invitation",
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            "Invited by: ${invite["invitedBy"]}",
                                            style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.close, color: Color(0xFFFF3B30)),
                                          onPressed: () async {
                                            await AuraSyncManager().declineInvitation(invite["id"]);
                                            setModalState(() {});
                                          },
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF00F2FE)),
                                          onPressed: () async {
                                            await AuraSyncManager().acceptInvitation(invite["id"]);
                                            setModalState(() {});
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text("Joined ${invite["roomName"]} successfully!")),
                                              );
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
