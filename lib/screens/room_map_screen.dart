import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../sync_manager.dart';
import '../location_repository.dart';
import '../location_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/route_transition.dart';
import 'member_detail_sheet.dart';
import 'chat_screen.dart';
import 'sos_screen.dart';

class RoomMapScreen extends StatefulWidget {
  final String roomId;
  final String roomName;

  const RoomMapScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  State<RoomMapScreen> createState() => _RoomMapScreenState();
}

class _RoomMapScreenState extends State<RoomMapScreen> {
  final MapController _mapController = MapController();
  bool _isSharing = true;

  Position? _currentPosition;
  StreamSubscription<Position>? _positionStreamSub;
  bool _isLocating = true;
  String _locationError = "";

  String _currentTileUrl = 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';

  @override
  void initState() {
    super.initState();
    _initLiveLocationTracking();
    AuraSyncManager().addListener(_onSyncUpdate);
  }

  void _onSyncUpdate() {
    if (mounted) {
      final String myUid = AuraSyncManager().userProfile?["uid"] ?? 
          FirebaseAuth.instance.currentUser?.uid ?? 
          "";
      final members = AuraSyncManager().getRoomMembers(widget.roomId);
      final me = members.firstWhere((m) => m['uid'] == myUid, orElse: () => {});
      if (me.isNotEmpty) {
        final bool dbSharing = me['status'] == 'sharing';
        if (_isSharing != dbSharing) {
          _isSharing = dbSharing;
        }
      }
      setState(() {});
    }
  }

  @override
  void dispose() {
    AuraSyncManager().removeListener(_onSyncUpdate);
    _positionStreamSub?.cancel();
    super.dispose();
  }

