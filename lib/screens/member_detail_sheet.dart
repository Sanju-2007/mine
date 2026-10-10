import 'dart:math';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/floating_earth_hand_widget.dart';

class AuraMemberDetailSheet extends StatefulWidget {
  final Map<String, dynamic> member;
  final VoidCallback onBlockSelected;

  const AuraMemberDetailSheet({
    super.key,
    required this.member,
    required this.onBlockSelected,
  });

  @override
  State<AuraMemberDetailSheet> createState() => _AuraMemberDetailSheetState();
}

class _AuraMemberDetailSheetState extends State<AuraMemberDetailSheet> {
  String _selectedTravelMode = "Driving";
  bool _calculatingRoute = false;
  Map<String, dynamic>? _routeDetails;

  void _calculateMockRoute(String mode) async {
    setState(() {
      _calculatingRoute = true;
      _selectedTravelMode = mode;
    });

    // Simulate Google Routes API request delay
    await Future.delayed(const Duration(milliseconds: 800));

    if (!mounted) return;

    setState(() {
      _calculatingRoute = false;
      _routeDetails = {
        "eta": mode == "Driving" ? "6 mins" : mode == "Walking" ? "22 mins" : "14 mins",
        "distance": "1.8 km",
        "attribution": "Google Maps Routes Service",
      };
    });
  }

