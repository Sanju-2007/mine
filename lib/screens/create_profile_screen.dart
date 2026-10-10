import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../widgets/route_transition.dart';
import '../widgets/floating_earth_hand_widget.dart';
import '../sync_manager.dart';
import 'permissions_screen.dart';

class CreateProfileScreen extends StatefulWidget {
  final String phoneNumber;

  const CreateProfileScreen({
    super.key,
    required this.phoneNumber,
  });

  @override
  State<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends State<CreateProfileScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  
  late AnimationController _animationController;
  int _selectedAvatarIndex = 0;
  bool _isLoading = false;

  List<Map<String, dynamic>> _emergencyContacts = [];
  FirebaseAuth? _tempAuth;
  FirebaseApp? _tempApp;

  final List<Color> _avatarPresets = [
    const Color(0xFF00F2FE),
    const Color(0xFF7B2CBF),
    const Color(0xFFFFB300),
    const Color(0xFFFF3B30),
    const Color(0xFF4FACFE),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    // Pre-populate if profile already exists in sync manager
    final profile = AuraSyncManager().userProfile;
    if (profile != null) {
      _nameController.text = profile["name"] ?? "";
      _emailController.text = profile["email"] ?? "";
      
      final List<dynamic>? contactsRaw = profile["emergencyContacts"];
      if (contactsRaw != null) {
        _emergencyContacts = contactsRaw.map((c) => Map<String, dynamic>.from(c)).toList();
      } else if (profile["emergencyPhone"] != null && profile["emergencyPhone"].toString().isNotEmpty) {
        _emergencyContacts = [
          {
            "name": profile["emergencyName"] ?? "Emergency Contact",
            "phone": profile["emergencyPhone"] ?? "",
            "verified": profile["emergencyVerified"] ?? false,
          }
        ];
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    if (_tempApp != null) {
      _tempApp!.delete().catchError((e) => debugPrint("Failed to delete temp app: $e"));
    }
    super.dispose();
  }

  void _saveProfile() async {
    if (_formKey.currentState!.validate()) {
      if (_emergencyContacts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("At least one emergency contact is required."),
            backgroundColor: Color(0xFFFF3B30),
          )
        );
        return;
      }

      final unverified = _emergencyContacts.any((c) => c["verified"] != true);
      if (unverified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("All emergency contacts must be verified with OTP."),
            backgroundColor: Color(0xFFFF3B30),
          )
        );
        return;
      }

      setState(() {
        _isLoading = true;
      });
      
      // Save profile identity to AuraSyncManager
      AuraSyncManager().saveProfile(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: widget.phoneNumber,
        emergencyContacts: _emergencyContacts,
      );

      await Future.delayed(const Duration(milliseconds: 600));
      
      setState(() {
        _isLoading = false;
      });
      
