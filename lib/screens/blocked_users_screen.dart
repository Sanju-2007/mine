import 'package:flutter/material.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  // Mock list of blocked accounts
  final List<Map<String, String>> _blockedUsers = [
    {"uid": "b1", "name": "John Doe", "phone": "+1 (555) 012-3456"},
    {"uid": "b2", "name": "Mark Spencer", "phone": "+1 (555) 019-9876"}
  ];

  void _unblock(String uid, String name) {
    setState(() {
      _blockedUsers.removeWhere((item) => item["uid"] == uid);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$name was successfully unblocked."))
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Blocked Users", style: TextStyle(fontWeight: FontWeight.bold)),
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
            const Text(
              "Blocked users cannot request your safety positions or coordinates feed. "
              "They will only see your status as 'Location unavailable'.",
              style: TextStyle(color: Color(0xFF7E8B9B), height: 1.4, fontSize: 13),
            ),
            const SizedBox(height: 24),
            
            Expanded(
              child: _blockedUsers.isEmpty
                  ? const Center(
                      child: Text(
                        "No blocked users",
                        style: TextStyle(color: Color(0xFF7E8B9B)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _blockedUsers.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final user = _blockedUsers[index];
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
                                    user["name"]!,
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    user["phone"]!,
                                    style: const TextStyle(color: Color(0xFF7E8B9B), fontSize: 12),
                                  ),
                                ],
                              ),
                              ElevatedButton(
                                onPressed: () => _unblock(user["uid"]!, user["name"]!),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E2638),
                                  foregroundColor: const Color(0xFF00F2FE),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text("UNBLOCK"),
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