  @override
  void initState() {
    super.initState();
    _calculateMockRoute("Driving");
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;

    final bool hasLocation = member['lat'] != null && member['lng'] != null;
    Color statusColor = const Color(0xFF00F2FE); // Cyan / Teal
    String statusLabel = "LIVE • GPS ACTIVE";

    if (!hasLocation) {
      statusColor = const Color(0xFF64748B); // Grey
      statusLabel = "OFFLINE • NO GPS";
    } else if (member['status'] == 'stale') {
      statusColor = const Color(0xFFFFB300); // Amber
      statusLabel = "STALE • RECONNECTING";
    } else if (member['status'] == 'sos') {
      statusColor = const Color(0xFFFF3B30); // Red
      statusLabel = "SOS ALERT ACTIVE";
    }

    final double lat = hasLocation ? (member['lat'] as num).toDouble() : 37.7749;
    final double lng = hasLocation ? (member['lng'] as num).toDouble() : -122.4194;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0D121D),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: const Color(0xFF1E2638), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.6),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A364F),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ==========================================
              // USER DETAILS HERO: RIGHT HAND & FLOATING EARTH
              // ==========================================
              Stack(
                children: [
                  FloatingEarthHandWidget(
                    height: 230,
                    statusText: statusLabel,
                    glowColor: statusColor,
                    onTap: () {
                      // Tap to trigger route recalculation refresh
                      _calculateMockRoute(_selectedTravelMode);
                    },
                  ),
                  
                  // Floating badge prompt overlay
                  Positioned(
                    bottom: 12,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0D14).withOpacity(0.75),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: statusColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.touch_app_rounded, color: statusColor, size: 12),
                          const SizedBox(width: 6),
                          Text(
                            "Swipe Earth to rotate",
                            style: TextStyle(
                              color: statusColor.withOpacity(0.9),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ==========================================
              // MEMBER PROFILE INFO ROW
              // ==========================================
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF141C2B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF1E2B42)),
                ),
                child: Row(
                  children: [
                    // Avatar Badge with Glowing Aura Ring
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: statusColor, width: 2.2),
                        boxShadow: [
                          BoxShadow(
                            color: statusColor.withOpacity(0.35),
                            blurRadius: 12,
                            spreadRadius: 1,
                          )
                        ],
                      ),
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: const Color(0xFF1E283A),
                        child: Text(
                          member['name'].toString().substring(0, min(2, member['name'].toString().length)).toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Name & Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member['name'],
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              fontSize: 19,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                member['lastSeen'],
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text("•", style: TextStyle(color: Color(0xFF64748B))),
                              const SizedBox(width: 8),
                              Text(
                                "Acc: ${member['accuracy']}",
                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Battery Telemetry
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            member['charging'] == true
                                ? Icons.battery_charging_full_rounded
                                : Icons.battery_std_rounded,
                            color: (member['battery'] is int && (member['battery'] as int) < 20)
                                ? const Color(0xFFFF3B30)
                                : const Color(0xFF00F2FE),
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "${member['battery']}%",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ==========================================
              // LIVE COORDINATES TELEMETRY CARD
              // ==========================================
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, color: Color(0xFF00F2FE), size: 18),
                        const SizedBox(width: 8),
                        Text(
                          hasLocation
                              ? "GPS: ${lat.toStringAsFixed(4)}°, ${lng.toStringAsFixed(4)}°"
                              : "GPS: Location Unavailable",
                          style: const TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00F2FE).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        "ENCRYPTED",
                        style: TextStyle(
                          color: Color(0xFF00F2FE),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ==========================================
              // TRANSPORT MODE SELECTION
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildTransportButton("Driving", Icons.directions_car_rounded),
                  _buildTransportButton("Walking", Icons.directions_walk_rounded),
                  _buildTransportButton("Cycling", Icons.directions_bike_rounded),
                ],
              ),
              const SizedBox(height: 16),

              // ==========================================
              // ROUTE CALCULATED FEEDBACK BOX
              // ==========================================
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0D14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF1E2638)),
                ),
                child: _calculatingRoute
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 10.0),
                          child: CircularProgressIndicator(color: Color(0xFF00F2FE)),
                        ),
                      )
                    : _routeDetails != null
                        ? Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        "ESTIMATED DURATION",
                                        style: TextStyle(
                                          color: Color(0xFF64748B),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _routeDetails!["eta"],
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text(
                                        "TOTAL DISTANCE",
                                        style: TextStyle(
                                          color: Color(0xFF64748B),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _routeDetails!["distance"],
                                        style: const TextStyle(
                                          color: Color(0xFF00F2FE),
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const Divider(color: Color(0xFF1E2638), height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    "Powered by ${_routeDetails!["attribution"]}",
                                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                                  ),
                                  if (member['status'] == 'stale')
                                    const Row(
                                      children: [
                                        Icon(Icons.warning_amber_rounded, color: Color(0xFFFFB300), size: 14),
                                        SizedBox(width: 4),
                                        Text(
                                          "Stale Location",
                                          style: TextStyle(color: Color(0xFFFFB300), fontSize: 10),
                                        ),
                                      ],
                                    ),
                                ],
                              )
                            ],
                          )
                        : const SizedBox(),
              ),

              const SizedBox(height: 24),

              // ==========================================
              // ACTION BUTTONS: ROUTE & BLOCK
              // ==========================================
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (!hasLocation) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Cannot navigate: User location is not available."),
                              backgroundColor: Colors.redAccent,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          return;
                        }

                        final String travelMode = _selectedTravelMode.toLowerCase();
                        final String urlString = "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=$travelMode";
                        final Uri url = Uri.parse(urlString);

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text("Launching navigation route to ${member['name']}..."),
                            backgroundColor: const Color(0xFF00F2FE),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );

                        try {
                          if (await canLaunchUrl(url)) {
                            await launchUrl(url, mode: LaunchMode.externalApplication);
                          } else {
                            throw "Could not launch $urlString";
                          }
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text("Error launching maps: $e"),
                              backgroundColor: Colors.redAccent,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.navigation_rounded, size: 20),
                      label: const Text(
                        "START NAVIGATION",
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00F2FE),
                        foregroundColor: const Color(0xFF0A0D14),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        elevation: 8,
                        shadowColor: const Color(0xFF00F2FE).withOpacity(0.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: widget.onBlockSelected,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E2638),
                      foregroundColor: const Color(0xFFFF3B30),
                      padding: const EdgeInsets.all(18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: Color(0xFFFF3B30), width: 1.2),
                      ),
                    ),
                    child: const Icon(Icons.block_flipped),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTransportButton(String mode, IconData icon) {
    final isSelected = _selectedTravelMode == mode;
    return GestureDetector(
      onTap: () => _calculateMockRoute(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF00F2FE).withOpacity(0.14) : const Color(0xFF141C2B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? const Color(0xFF00F2FE) : const Color(0xFF1E2B42),
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00F2FE).withOpacity(0.25),
                    blurRadius: 8,
                  )
                ]
              : [],
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? const Color(0xFF00F2FE) : const Color(0xFF64748B),
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              mode,
              style: TextStyle(
                color: isSelected ? const Color(0xFF00F2FE) : const Color(0xFF94A3B8),
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
