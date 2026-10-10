import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'native_channel.dart';
import 'widgets/mesh_background.dart';
import 'screens/onboarding_screen.dart';
import 'logger.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase with auto-detected configuration or mock fallback to prevent [core/no-app] crashes
  try {
    await Firebase.initializeApp();
  } catch (e) {
    logSafe("Native Firebase configuration not found. Bootstrapping with sandbox credentials.");
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: "AIzaSyDummyKeyForDevelopmentDemoOnly",
          appId: "1:000000000000:web:0000000000000000000000",
          messagingSenderId: "000000000000",
          projectId: "aura-sync-59c3f",
        ),
      );
    } catch (innerError) {
      logSafe("Sandbox Firebase bootstrap failed: $innerError");
    }
  }

  const bool useEmulators = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
  if (kDebugMode && useEmulators) {
    try {
      final host = (defaultTargetPlatform == TargetPlatform.android) ? "10.0.2.2" : "localhost";
      await FirebaseAuth.instance.useAuthEmulator(
        host,
        9099,
      );

      FirebaseFirestore.instance.useFirestoreEmulator(
        host,
        8080,
      );

      logSafe("🔥 Connected to Firebase Auth + Firestore emulators ($host)");
    } catch (e) {
      logSafe("Failed to connect to Firebase emulators: $e");
    }
  }
  
  runApp(const AuraApp());
}

class AuraApp extends StatelessWidget {
  const AuraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aura',
      debugShowCheckedModeBanner: false,
      
      // Premium Dark-First Theme System
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: const Color(0xFF4FACFE),
        scaffoldBackgroundColor: const Color(0xFFF6F8FC),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF4FACFE),
          secondary: Color(0xFF00F2FE),
          background: Color(0xFFF6F8FC),
          surface: Colors.white,
          error: Color(0xFFFF3B30),
        ),
        fontFamily: 'Inter',
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF00F2FE),
        scaffoldBackgroundColor: Colors.transparent, // Enable transparent scaffolds for 3D mesh background
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00F2FE),
          secondary: Color(0xFF4FACFE),
          background: Color(0xFF0A0D14),
          surface: Color(0xFF121824),
          error: Color(0xFFFF3B30),
        ),
        fontFamily: 'Inter',
        useMaterial3: true,
      ),
      themeMode: ThemeMode.dark, // Enforce premium Dark mode as default
      builder: (context, child) {
        return AuraMeshBackground(child: child!);
      },
      home: const OnboardingScreen(),
    );
  }
}

class AuraHomePage extends StatefulWidget {
  const AuraHomePage({super.key});

  @override
  State<AuraHomePage> createState() => _AuraHomePageState();
}

class _AuraHomePageState extends State<AuraHomePage> {
  final AuraLocationChannel _locationChannel = AuraLocationChannel();
  bool _isSharing = false;
  Map<String, dynamic>? _lastLocation;

  @override
  void initState() {
    super.initState();
    // Listen to location events streaming from native OS frameworks
    _locationChannel.onLocationUpdate.listen((event) {
      setState(() {
        _lastLocation = event;
      });
    });
  }

  void _toggleSharing() async {
    if (_isSharing) {
      await _locationChannel.stopTracking();
      setState(() {
        _isSharing = false;
        _lastLocation = null;
      });
    } else {
      bool success = await _locationChannel.startTracking(background: true);
      if (success) {
        setState(() {
          _isSharing = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "AURA",
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header message
            Text(
              "Privacy-first Live Location Sharing",
              style: theme.textTheme.titleMedium?.copyWith(
                color: const Color(0xFF7E8B9B),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            
            // Visual simulated Rive hero frame
            Container(
              height: 240,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  )
                ]
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Grid background lines
                    Positioned.fill(
                      child: GridPaper(
                        color: theme.colorScheme.primary.withOpacity(0.04),
                        divisions: 2,
                        subdivisions: 1,
                      ),
                    ),
                    // Core glow
                    AnimatedContainer(
                      duration: const Duration(seconds: 1),
                      width: _isSharing ? 180 : 100,
                      height: _isSharing ? 180 : 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isSharing 
                          ? const Color(0xFF00F2FE).withOpacity(0.1) 
                          : const Color(0xFF4FACFE).withOpacity(0.03),
                        boxShadow: [
                          BoxShadow(
                            color: _isSharing 
                              ? const Color(0xFF00F2FE).withOpacity(0.3) 
                              : const Color(0xFF4FACFE).withOpacity(0.05),
                            blurRadius: 32,
                            spreadRadius: 4,
                          )
                        ]
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isSharing ? Icons.share_location_rounded : Icons.location_off_rounded,
                          size: 64,
                          color: _isSharing ? const Color(0xFF00F2FE) : const Color(0xFF7E8B9B),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _isSharing ? "Sharing Active" : "Location Paused",
                          style: TextStyle(
                            color: _isSharing ? const Color(0xFF00F2FE) : const Color(0xFF7E8B9B),
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        )
                      ],
                    )
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
            
            // Current coordinates block
            if (_lastLocation != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2638).withOpacity(0.4),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF1E2638)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Latitude / Longitude", style: TextStyle(color: Color(0xFF7E8B9B))),
                        Text(
                          "${_lastLocation!['latitude'].toStringAsFixed(5)}, ${_lastLocation!['longitude'].toStringAsFixed(5)}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFF1E2638), height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Horizontal Accuracy", style: TextStyle(color: Color(0xFF7E8B9B))),
                        Text(
                          "~${_lastLocation!['accuracy'].toStringAsFixed(1)} m",
                          style: const TextStyle(color: Color(0xFF00F2FE), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFF1E2638), height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Battery Level", style: TextStyle(color: Color(0xFF7E8B9B))),
                        Text(
                          "${_lastLocation!['batteryPercentage']}% (${_lastLocation!['isCharging'] ? 'Charging' : 'Discharging'})",
                          style: const TextStyle(color: Color(0xFFFFB300)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            
            const Spacer(),
            
            // Large visual action control toggle
            ElevatedButton(
              onPressed: _toggleSharing,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isSharing ? const Color(0xFFFF3B30) : const Color(0xFF00F2FE),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 4,
              ),
              child: Text(
                _isSharing ? "PAUSE SHARING" : "START SHARING NOW",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
