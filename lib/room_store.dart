import 'package:flutter/material.dart';

class RoomStore extends ChangeNotifier {
  static final RoomStore _instance = RoomStore._internal();
  factory RoomStore() => _instance;
  RoomStore._internal();

  // Clean production state: Start with an empty list of rooms (no test data)
  final List<Map<String, dynamic>> _rooms = [];

  List<Map<String, dynamic>> get rooms => List.unmodifiable(_rooms);

  void addRoom({
    required String name,
    required int memberLimit,
    IconData icon = Icons.security_rounded,
    Color color = const Color(0xFF00F2FE),
  }) {
    final newRoom = {
      "id": "room_${DateTime.now().millisecondsSinceEpoch}",
      "name": name,
      "membersCount": 1, // Current user is the 1st member
      "sharingCount": 1, // Currently sharing
      "memberLimit": memberLimit,
      "lastUpdate": "Just created",
      "icon": icon,
      "color": color,
    };
    _rooms.insert(0, newRoom);
    notifyListeners();
  }
}
