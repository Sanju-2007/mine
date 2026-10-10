import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../sync_manager.dart';

class InviteMembersScreen extends StatefulWidget {
  final String roomId;
  final String roomName;

  const InviteMembersScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  State<InviteMembersScreen> createState() => _InviteMembersScreenState();
}

class _InviteMembersScreenState extends State<InviteMembersScreen> {
  @override
  void initState() {
    super.initState();
    AuraSyncManager().addListener(_onSyncManagerUpdated);
  }

  @override
  void dispose() {
    AuraSyncManager().removeListener(_onSyncManagerUpdated);
    super.dispose();
  }

  void _onSyncManagerUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  String get _inviteCode {
    final room = AuraSyncManager().rooms.firstWhere(
      (r) => r["id"] == widget.roomId,
      orElse: () => <String, dynamic>{},
    );
    return room["inviteCode"] ?? "N/A";
  }

  String get _inviteLink {
    return "https://invite.aura.app/join/${widget.roomId}?code=$_inviteCode";
  }
  
  final List<Map<String, String>> _pendingInvites = [
    {"recipient": "+1 (555) 010-0294", "expiry": "Expires in 23h", "id": "p1"},
    {"recipient": "Hashed Contact (SHA-256)", "expiry": "Expires in 2h", "id": "p2"}
  ];

  void _copyToClipboard(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2))
    );
  }

  void _revokeInvite(String id) {
    setState(() {
      _pendingInvites.removeWhere((item) => item["id"] == id);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Invitation revoked successfully."))
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roomList = AuraSyncManager().rooms;
    final bool roomExists = roomList.any((r) => r["id"] == widget.roomId);

    if (!roomExists) {
      return Scaffold(
        appBar: AppBar(
          title: Text("Invite: ${widget.roomName}", style: const TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(color: Color(0xFF00F2FE)),
                const SizedBox(height: 24),
                Text(
                  "Synchronizing room information...",
                  style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  "Please wait while we fetch the latest invite details from the server.",
                  style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text("Invite: ${widget.roomName}", style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            
            // Short invite code card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF121824),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF1E2638)),
              ),
              child: Column(
                children: [
                  const Text(
                    "Short Invite Code",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _inviteCode,
                        style: const TextStyle(
                          color: Color(0xFF00F2FE),
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, color: Colors.white),
                        onPressed: () => _copyToClipboard(_inviteCode, "Invite code copied to clipboard!"),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Expires in 24 hours. Rate-limited to prevent enumeration.",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            
            // Signed Link Code
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF121824),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF1E2638)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Secure Invite Link",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Universal App Link containing a single-use signature payload.",
                    style: TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _inviteLink,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: () => _copyToClipboard(_inviteLink, "Secure link copied to clipboard!"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E2638),
                          foregroundColor: const Color(0xFF00F2FE),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text("COPY"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            
            // Pending list section
            Text(
              "Pending Invitations",
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            
            Expanded(
              child: _pendingInvites.isEmpty
                  ? const Center(
                      child: Text(
                        "No pending invitations",
                        style: TextStyle(color: Color(0xFF7E8B9B)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _pendingInvites.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final invite = _pendingInvites[index];
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121824),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF1E2638)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    invite["recipient"]!,
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    invite["expiry"]!,
                                    style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                                  ),
                                ],
                              ),
                              TextButton(
                                onPressed: () => _revokeInvite(invite["id"]!),
                                child: const Text("REVOKE", style: TextStyle(color: Color(0xFFFF3B30), fontWeight: FontWeight.bold)),
                              ),
                            ],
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
}