      if (mounted) {
        Navigator.pushReplacement(
          context,
          AuraPageRoute(page: const PermissionsScreen()),
        );
      }
    }
  }

  Future<void> _initTempAuth() async {
    if (_tempAuth != null) return;
    try {
      FirebaseApp app;
      try {
        app = Firebase.app('TempVerificationApp');
      } catch (_) {
        app = await Firebase.initializeApp(
          name: 'TempVerificationApp',
          options: Firebase.app().options,
        );
      }
      _tempApp = app;
      _tempAuth = FirebaseAuth.instanceFor(app: app);
      
      const bool useEmulators = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
      if (kDebugMode && useEmulators) {
        final host = (defaultTargetPlatform == TargetPlatform.android) ? "10.0.2.2" : "localhost";
        await _tempAuth!.useAuthEmulator(host, 9099);
      }
    } catch (e) {
      debugPrint("Error initializing temp auth: $e");
    }
  }

  void _showAddContactDialog({int? editIndex}) {
    final bool isEditing = editIndex != null;
    final String initialName = isEditing ? _emergencyContacts[editIndex]["name"] : "";
    final String initialPhone = isEditing ? _emergencyContacts[editIndex]["phone"] : "";

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final TextEditingController dialogNameController = TextEditingController(text: initialName);
        final TextEditingController dialogPhoneController = TextEditingController(text: initialPhone);
        final TextEditingController dialogOtpController = TextEditingController();
        final GlobalKey<FormState> dialogFormKey = GlobalKey<FormState>();

        bool isSending = false;
        bool isOtpSent = false;
        String? verificationId;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            
            // Send OTP inside Dialog
            void sendOtp() async {
              final phone = dialogPhoneController.text.trim();
              if (phone.isEmpty || !phone.startsWith('+')) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Please enter a valid phone number in E.164 format (e.g., +15550199)"))
                );
                return;
              }

              setDialogState(() {
                isSending = true;
              });

              try {
                await _initTempAuth();
                if (_tempAuth == null) {
                  throw Exception("Failed to initialize temp authentication");
                }

                await _tempAuth!.verifyPhoneNumber(
                  phoneNumber: phone,
                  verificationCompleted: (PhoneAuthCredential credential) async {
                    await _tempAuth!.signInWithCredential(credential);
                    if (!mounted) return;
                    
                    final newContact = {
                      "name": dialogNameController.text.trim(),
                      "phone": phone,
                      "verified": true,
                    };
                    setState(() {
                      if (isEditing) {
                        _emergencyContacts[editIndex] = newContact;
                      } else {
                        _emergencyContacts.add(newContact);
                      }
                    });

                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Emergency contact phone number verified and saved!"))
                    );
                  },
                  verificationFailed: (FirebaseAuthException e) {
                    setDialogState(() {
                      isSending = false;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Verification Failed: ${e.message}"))
                    );
                  },
                  codeSent: (String verId, int? resendToken) {
                    setDialogState(() {
                      isSending = false;
                      isOtpSent = true;
                      verificationId = verId;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("OTP sent to emergency contact!"))
                    );
                    
                    const bool useEmulators = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
                    if (useEmulators) {
                      Future.delayed(const Duration(seconds: 1), () async {
                        try {
                          final projectId = FirebaseAuth.instance.app.options.projectId;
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
                                setDialogState(() {
                                  dialogOtpController.text = code;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text("🔥 Emulator OTP Code: $code"),
                                    backgroundColor: const Color(0xFF00F2FE),
                                    action: SnackBarAction(
                                      label: "AUTOFILL",
                                      textColor: const Color(0xFF0A0D14),
                                      onPressed: () {
                                        dialogOtpController.text = code;
                                      },
                                    ),
                                  )
                                );
                              }
                            }
                          }
                        } catch (e) {
                          debugPrint("Failed to fetch emulator OTP code: $e");
                        }
                      });
                    }
                  },
                  codeAutoRetrievalTimeout: (String verId) {
                    verificationId = verId;
                  },
                );
              } catch (e) {
                setDialogState(() {
                  isSending = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("Error: $e"))
                );
              }
            }

            // Verify OTP inside Dialog
            void verifyOtp() async {
              final code = dialogOtpController.text.trim();
              if (code.length < 6 || verificationId == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Please enter a valid 6-digit OTP code"))
                );
                return;
              }

              setDialogState(() {
                isSending = true;
              });

              try {
                final credential = PhoneAuthProvider.credential(
                  verificationId: verificationId!,
                  smsCode: code,
                );

                await _tempAuth!.signInWithCredential(credential);

                final newContact = {
                  "name": dialogNameController.text.trim(),
                  "phone": dialogPhoneController.text.trim(),
                  "verified": true,
                };

                setState(() {
                  if (isEditing) {
                    _emergencyContacts[editIndex] = newContact;
                  } else {
                    _emergencyContacts.add(newContact);
                  }
                });

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Emergency contact phone number verified and saved!"))
                );
              } on FirebaseAuthException catch (e) {
                setDialogState(() {
                  isSending = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("Invalid verification code: ${e.message}"))
                );
              } catch (e) {
                setDialogState(() {
                  isSending = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("Error: $e"))
                );
              }
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF121824),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Color(0xFF1E2638), width: 1.5),
              ),
              title: Text(
                isEditing ? "Edit Emergency Contact" : "Add Emergency Contact",
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: dialogFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text("Contact Name *", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: dialogNameController,
                        enabled: !isOtpSent,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: "Enter contact's name",
                          hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
                          filled: true,
                          fillColor: const Color(0xFF0A0D14),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E2638))),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF00F2FE))),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty) ? "Name is required" : null,
                      ),
                      const SizedBox(height: 16),
                      const Text("Phone Number *", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: dialogPhoneController,
                        enabled: !isOtpSent,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: "e.g., +15550199",
                          hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
                          filled: true,
                          fillColor: const Color(0xFF0A0D14),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E2638))),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF00F2FE))),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return "Phone number is required";
                          if (!v.trim().startsWith('+')) return "Phone number must start with +";
                          return null;
                        },
                      ),
                      if (isOtpSent) ...[
                        const SizedBox(height: 16),
                        const Text("Verification OTP Code *", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: dialogOtpController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, letterSpacing: 4),
                          decoration: InputDecoration(
                            hintText: "******",
                            hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
                            filled: true,
                            fillColor: const Color(0xFF0A0D14),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E2638))),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF00F2FE))),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSending ? null : () => Navigator.pop(context),
                  child: const Text("CANCEL", style: TextStyle(color: Color(0xFF7E8B9B))),
                ),
                ElevatedButton(
                  onPressed: isSending
                      ? null
                      : () {
                          if (dialogFormKey.currentState!.validate()) {
                            if (isOtpSent) {
                              verifyOtp();
                            } else {
                              sendOtp();
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F2FE),
                    foregroundColor: const Color(0xFF0A0D14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isSending
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0A0D14)),
                        )
                      : Text(isOtpSent ? "VERIFY & SAVE" : "SEND OTP"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 800;
            
            // Left Side: Right Hand holding Floating 3D Holographic Earth
            final globeWidget = AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Container(
                  width: double.infinity,
                  height: double.infinity,
                  color: Colors.transparent,
                  child: CustomPaint(
                    painter: RightHandFloatingEarthPainter(
                      progress: _animationController.value,
                      glowColor: const Color(0xFF00F2FE),
                    ),
                  ),
                );
              },
            );

            // Right Side: Setup Profile Card
            final formWidget = Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 460),
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: const Color(0xFF121824).withOpacity(0.75),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFF1E2638), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    )
                  ],
                ),
                child: SingleChildScrollView(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          "Setup Profile",
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Create your profile to connect with trusted rooms.",
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF7E8B9B),
                          ),
                        ),
                        const SizedBox(height: 28),
                        
                        // Profile Avatar Picker
                        Center(
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _avatarPresets[_selectedAvatarIndex].withOpacity(0.8),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _avatarPresets[_selectedAvatarIndex].withOpacity(0.35),
                                      blurRadius: 20,
                                      spreadRadius: 2,
                                    )
                                  ],
                                ),
                                child: CircleAvatar(
                                  radius: 46,
                                  backgroundColor: const Color(0xFF0A0D14),
                                  child: CircleAvatar(
                                    radius: 42,
                                    backgroundColor: _avatarPresets[_selectedAvatarIndex].withOpacity(0.2),
                                    child: Icon(
                                      Icons.person_rounded, 
                                      size: 48, 
                                      color: _avatarPresets[_selectedAvatarIndex]
                                    ),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedAvatarIndex = (_selectedAvatarIndex + 1) % _avatarPresets.length;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00F2FE),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF00F2FE).withOpacity(0.5),
                                        blurRadius: 10,
                                      )
                                    ],
                                  ),
                                  child: const Icon(Icons.palette_rounded, color: Color(0xFF0A0D14), size: 16),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        
                        // Full Name (Mandatory)
                        const Text("Full Name *", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _buildInputDecoration(
                            hintText: "Enter your name",
                            icon: Icons.person_outline_rounded,
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return "Name is required";
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),
                        
                        // Email ID (Optional)
                        const Text("Email ID (Optional)", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _emailController,
                          style: const TextStyle(color: Colors.white),
                          keyboardType: TextInputType.emailAddress,
                          decoration: _buildInputDecoration(
                            hintText: "Enter your email (optional)",
                            icon: Icons.email_outlined,
                          ),
                          validator: (value) {
                            if (value != null && value.isNotEmpty && !value.contains('@')) {
                              return "Please enter a valid email address";
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Emergency Contacts Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "Emergency Contacts (Max 3) *",
                              style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            Text(
                              "${_emergencyContacts.length}/3 Added",
                              style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        
                        // Contacts List
                        if (_emergencyContacts.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0D14).withOpacity(0.4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFF1E2638)),
                            ),
                            child: const Center(
                              child: Text(
                                "No emergency contacts configured yet.\nAt least 1 verified contact is required.",
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13, height: 1.4),
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _emergencyContacts.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final contact = _emergencyContacts[index];
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A0D14).withOpacity(0.6),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFF1E2638)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.contact_phone_rounded, color: Color(0xFF00F2FE), size: 20),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            contact["name"] ?? "Emergency Contact",
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            contact["phone"] ?? "",
                                            style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (contact["verified"] == true)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF00F2FE).withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: const [
                                            Icon(Icons.verified_user_rounded, color: Color(0xFF00F2FE), size: 12),
                                            SizedBox(width: 4),
                                            Text(
                                              "Verified",
                                              style: TextStyle(color: Color(0xFF00F2FE), fontSize: 10, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF3B30), size: 20),
                                      onPressed: () {
                                        setState(() {
                                          _emergencyContacts.removeAt(index);
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        const SizedBox(height: 12),
                        
                        // Add Contact Button
                        if (_emergencyContacts.length < 3)
                          OutlinedButton.icon(
                            onPressed: () => _showAddContactDialog(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text(
                              "ADD EMERGENCY CONTACT",
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 0.5),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF00F2FE),
                              side: const BorderSide(color: Color(0xFF1E2638), width: 1.5),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        
                        // Mobile Number (Non-editable)
                        const Text("Mobile Number", style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(height: 8),
                        TextFormField(
                          initialValue: widget.phoneNumber,
                          enabled: false, // Cannot be edited
                          style: const TextStyle(color: Color(0xFF7E8B9B)),
                          decoration: _buildInputDecoration(
                            hintText: widget.phoneNumber,
                            icon: Icons.phone_android_rounded,
                            isDisabled: true,
                          ),
                        ),
                        const SizedBox(height: 28),
                        
                        // Save Button
                        ElevatedButton(
                          onPressed: _isLoading ? null : _saveProfile,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00F2FE),
                            foregroundColor: const Color(0xFF0A0D14),
                            minimumSize: const Size(double.infinity, 54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 4,
                          ),
                          child: _isLoading
                              ? const CircularProgressIndicator(color: Color(0xFF0A0D14))
                              : const Text(
                                  "SAVE PROFILE & CONTINUE",
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );

            // Responsive Layout: Side-by-side on wide screens, stacked on narrow (NO dividing line in middle)
            if (isWide) {
              return Row(
                children: [
                  Expanded(flex: 6, child: globeWidget),
                  Expanded(flex: 5, child: formWidget),
                ],
              );
            } else {
              return Column(
                children: [
                  Expanded(flex: 4, child: globeWidget),
                  Expanded(flex: 5, child: formWidget),
                ],
              );
            }
          },
        ),
      ),
    );
  }


  InputDecoration _buildInputDecoration({required String hintText, required IconData icon, bool isDisabled = false}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
      prefixIcon: Icon(icon, color: isDisabled ? const Color(0xFF1E2638) : const Color(0xFF00F2FE)),
      filled: true,
      fillColor: const Color(0xFF0A0D14).withOpacity(0.6),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF121824)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF1E2638)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF00F2FE)),
      ),
    );
  }
}