  // Real device GPS live location initialization
  Future<void> _initLiveLocationTracking() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _isLocating = false;
          _locationError = "Location services are disabled on your device.";
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _isLocating = false;
            _locationError = "Location permission was denied.";
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _isLocating = false;
          _locationError = "Location permissions are permanently denied.";
        });
        return;
      }

      // Fetch initial precise device location
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (mounted) {
        setState(() {
          _currentPosition = position;
          _isLocating = false;
        });

        // Center map camera on user's real live coordinates
        _mapController.move(
          LatLng(position.latitude, position.longitude),
          15.0,
        );
      }

      // Start continuous real-time GPS stream
      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5, // Update every 5 meters
      );

      _positionStreamSub = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen((Position position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
          
          if (_isSharing) {
            // Broadcast live coordinates across real-time sync manager
            AuraSyncManager().updateDeviceLocation(widget.roomId, position);
            LocationRepository().uploadPosition(position);

            _mapController.move(
              LatLng(position.latitude, position.longitude),
              _mapController.camera.zoom,
            );
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLocating = false;
          _locationError = "Error obtaining device location: $e";
        });
      }
    }
  }

  List<Marker> get _markers {
    final List<Marker> markersList = [];

    // Add current user's live position if available and sharing is active
    if (_currentPosition != null && _isSharing) {
      markersList.add(
        Marker(
          point: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
          width: 60,
          height: 60,
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {
              _onMemberTapped({
                "uid": "user_me",
                "name": "You (User #1)",
                "lat": _currentPosition!.latitude,
                "lng": _currentPosition!.longitude,
                "battery": 100,
                "charging": false,
                "status": "live",
                "lastSeen": "Updated Live",
                "accuracy": "~${_currentPosition!.accuracy.toStringAsFixed(0)}m"
              });
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                const _PulsingMarkerRing(color: Color(0xFF00F2FE)),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF00F2FE),
                    border: Border.all(color: const Color(0xFF0A0D14), width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00F2FE).withOpacity(0.4),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      "ME",
                      style: TextStyle(
                        color: Color(0xFF0A0D14),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Add other room members' markers
    final members = AuraSyncManager().getRoomMembers(widget.roomId);
    final String myUid = AuraSyncManager().userProfile?["uid"] ?? 
        FirebaseAuth.instance.currentUser?.uid ?? 
        "user_me";

    for (final member in members) {
      final String uid = member["uid"] ?? "";
      if (uid == myUid || uid == FirebaseAuth.instance.currentUser?.uid) continue; // Already added "Me"

      final double? lat = member["lat"];
      final double? lng = member["lng"];
      if (lat == null || lng == null) continue;

      final String name = member["name"] ?? "Member";
      final String initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').join('').toUpperCase();

      markersList.add(
        Marker(
          point: LatLng(lat, lng),
          width: 60,
          height: 60,
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () => _onMemberTapped(member),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const _PulsingMarkerRing(color: Color(0xFF4FACFE)),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF4FACFE),
                    border: Border.all(color: const Color(0xFF0A0D14), width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4FACFE).withOpacity(0.4),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      initials.length > 2 ? initials.substring(0, 2) : initials,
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
          ),
        ),
      );
    }

    return markersList;
  }

  void _onMemberTapped(Map<String, dynamic> member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AuraMemberDetailSheet(
        member: member,
        onBlockSelected: () {
          Navigator.pop(context);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Default fallback coordinates (San Francisco) if GPS is acquiring
    final LatLng initialCamera = _currentPosition != null 
        ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
        : const LatLng(37.7749, -122.4194);

    return Scaffold(
      body: Stack(
        children: [
          // Live OpenStreetMap / CartoDB layer
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: initialCamera,
                initialZoom: 15.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: _currentTileUrl,
                  userAgentPackageName: 'com.aura.app',
                ),
                MarkerLayer(
                  markers: _markers,
                ),
              ],
            ),
          ),

          // Loading / Error HUD Indicator
          if (_isLocating || _locationError.isNotEmpty)
            Positioned(
              top: 110,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF121824).withOpacity(0.9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF1E2638)),
                ),
                child: Row(
                  children: [
                    if (_isLocating) ...[
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00F2FE)),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        "Acquiring real device GPS location...",
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ] else ...[
                      const Icon(Icons.location_off_rounded, color: Color(0xFFFFB300), size: 18),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _locationError,
                          style: const TextStyle(color: Color(0xFFFFB300), fontSize: 12),
                        ),
                      ),
                    ]
                  ],
                ),
              ),
            ),
          
          // Floating App Bar
          Positioned(
            top: 50,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF121824).withOpacity(0.85),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                GestureDetector(
                  onTap: () => _showRoomDetailsSheet(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121824).withOpacity(0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF1E2638)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.roomName,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.info_outline_rounded, color: Color(0xFF00F2FE), size: 14),
                      ],
                    ),
                  ),
                ),
                CircleAvatar(
                  backgroundColor: const Color(0xFF121824).withOpacity(0.85),
                  child: IconButton(
                    icon: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white, size: 20),
                    onPressed: () {
                      Navigator.push(
                        context,
                        AuraPageRoute(
                          page: ChatScreen(
                            roomId: widget.roomId,
                            roomName: widget.roomName,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          
          // Controls (Layers & Recenter)
          Positioned(
            bottom: 120,
            left: 16,
            child: Column(
              children: [
                _buildMapControlIcon(
                  icon: Icons.layers_outlined,
                  onPressed: _cycleMapType,
                ),
                const SizedBox(height: 8),
                _buildMapControlIcon(
                  icon: Icons.my_location_rounded,
                  onPressed: () {
                    if (_currentPosition != null) {
                      _mapController.move(
                        LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                        16.0,
                      );
                    }
                  },
                ),
              ],
            ),
          ),

          // Quick SOS shortcut
          Positioned(
            bottom: 120,
            right: 16,
            child: FloatingActionButton(
              backgroundColor: const Color(0xFFFF3B30),
              foregroundColor: Colors.white,
              onPressed: () {
                Navigator.push(
                  context,
                  AuraPageRoute(page: const SosScreen()),
                );
              },
              child: const Icon(Icons.warning_amber_rounded),
            ),
          ),
          
          // Sharing Toggle Bottom Bar
          Positioned(
            bottom: 32,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF121824).withOpacity(0.9),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF1E2638)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.4),
                    blurRadius: 20,
                  )
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isSharing ? const Color(0xFF00F2FE) : const Color(0xFFFFB300),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isSharing ? "Sharing Live Location" : "Location Sharing Paused",
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          Text(
                            _isSharing 
                                ? (_currentPosition != null 
                                    ? "Lat: ${_currentPosition!.latitude.toStringAsFixed(4)}, Lng: ${_currentPosition!.longitude.toStringAsFixed(4)}"
                                    : "Acquiring GPS...")
                                : "No coordinates sent",
                            style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _isSharing = !_isSharing;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isSharing ? const Color(0xFF1E2638) : const Color(0xFF00F2FE),
                      foregroundColor: _isSharing ? const Color(0xFF00F2FE) : const Color(0xFF0A0D14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: Text(_isSharing ? "PAUSE" : "RESUME"),
                  ),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildMapControlIcon({required IconData icon, required VoidCallback onPressed}) {
    return CircleAvatar(
      backgroundColor: const Color(0xFF121824).withOpacity(0.85),
      radius: 22,
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onPressed,
      ),
    );
  }

  void _cycleMapType() {
    setState(() {
      if (_currentTileUrl.contains('dark_all')) {
        _currentTileUrl = 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';
      } else if (_currentTileUrl.contains('voyager')) {
        _currentTileUrl = 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png';
      } else {
        _currentTileUrl = 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';
      }
    });
  }

  void _showRoomDetailsSheet(BuildContext context) {
    print("========== ROOM DEBUG ==========");
    print("widget.roomId = ${widget.roomId}");

    final manager = AuraSyncManager();

    for (final r in manager.rooms) {
      print("id = ${r["id"]}");
      print("name = ${r["name"]}");
      print("inviteCode = ${r["inviteCode"]}");
    }

    print("================================");

    Map<String, dynamic>? room;

try {
  room = manager.rooms.firstWhere(
    (r) => r["id"] == widget.roomId,
  );
} catch (_) {
  room = null;
}

if (room == null) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text("Room not found. Waiting for synchronization..."),
    ),
  );
  return;
}

    final activeRoom = room;
    final members = AuraSyncManager().getRoomMembers(widget.roomId);
    final inviteLink = "https://invite.aura.app/join/${activeRoom["id"]}?code=${activeRoom["inviteCode"]}";

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final pendingRoomRequests = AuraSyncManager().pendingRequests.where((req) => req["roomId"] == widget.roomId).toList();
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Color(0xFF0A0D14),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                border: Border(
                  top: BorderSide(color: Color(0xFF1E2638), width: 1.5),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2638),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Title Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeRoom["name"] ?? widget.roomName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Created by ${activeRoom["createdBy"]} • ${members.length}/${activeRoom["memberLimit"]} members",
                                  style: const TextStyle(
                                    color: Color(0xFF7E8B9B),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF121824),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF1E2638)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.security, color: Color(0xFF00F2FE), size: 14),
                                SizedBox(width: 6),
                                Text(
                                  "ENCRYPTED",
                                  style: TextStyle(
                                    color: Color(0xFF00F2FE),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Scrollable content
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        children: [
                          // Invite Code & Link Card
                          _buildSectionTitle("INVITE MEMBERS"),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF121824),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF1E2638)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          "Invite Code",
                                          style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          activeRoom["inviteCode"] ?? "------",
                                          style: const TextStyle(
                                            color: Color(0xFF00F2FE),
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 1.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: activeRoom["inviteCode"] ?? ""));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text("Invite code copied!"), duration: Duration(seconds: 1)),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF1E2638),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                      ),
                                      icon: const Icon(Icons.copy, size: 14),
                                      label: const Text("Copy Code", style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                                const Divider(color: Color(0xFF1E2638), height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            "Invite Link",
                                            style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            inviteLink,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: inviteLink));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text("Invite link copied!"), duration: Duration(seconds: 1)),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF1E2638),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                      ),
                                      icon: const Icon(Icons.link, size: 14),
                                      label: const Text("Copy Link", style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Pending Join Requests for this specific room
                          if (pendingRoomRequests.isNotEmpty) ...[
                            _buildSectionTitle("PENDING JOIN REQUESTS (${pendingRoomRequests.length})"),
                            const SizedBox(height: 10),
                            ...pendingRoomRequests.map((req) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF121824),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFFFB300).withOpacity(0.3)),
                                ),
                                child: Row(
                                  children: [
                                    const CircleAvatar(
                                      backgroundColor: Color(0xFF1E2638),
                                      child: Icon(Icons.person, color: Color(0xFF00F2FE)),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            req["userName"] ?? "User",
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            req["userPhone"] ?? "",
                                            style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.close, color: Color(0xFFFF3B30), size: 20),
                                          onPressed: () {
                                            AuraSyncManager().declineJoinRequest(req["id"]);
                                            setSheetState(() {});
                                          },
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF00F2FE), size: 20),
                                          onPressed: () {
                                            AuraSyncManager().approveJoinRequest(req["id"]);
                                            setSheetState(() {});
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text("Approved ${req["userName"]}'s request!")),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 24),
                          ],

                          // Active Members List
                          _buildSectionTitle("MEMBERS (${members.length})"),
                          const SizedBox(height: 10),
                          ...members.map((m) {
                            final bool isOwner = m["uid"] == activeRoom["createdBy"] || m["name"] == activeRoom["createdBy"];
                            final bool isMe = m["uid"] == "user_me" || m["uid"] == AuraSyncManager().userProfile?["uid"];
                            
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF121824),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFF1E2638)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: isMe ? const Color(0xFF00F2FE).withOpacity(0.1) : const Color(0xFF4FACFE).withOpacity(0.1),
                                    foregroundColor: isMe ? const Color(0xFF00F2FE) : const Color(0xFF4FACFE),
                                    child: Text(
                                      (m["name"] as String).split(' ').map((e) => e.isNotEmpty ? e[0] : '').join('').toUpperCase(),
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              m["name"] ?? "User",
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                            ),
                                            const SizedBox(width: 8),
                                            if (isMe)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF00F2FE).withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text("YOU", style: TextStyle(color: Color(0xFF00F2FE), fontSize: 8, fontWeight: FontWeight.bold)),
                                              ),
                                            const SizedBox(width: 4),
                                            if (isOwner)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFFFB300).withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text("OWNER", style: TextStyle(color: Color(0xFFFFB300), fontSize: 8, fontWeight: FontWeight.bold)),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          m["status"] == "sharing" ? "Sharing Location" : "Location sharing paused",
                                          style: TextStyle(
                                            color: m["status"] == "sharing" ? const Color(0xFF00F2FE) : const Color(0xFF7E8B9B),
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Icon(
                                        m["battery"] != null && m["battery"] < 20 ? Icons.battery_alert_rounded : Icons.battery_charging_full_rounded,
                                        color: m["battery"] != null && m["battery"] < 20 ? const Color(0xFFFF3B30) : const Color(0xFF00F2FE),
                                        size: 14,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        "${m["battery"] ?? 100}%",
                                        style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 24),

                          // Group Settings Card
                          _buildSectionTitle("GROUP SETTINGS"),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF121824),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF1E2638)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "Live Location Sharing",
                                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          "Toggle your coordinates in this group",
                                          style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                        ),
                                      ],
                                    ),
                                    Switch(
                                      value: _isSharing,
                                      activeColor: const Color(0xFF00F2FE),
                                      onChanged: (val) {
                                        setSheetState(() {
                                          _isSharing = val;
                                        });
                                        setState(() {
                                          _isSharing = val;
                                        });
                                        AuraLocationService().toggleRoomSharing(widget.roomId, val);
                                      },
                                    ),
                                  ],
                                ),
                                const Divider(color: Color(0xFF1E2638), height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "Member Limit",
                                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          "Maximum members allowed in room",
                                          style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      "${activeRoom["memberLimit"]}",
                                      style: const TextStyle(color: Color(0xFF00F2FE), fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: Color(0xFF7E8B9B),
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _PulsingMarkerRing extends StatefulWidget {
  final Color color;
  const _PulsingMarkerRing({required this.color});

  @override
  State<_PulsingMarkerRing> createState() => _PulsingMarkerRingState();
}

class _PulsingMarkerRingState extends State<_PulsingMarkerRing> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: 24 + (_controller.value * 36),
          height: 24 + (_controller.value * 36),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withOpacity(1.0 - _controller.value),
            border: Border.all(
              color: widget.color.withOpacity(1.0 - _controller.value),
              width: 1.5,
            ),
          ),
        );
      },
    );
  }
}
