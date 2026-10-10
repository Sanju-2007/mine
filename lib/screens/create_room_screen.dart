import 'package:flutter/material.dart';
import '../widgets/route_transition.dart';
import '../room_store.dart';
import '../sync_manager.dart';
import 'invite_members_screen.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key});

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final TextEditingController _nameController = TextEditingController();
  int _memberLimit = 30;
  bool _isLoading = false;

  void _createRoom() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a room name"))
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Save room to RoomStore & AuraSyncManager
      final roomData = await AuraSyncManager().createRoom(
        name: name,
        memberLimit: _memberLimit,
      );
      final String roomId = roomData["id"];

      RoomStore().addRoom(
        name: name,
        memberLimit: _memberLimit,
        icon: Icons.security_rounded,
        color: const Color(0xFF00F2FE),
      );

      setState(() {
        _isLoading = false;
      });

      if (mounted) {
        // Transition to Invite Screen for the new room
        Navigator.pushReplacement(
          context,
          AuraPageRoute(
            page: InviteMembersScreen(
              roomId: roomId,
              roomName: name,
            ),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error creating room: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Create Room", style: TextStyle(fontWeight: FontWeight.bold)),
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
            Text(
              "Start a Private Space",
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "Create a secure room. You can invite members using private codes or invite links.",
              style: TextStyle(color: Color(0xFF7E8B9B), height: 1.4),
            ),
            const SizedBox(height: 36),
            
            // Room Name Input
            TextField(
              controller: _nameController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: "ROOM NAME",
                labelStyle: const TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold),
                hintText: "e.g., Family, Hiking Group",
                hintStyle: const TextStyle(color: Color(0xFF1E2638)),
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
            
            // Member Limit Slider
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF121824),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E2638)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Member Limit",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        "$_memberLimit members",
                        style: const TextStyle(color: Color(0xFF00F2FE), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Limits maintain stability and reduce database bandwidth costs. Default is 30.",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 12, height: 1.3),
                  ),
                  const SizedBox(height: 12),
                  Slider.adaptive(
                    value: _memberLimit.toDouble(),
                    min: 5,
                    max: 50,
                    divisions: 9,
                    activeColor: const Color(0xFF00F2FE),
                    inactiveColor: const Color(0xFF1E2638),
                    onChanged: (value) {
                      setState(() {
                        _memberLimit = value.toInt();
                      });
                    },
                  ),
                ],
              ),
            ),
            
            const Spacer(),
            
            ElevatedButton(
              onPressed: _isLoading ? null : _createRoom,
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
                  : const Text("CREATE ROOM", style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
