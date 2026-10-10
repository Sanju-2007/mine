import 'dart:convert';
import 'package:flutter/material.dart';
import '../sync_manager.dart';
import '../platform/attachment_picker.dart';

class ChatScreen extends StatefulWidget {
  final String roomId;
  final String roomName;

  const ChatScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    AuraSyncManager().addListener(_onSyncUpdate);
  }

  void _onSyncUpdate() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    AuraSyncManager().removeListener(_onSyncUpdate);
    _messageController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (text.length > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Message cannot exceed 1000 characters."))
      );
      return;
    }

    AuraSyncManager().sendChatMessage(widget.roomId, text);
    _messageController.clear();
  }

  void _uploadCustomBackground() async {
    try {
      final picker = AttachmentPicker.create();
      final result = await picker.pickImageAsDataUrl();
      if (result != null) {
        AuraSyncManager().updateRoomBackground(widget.roomId, result);
      }
    } catch (_) {}
  }

  void _showBackgroundSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0A0D14),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "CHOOSE CHAT BACKGROUND",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 100,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      // Upload Custom Button
                      GestureDetector(
                        onTap: () {
                          Navigator.pop(context);
                          _uploadCustomBackground();
                        },
                        child: Container(
                          width: 90,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121824),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF1E2638)),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: Color(0xFF00F2FE), size: 24),
                              SizedBox(height: 6),
                              Text(
                                "Upload",
                                style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      
                      // Built-in Gradients
                      _buildPresetOption(
                        context,
                        name: "Cyberpunk",
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E0B36), Color(0xFF4C0033)],
                        ),
                      ),
                      _buildPresetOption(
                        context,
                        name: "Deep Space",
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F2027), Color(0xFF2C5364)],
                        ),
                      ),
                      _buildPresetOption(
                        context,
                        name: "Aura Teal",
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0B3636), Color(0xFF00F2FE)],
                        ),
                      ),
                      _buildPresetOption(
                        context,
                        name: "Midnight",
                        gradient: const LinearGradient(
                          colors: [Color(0xFF141E30), Color(0xFF243B55)],
                        ),
                      ),
                      
                      // Reset to Default
                      GestureDetector(
                        onTap: () {
                          Navigator.pop(context);
                          AuraSyncManager().updateRoomBackground(widget.roomId, "default");
                        },
                        child: Container(
                          width: 90,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121824),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF1E2638)),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.refresh, color: Colors.grey, size: 24),
                              SizedBox(height: 6),
                              Text(
                                "Default",
                                style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPresetOption(BuildContext context, {required String name, required Gradient gradient}) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        AuraSyncManager().updateRoomBackground(widget.roomId, "preset:${name.toLowerCase().replaceAll(' ', '_')}");
      },
      child: Container(
        width: 90,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E2638)),
        ),
        child: Center(
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              shadows: [
                Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = AuraSyncManager().getRoomMessages(widget.roomId);
    final String? bg = AuraSyncManager().getRoomBackground(widget.roomId);
    BoxDecoration? containerDecoration;
    
    if (bg != null && bg != "default") {
      if (bg.startsWith("preset:")) {
        final preset = bg.substring(7);
        Gradient? gradient;
        if (preset == "cyberpunk") {
          gradient = const LinearGradient(
            colors: [Color(0xFF1E0B36), Color(0xFF4C0033)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );
        } else if (preset == "deep_space") {
          gradient = const LinearGradient(
            colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );
        } else if (preset == "aura_teal") {
          gradient = const LinearGradient(
            colors: [Color(0xFF0B3636), Color(0xFF00F2FE)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );
        } else if (preset == "midnight") {
          gradient = const LinearGradient(
            colors: [Color(0xFF141E30), Color(0xFF243B55)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );
        }
        
        if (gradient != null) {
          containerDecoration = BoxDecoration(gradient: gradient);
        }
      } else if (bg.startsWith("data:image")) {
        try {
          final bytes = base64Decode(bg.split(',').last);
          containerDecoration = BoxDecoration(
            image: DecorationImage(
              image: MemoryImage(bytes),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                Colors.black.withOpacity(0.4),
                BlendMode.dstATop,
              ),
            ),
          );
        } catch (_) {}
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.roomName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text("${messages.length} messages", style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 11)),
          ],
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.wallpaper, color: Color(0xFF00F2FE)),
            tooltip: "Chat Background",
            onPressed: _showBackgroundSelector,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Info banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF121824),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Color(0xFF00F2FE), size: 14),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Messages are end-to-end encrypted across trusted room members.",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          
          // Chat Messages List
          Expanded(
            child: Container(
              decoration: containerDecoration,
              child: messages.isEmpty
                  ? const Center(
                      child: Text(
                        "No messages yet. Send a message to start room chat!",
                        style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMe = msg["isMe"] == true;
  
                        return Align(
                          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.75,
                            ),
                            decoration: BoxDecoration(
                              color: isMe ? const Color(0xFF00F2FE) : const Color(0xFF121824),
                              borderRadius: BorderRadius.circular(16).copyWith(
                                bottomRight: isMe ? const Radius.circular(0) : const Radius.circular(16),
                                bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(0),
                              ),
                              border: Border.all(
                                color: isMe ? const Color(0xFF00F2FE) : const Color(0xFF1E2638),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                              children: [
                                if (!isMe)
                                  Text(
                                    msg["sender"] ?? "User",
                                    style: const TextStyle(
                                      color: Color(0xFF00F2FE),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                Text(
                                  msg["text"] ?? "",
                                  style: TextStyle(
                                    color: isMe ? const Color(0xFF0A0D14) : Colors.white,
                                    fontSize: 14,
                                    fontWeight: isMe ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
  
          // Message Input Field Bar
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xFF0A0D14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: "Type a private message...",
                      hintStyle: const TextStyle(color: Color(0xFF7E8B9B)),
                      filled: true,
                      fillColor: const Color(0xFF121824),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 12),
                CircleAvatar(
                  backgroundColor: const Color(0xFF00F2FE),
                  radius: 24,
                  child: IconButton(
                    icon: const Icon(Icons.send_rounded, color: Color(0xFF0A0D14), size: 20),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
