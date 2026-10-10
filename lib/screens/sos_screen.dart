import 'dart:async';
import 'package:flutter/material.dart';
import '../sync_manager.dart';
import 'package:flutter/services.dart';
import '../sos_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> with SingleTickerProviderStateMixin {
  bool _firstUseExplained = false;
  bool _isHolding = false;
  double _holdProgress = 0.0;
  Timer? _holdTimer;
  
  bool _sosActive = false;
  final List<String> _acknowledgements = [];
  
  final AuraSosService _sosService = AuraSosService();
  StreamSubscription? _sosSubscription;
  String? _activeSosId;
  String? _activeRoomId;

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _sosSubscription?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _startHolding() {
    if (!_firstUseExplained) {
      _showFirstUseExplanation();
      return;
    }

    setState(() {
      _isHolding = true;
      _holdProgress = 0.0;
    });

    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      setState(() {
        _holdProgress += 0.033; // Approx 1.5 seconds total
        if (_holdProgress >= 1.0) {
          _holdProgress = 1.0;
          _triggerSos();
          _holdTimer?.cancel();
        }
      });
      HapticFeedback.lightImpact(); // Soft micro-haptics during hold
    });
  }

  void _stopHolding() {
    _holdTimer?.cancel();
    if (!_sosActive) {
      setState(() {
        _isHolding = false;
        _holdProgress = 0.0;
      });
    }
  }

  void _triggerSos() async {
    HapticFeedback.heavyImpact(); // Double heavy impact to confirm trigger
    Future.delayed(const Duration(milliseconds: 100), () => HapticFeedback.heavyImpact());

    // Determine the roomId: use the first room if available, otherwise "universal"
    final String roomId = AuraSyncManager().rooms.isNotEmpty
        ? AuraSyncManager().rooms.first["id"] as String
        : "universal";

    final String? sosId = await _sosService.initiateSos(roomId);

    if (sosId != null) {
      setState(() {
        _sosActive = true;
        _isHolding = false;
        _activeSosId = sosId;
        _activeRoomId = roomId;
        _pulseController.repeat(reverse: true);
      });

      // Listen for updates on the actual Firestore document (room or universal)
      final docRef = (roomId == "universal")
          ? FirebaseFirestore.instance.collection('sosEvents').doc(sosId)
          : FirebaseFirestore.instance.collection('rooms').doc(roomId).collection('sosEvents').doc(sosId);

      _sosSubscription = docRef.snapshots().listen((snapshot) async {
        if (!snapshot.exists) return;
        final data = snapshot.data();
        if (data == null) return;

        final bool resolved = data['resolved'] ?? false;
        if (resolved) {
          _resolveSosLocal();
          return;
        }

        final List<dynamic> ackUids = data['acknowledgedBy'] ?? [];
        final List<String> resolvedNames = [];
        for (final dynamic uid in ackUids) {
          if (uid == FirebaseAuth.instance.currentUser?.uid) {
            resolvedNames.add("You");
            continue;
          }
          try {
            final userDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
            final name = userDoc.data()?['name'] ?? "A member";
            resolvedNames.add(name);
          } catch (_) {
            resolvedNames.add("A member");
          }
        }

        if (mounted) {
          setState(() {
            _acknowledgements.clear();
            _acknowledgements.addAll(resolvedNames);
          });
        }
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Failed to trigger SOS alert."))
      );
    }
  }

  void _resolveSos() async {
    final sosId = _activeSosId;
    final roomId = _activeRoomId;
    
    _resolveSosLocal();

    if (sosId != null && roomId != null) {
      try {
        await _sosService.resolveSos(roomId, sosId);
      } catch (e) {
        print("Failed to resolve SOS: $e");
      }
    }
  }

  void _resolveSosLocal() {
    _pulseController.stop();
    _sosSubscription?.cancel();
    setState(() {
      _sosActive = false;
      _activeSosId = null;
      _activeRoomId = null;
      _acknowledgements.clear();
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Emergency SOS state resolved and cancelled."))
      );
    }
  }

  void _showAckSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF00F2FE),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showFirstUseExplanation() {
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
            Icon(Icons.warning_amber_rounded, color: Color(0xFFFF3B30)),
            SizedBox(width: 12),
            Text("Emergency SOS", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          "Triggering SOS immediately notifies all active members in your current rooms. "
          "It forces high-accuracy location tracking and sends push notifications "
          "designed to bypass silent mode and Do Not Disturb settings.\n\n"
          "Only use this feature for real emergencies.",
          style: TextStyle(color: Color(0xFF7E8B9B), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CANCEL", style: TextStyle(color: Color(0xFF7E8B9B))),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _firstUseExplained = true;
              });
              Navigator.pop(context);
              _startHolding();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF3B30),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("I UNDERSTAND"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Safety Operations", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            if (!_sosActive) ...[
              // Setup Instruction Info Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFF3B30).withOpacity(0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.gpp_maybe_rounded, color: Color(0xFFFF3B30), size: 24),
                    SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        "Press and hold the button for 1.5 seconds to broadcast an emergency distress signal.",
                        style: TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              
              // Interactive Hold-to-send circle button
              Center(
                child: GestureDetector(
                  onTapDown: (_) => _startHolding(),
                  onTapUp: (_) => _stopHolding(),
                  onTapCancel: () => _stopHolding(),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Hold progress indicator
                      SizedBox(
                        width: 200,
                        height: 200,
                        child: CircularProgressIndicator(
                          value: _holdProgress,
                          strokeWidth: 8,
                          backgroundColor: const Color(0xFF1E2638),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF3B30)),
                        ),
                      ),
                      // Core button
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        width: _isHolding ? 170 : 180,
                        height: _isHolding ? 170 : 180,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFFF3B30),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFF3B30).withOpacity(0.3),
                              blurRadius: _isHolding ? 10 : 20,
                              spreadRadius: _isHolding ? 1 : 5,
                            )
                          ],
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.warning_rounded, color: Colors.white, size: 48),
                            SizedBox(height: 8),
                            Text(
                              "HOLD TO SOS",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1),
                            )
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
            ] else ...[
              // Active SOS Panel
              ScaleTransition(
                scale: Tween<double>(begin: 0.98, end: 1.02).animate(_pulseController),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B30).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFFF3B30)),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.notifications_active_rounded, color: Color(0xFFFF3B30), size: 56),
                      SizedBox(height: 16),
                      Text(
                        "SOS BROADCAST ACTIVE",
                        style: TextStyle(color: Color(0xFFFF3B30), fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(
                        "Broadcasting your high-accuracy GPS coordinates in real-time.",
                        style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              
              // Acknowledgements Board
              Text(
                "Acknowledge Status",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121824),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF1E2638)),
                  ),
                  child: _acknowledgements.isEmpty
                      ? const Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFFF3B30)),
                              ),
                              SizedBox(width: 12),
                              Text(
                                "Waiting for recipients...",
                                style: TextStyle(color: Color(0xFF7E8B9B)),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _acknowledgements.length,
                          separatorBuilder: (context, index) => const Divider(color: Color(0xFF1E2638)),
                          itemBuilder: (context, index) {
                            return ListTile(
                              leading: const Icon(Icons.check_circle, color: Color(0xFF00F2FE)),
                              title: Text(
                                _acknowledgements[index],
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: const Text("Received Coordinates", style: TextStyle(fontSize: 12)),
                            );
                          },
                        ),
                ),
              ),
              const SizedBox(height: 24),
              
              ElevatedButton(
                onPressed: _resolveSos,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0A0D14),
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text("RESOLVE & CANCEL SOS", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
