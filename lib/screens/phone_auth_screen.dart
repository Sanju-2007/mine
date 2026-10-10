import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../widgets/route_transition.dart';
import 'create_profile_screen.dart'; // Import CreateProfileScreen

class PhoneAuthScreen extends StatefulWidget {
  const PhoneAuthScreen({super.key});

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  
  String? _verificationId;
  ConfirmationResult? _confirmationResult;
  bool _codeSent = false;
  bool _isLoading = false;

  // Check if we are running in the development sandbox (with dummy config keys)
  bool get _isSandbox => false;

  void _sendOtp() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || !phone.startsWith('+')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid phone number in E.164 format (e.g., +15550199)"))
      );
      return;
    }
    
    setState(() {
      _isLoading = true;
    });

    if (kIsWeb) {
      try {
        final confirmationResult = await _auth.signInWithPhoneNumber(phone);
        setState(() {
          _isLoading = false;
          _codeSent = true;
          _confirmationResult = confirmationResult;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("OTP verification code sent!"))
        );
        _fetchEmulatorOtp(phone);
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Verification Failed: $e"))
        );
      }
      return;
    }

    // 1. Sandbox Mode Bypass (Allows testing dashboard flows immediately)
    if (_isSandbox) {
      await Future.delayed(const Duration(milliseconds: 900));
      setState(() {
        _isLoading = false;
        _codeSent = true;
        _verificationId = "sandbox_verification_token";
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("⚙️ Sandbox Mode: Use code '123456' to proceed."),
          backgroundColor: Color(0xFF00F2FE),
          duration: Duration(seconds: 5),
        ),
      );
      return;
    }

    // 2. Real Production Firebase Auth Flow
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Automatic SMS resolution (primarily Android)
          await _auth.signInWithCredential(credential);
          setState(() {
            _isLoading = false;
          });
          if (mounted) {
            Navigator.pushReplacement(
              context,
              AuraPageRoute(
                page: CreateProfileScreen(phoneNumber: phone),
              ),
            );
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          setState(() {
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Verification Failed: ${e.message}"))
          );
        },
        codeSent: (String verificationId, int? resendToken) {
          setState(() {
            _isLoading = false;
            _codeSent = true;
            _verificationId = verificationId;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("OTP verification code sent!"))
          );
          _fetchEmulatorOtp(phone);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: $e"))
      );
    }
  }

  void _verifyOtp() async {
    final code = _otpController.text.trim();
    if (code.length < 6 || (_verificationId == null && _confirmationResult == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid 6-digit OTP code"))
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    if (kIsWeb) {
      try {
        final userCredential = await _confirmationResult!.confirm(code);
        final User? user = userCredential.user;
        setState(() {
          _isLoading = false;
        });
        if (user != null && mounted) {
          Navigator.pushReplacement(
            context,
            AuraPageRoute(
              page: CreateProfileScreen(
                phoneNumber: user.phoneNumber ?? _phoneController.text.trim(),
              ),
            ),
          );
        }
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Invalid verification code: $e"))
        );
      }
      return;
    }

    // 1. Sandbox Verification verification code checking
    if (_isSandbox) {
      await Future.delayed(const Duration(milliseconds: 800));
      setState(() {
        _isLoading = false;
      });
      
      if (code == "123456") {
        if (mounted) {
          Navigator.pushReplacement(
            context,
            AuraPageRoute(
              page: CreateProfileScreen(phoneNumber: _phoneController.text.trim()),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ Invalid sandbox code. Please enter '123456'."),
            backgroundColor: Color(0xFFFF3B30),
          ),
        );
      }
      return;
    }

    // 2. Real Production Code Verification
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      );

      final UserCredential userCredential = await _auth.signInWithCredential(credential);
      final User? user = userCredential.user;

      setState(() {
        _isLoading = false;
      });

      if (user != null && mounted) {
        Navigator.pushReplacement(
          context,
          AuraPageRoute(
            page: CreateProfileScreen(
              phoneNumber: user.phoneNumber ?? _phoneController.text.trim(),
            ),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Invalid verification code: ${e.message}"))
      );
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Authentication error: $e"))
      );
    }
  }

  void _fetchEmulatorOtp(String phone) async {
    const bool useEmulators = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
    if (!useEmulators) return;

    // Wait a brief moment for the emulator to generate and store the code
    await Future.delayed(const Duration(seconds: 1));

    try {
      final projectId = _auth.app.options.projectId;
      final host = (defaultTargetPlatform == TargetPlatform.android) ? "10.0.2.2" : "localhost";
      final url = Uri.parse("http://$host:9099/emulator/v1/projects/$projectId/verificationCodes");
      
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final codes = data['verificationCodes'] as List?;
        if (codes != null && codes.isNotEmpty) {
          final match = codes.lastWhere(
            (item) => item['phoneNumber'] == phone,
            orElse: () => null,
          );
          if (match != null) {
            final code = match['code'] as String;
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("🔥 Emulator OTP Code: $code"),
                  backgroundColor: const Color(0xFF00F2FE),
                  duration: const Duration(seconds: 10),
                  action: SnackBarAction(
                    label: "AUTOFILL",
                    textColor: const Color(0xFF0A0D14),
                    onPressed: () {
                      _otpController.text = code;
                    },
                  ),
                ),
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint("Failed to fetch emulator OTP code: $e");
    }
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
              IconButton(
                alignment: Alignment.centerLeft,
                icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
                onPressed: () {
                  if (_codeSent) {
                    setState(() {
                      _codeSent = false;
                      _otpController.clear();
                    });
                  } else {
                    Navigator.pop(context);
                  }
                },
              ),
              const SizedBox(height: 24),
              Text(
                _codeSent ? "Enter Code" : "Sign In",
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _codeSent
                    ? "Enter the 6-digit code sent to ${_phoneController.text}"
                    : "Enter your mobile number to sign in or register instantly.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF7E8B9B),
                ),
              ),
              const SizedBox(height: 32),
              
              if (!_codeSent) ...[
                // Phone number input
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "e.g., +15550199",
                    hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
                    prefixIcon: const Icon(Icons.phone, color: Color(0xFF00F2FE)),
                    filled: true,
                    fillColor: const Color(0xFF121824),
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
                  onPressed: _isLoading ? null : _sendOtp,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F2FE),
                    foregroundColor: const Color(0xFF0A0D14),
                    minimumSize: const Size(double.infinity, 56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Color(0xFF0A0D14))
                      : const Text("SEND OTP CODE", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ] else ...[
                // OTP code input
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(color: Colors.white, letterSpacing: 8, fontSize: 18),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    counterText: "",
                    hintText: "******",
                    hintStyle: const TextStyle(color: Color(0xFF7E8B9B), letterSpacing: 8),
                    prefixIcon: const Icon(Icons.lock, color: Color(0xFF00F2FE)),
                    filled: true,
                    fillColor: const Color(0xFF121824),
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
                  onPressed: _isLoading ? null : _verifyOtp,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F2FE),
                    foregroundColor: const Color(0xFF0A0D14),
                    minimumSize: const Size(double.infinity, 56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Color(0xFF0A0D14))
                      : const Text("VERIFY CODE", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
