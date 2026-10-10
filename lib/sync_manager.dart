import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'platform/sync_platform.dart';

/// AuraSyncManager handles real-time cross-tab and cross-device state synchronization.
/// Supports both Sandbox (Local Mock) and Production (Firestore) synchronization modes.
class AuraSyncManager extends ChangeNotifier {
  static final AuraSyncManager _instance = AuraSyncManager._internal();
  factory AuraSyncManager() => _instance;
  
  final SyncPlatform _syncPlatform = SyncPlatform.create();
  final List<StreamSubscription> _subscriptions = [];
  final Map<String, StreamSubscription> _roomMemberSubs = {};
  final Map<String, StreamSubscription> _roomMessageSubs = {};
  final Map<String, StreamSubscription> _roomRequestSubs = {};

  AuraSyncManager._internal() {
    _initWebSync();
    _initFirebaseAuthListener();
    _initMockInvitations();
  }

  // Active sync state
  Map<String, dynamic>? _userProfile;
  final List<Map<String, dynamic>> _rooms = [];
  final Set<String> _optimisticRoomIds = {};
  final Map<String, List<Map<String, dynamic>>> _roomMembers = {};
  final Map<String, List<Map<String, dynamic>>> _roomMessages = {};
  final Map<String, List<Map<String, dynamic>>> _roomSosAlerts = {};
  final List<Map<String, dynamic>> _pendingRequests = [];
  final List<Map<String, dynamic>> _mySentRequests = [];
  final List<Map<String, dynamic>> _incomingInvitations = [];
  final Map<String, Map<String, dynamic>> _incomingLocations = {};

  Map<String, dynamic>? get userProfile => _userProfile;
  List<Map<String, dynamic>> get rooms => List.unmodifiable(_rooms);
  List<Map<String, dynamic>> get pendingRequests => List.unmodifiable(_pendingRequests.where((r) => r["status"] == "pending"));
  List<Map<String, dynamic>> get mySentRequests => List.unmodifiable(_mySentRequests);
  List<Map<String, dynamic>> get incomingInvitations => List.unmodifiable(_incomingInvitations);

  // Checks if running in local sandbox demo mode
  bool get _isSandbox => false;

  bool get isSandbox => _isSandbox;

  String get functionsBaseUrl {
    if (_isSandbox) {
      return "http://localhost:5001/aura-local-demo-project/us-central1";
    }
    final String project = FirebaseFirestore.instance.app.options.projectId;
    const bool useEmulators = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
    if (kDebugMode && useEmulators) {
      final String host = defaultTargetPlatform == TargetPlatform.android ? "10.0.2.2" : "localhost";
      return "http://$host:5001/$project/us-central1";
    }
    return "https://us-central1-$project.cloudfunctions.net";
  }

  void _initMockInvitations() {
    if (_isSandbox) {
      _incomingInvitations.add({
        "id": "invite_mock_1",
        "roomId": "room_mock_999",
        "roomName": "Premium Location Circle",
        "invitedBy": "Alice Smith",
        "status": "pending",
        "timestamp": DateTime.now().subtract(const Duration(minutes: 45)).toIso8601String(),
      });
    }
  }

  void _initWebSync() {
    _syncPlatform.initWebSync(_handleIncomingBroadcast);
  }

  void _broadcast(Map<String, dynamic> data) {
    _syncPlatform.broadcast(data);
  }

  void _initFirebaseAuthListener() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        initFirestoreSync();
      } else {
        _clearAllSubscriptions();
        _userProfile = null;
        _rooms.clear();
        _roomMembers.clear();
        _roomMessages.clear();
        _pendingRequests.clear();
        _mySentRequests.clear();
        _incomingInvitations.clear();
        notifyListeners();
      }
    });
  }

  void _clearAllSubscriptions() {
    for (var s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
    for (var s in _roomMemberSubs.values) {
      s.cancel();
    }
    _roomMemberSubs.clear();
    for (var s in _roomMessageSubs.values) {
      s.cancel();
    }
    _roomMessageSubs.clear();
    for (var s in _roomRequestSubs.values) {
      s.cancel();
    }
    _roomRequestSubs.clear();
  }

  // --- Real Firestore Synchronizer Initialization ---
  void initFirestoreSync() {
    _clearAllSubscriptions();

    if (_isSandbox) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // 1. Live stream authenticated user profile document
    String name = "A member";
    String phone = "";
    String email = "";
    List<Map<String, dynamic>> emergencyContacts = [];

    _subscriptions.add(
      FirebaseFirestore.instance.collection('users').doc(uid).snapshots().listen((snap) {
        if (snap.exists) {
          final data = snap.data() ?? {};
          name = data["name"] ?? "A member";
          
          final List<dynamic> contactsRaw = data["emergencyContacts"] ?? [];
          emergencyContacts = contactsRaw.map((c) => Map<String, dynamic>.from(c)).toList();
          
          // Backward compatibility migration fallback
          if (emergencyContacts.isEmpty && (data["emergencyPhone"] != null || data["emergencyName"] != null)) {
            emergencyContacts = [
              {
                "name": data["emergencyName"] ?? "Emergency Contact",
                "phone": data["emergencyPhone"] ?? "",
                "verified": data["emergencyVerified"] ?? false,
              }
            ];
          }

          _userProfile = {
            "uid": uid,
            "name": name,
            "phone": phone,
            "email": email,
            "emergencyContacts": emergencyContacts,
          };
          notifyListeners();
        }
      })
    );

    _subscriptions.add(
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc('info')
          .snapshots()
          .listen((snap) {
        if (snap.exists) {
          final data = snap.data() ?? {};
          phone = data["phoneNumber"] ?? "";
          email = data["email"] ?? "";
          _userProfile = {
            "uid": uid,
            "name": name,
            "phone": phone,
            "email": email,
            "emergencyContacts": emergencyContacts,
          };
          notifyListeners();
        }
      })
    );

    // 2. Live stream user's incoming invitations (mailbox)
    _subscriptions.add(
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('invitations')
          .snapshots()
          .listen((snap) {
        final List<Map<String, dynamic>> invites = [];
        for (var doc in snap.docs) {
          final data = doc.data();
          invites.add({
            "id": doc.id,
            "roomId": data["roomId"] ?? doc.id,
            "roomName": data["roomName"] ?? "Room Invitation",
            "invitedBy": data["invitedBy"] ?? "Someone",
            "status": data["status"] ?? "pending",
            "timestamp": (data["invitedAt"] as Timestamp?)?.toDate().toIso8601String() ?? DateTime.now().toIso8601String(),
          });
        }
        _incomingInvitations.clear();
        _incomingInvitations.addAll(invites);
        notifyListeners();
      })
    );

    // 3. Live stream user's active room memberships
    _subscriptions.add(
      FirebaseFirestore.instance
          .collectionGroup('members')
          .where('uid', isEqualTo: uid)
          .snapshots()
          .listen((membersSnap) async {
        final List<Map<String, dynamic>> newRooms = [];
        
        for (var memberDoc in membersSnap.docs) {
          final roomRef = memberDoc.reference.parent.parent;
          if (roomRef == null) continue;

          final roomId = roomRef.id;
          final roomSnap = await roomRef.get();
          if (!roomSnap.exists) continue;

          final roomData = roomSnap.data() ?? {};
          final role = memberDoc.data()['role'] ?? 'member';

          newRooms.add({
            "id": roomId,
            "name": roomData["name"] ?? "Room",
            "inviteCode": roomData["inviteCode"] ?? "",
            "memberLimit": roomData["memberLimit"] ?? 30,
            "membersCount": roomData["membersCount"] ?? roomData["memberCount"] ?? 1,
            "sharingCount": roomData["sharingCount"] ?? 0,
            "createdAt": (roomData["createdAt"] as Timestamp?)?.toDate().toIso8601String(),
          });

          // Fetch & listen to sub-elements
          _setupRoomMembersListener(roomId);
          _setupRoomMessagesListener(roomId);
          
          if (role == 'owner' || role == 'admin') {
            _setupJoinRequestsListener(roomId);
          }
        }

        // Merge updates instead of clearing the list
        final newRoomIds = newRooms.map((r) => r["id"] as String).toSet();
        _optimisticRoomIds.removeWhere((id) => newRoomIds.contains(id));
        _rooms.removeWhere((r) => !newRoomIds.contains(r["id"]) && !_optimisticRoomIds.contains(r["id"]));

        for (final newRoom in newRooms) {
          final int index = _rooms.indexWhere((r) => r["id"] == newRoom["id"]);
          if (index != -1) {
            _rooms[index] = newRoom;
          } else {
            _rooms.add(newRoom);
          }
        }
        notifyListeners();
      }, onError: (err) {
        print("AuraSyncManager: active rooms memberships listener error: $err");
      })
    );

    // 4. Live stream user's incoming locations (shared by other users)
    _subscriptions.add(
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('incomingLocations')
          .snapshots()
          .listen((snap) {
        _incomingLocations.clear();
        for (var doc in snap.docs) {
          _incomingLocations[doc.id] = doc.data();
        }
        _applyIncomingLocations();
      }, onError: (err) {
        print("AuraSyncManager: incoming locations listener error: $err");
      })
    );
  }

  void _applyIncomingLocations() {
    _roomMembers.forEach((roomId, membersList) {
      for (var member in membersList) {
        final String mUid = member["uid"] ?? "";
        if (_incomingLocations.containsKey(mUid)) {
          final loc = _incomingLocations[mUid]!;
          member["lat"] = loc["latitude"];
          member["lng"] = loc["longitude"];
          member["battery"] = loc["batteryPercentage"] ?? 90;
          member["lastSeen"] = "Updated Live";
        }
      }
      
      // Update sharingCount in the room list
      for (final r in _rooms) {
        if (r["id"] == roomId) {
          r["sharingCount"] = membersList.where((m) => m["status"] == "sharing").length;
          break;
        }
      }
    });
    notifyListeners();
  }

  void _setupRoomMembersListener(String roomId) {
    if (_roomMemberSubs.containsKey(roomId)) return;

    final sub = FirebaseFirestore.instance
        .collection('rooms')
        .doc(roomId)
        .collection('members')
        .snapshots()
        .listen((membersSnap) {
      final List<Map<String, dynamic>> members = [];
      for (var doc in membersSnap.docs) {
        final data = doc.data();
        final String mUid = data["uid"] ?? doc.id;
        final loc = _incomingLocations[mUid];

        members.add({
          "uid": mUid,
          "name": data["name"] ?? "Member",
          "phone": data["phone"] ?? "",
          "lat": loc != null ? loc["latitude"] : (data["lat"] as num?)?.toDouble(),
          "lng": loc != null ? loc["longitude"] : (data["lng"] as num?)?.toDouble(),
          "battery": loc != null ? (loc["batteryPercentage"] ?? 90) : (data["battery"] ?? 90),
          "status": data["sharingStatus"] ?? "paused",
          "sharingStatus": data["sharingStatus"] ?? "paused",
          "lastSeen": loc != null ? "Updated Live" : (data["lastSeen"] ?? "Active"),
        });
      }
      _roomMembers[roomId] = members;

      // Update local counts dynamically
      for (final r in _rooms) {
        if (r["id"] == roomId) {
          r["membersCount"] = members.length;
          r["sharingCount"] = members.where((m) => m["status"] == "sharing").length;
          break;
        }
      }
      notifyListeners();
    }, onError: (err) {
      print("AuraSyncManager: members listener error for room $roomId: $err");
    });

    _roomMemberSubs[roomId] = sub;
    _subscriptions.add(sub);
  }

  void _setupRoomMessagesListener(String roomId) {
    if (_roomMessageSubs.containsKey(roomId)) return;

    final sub = FirebaseFirestore.instance
        .collection('rooms')
        .doc(roomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots()
        .listen((messagesSnap) {
      final List<Map<String, dynamic>> messages = [];
      final myUid = FirebaseAuth.instance.currentUser?.uid;
      for (var doc in messagesSnap.docs) {
        final data = doc.data();
        messages.add({
          "id": doc.id,
          "sender": data["senderName"] ?? "User",
          "text": data["text"] ?? "",
          "timestamp": (data["timestamp"] as Timestamp?)?.toDate().toIso8601String() ?? DateTime.now().toIso8601String(),
          "isMe": data["senderId"] == myUid,
        });
      }
      _roomMessages[roomId] = messages;
      notifyListeners();
    });

    _roomMessageSubs[roomId] = sub;
    _subscriptions.add(sub);
  }

  void _setupJoinRequestsListener(String roomId) {
    if (_roomRequestSubs.containsKey(roomId)) return;

    final sub = FirebaseFirestore.instance
        .collection('rooms')
        .doc(roomId)
        .collection('joinRequests')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((requestsSnap) {
      // Clear out pending requests for this room and rebuild
      _pendingRequests.removeWhere((req) => req["roomId"] == roomId);

      for (var doc in requestsSnap.docs) {
        final data = doc.data();
        _pendingRequests.add({
          "id": doc.id,
          "roomId": roomId,
          "roomName": _rooms.firstWhere((r) => r["id"] == roomId, orElse: () => {})["name"] ?? "Room",
          "userName": data["userName"] ?? "User",
          "userPhone": data["userPhone"] ?? "",
          "userUid": data["uid"] ?? doc.id,
          "timestamp": (data["requestedAt"] as Timestamp?)?.toDate().toIso8601String() ?? DateTime.now().toIso8601String(),
          "status": "pending",
        });
      }
      notifyListeners();
    });

    _roomRequestSubs[roomId] = sub;
    _subscriptions.add(sub);
  }

  void _handleIncomingBroadcast(Map<String, dynamic> data) {
    if (!_isSandbox) return; // Ignore broadcast channel events in real Firestore mode
    
    final String type = data["type"] ?? "";

    if (type == "ROOM_CREATED") {
      final room = data["room"];
      if (room != null) {
        final bool exists = _rooms.any((r) => r["id"] == room["id"]);
        if (!exists) {
          _rooms.add(room);
          notifyListeners();
        }
      }
    } else if (type == "JOIN_REQUEST") {
      final String code = data["code"] ?? "";
      final Map<String, dynamic> sender = data["sender"] ?? {};

      Map<String, dynamic>? ownedRoom;
      for (final r in _rooms) {
        if (r["inviteCode"] == code || r["id"] == code) {
          ownedRoom = r;
          break;
        }
      }

      if (ownedRoom != null) {
        final String reqId = data["reqId"] ?? "req_${DateTime.now().millisecondsSinceEpoch}";
        final bool exists = _pendingRequests.any((req) => req["id"] == reqId);

        if (!exists) {
          _pendingRequests.insert(0, {
            "id": reqId,
            "roomId": ownedRoom["id"],
            "roomName": ownedRoom["name"],
            "userName": sender["name"] ?? "User #2",
            "userPhone": sender["phone"] ?? "+15550299",
            "userUid": sender["uid"] ?? "user_2",
            "timestamp": DateTime.now().toIso8601String(),
            "status": "pending",
          });
          notifyListeners();
        }
      }
    } else if (type == "JOIN_APPROVED") {
      final String reqId = data["reqId"] ?? "";
      final String userUid = data["userUid"] ?? "";
      final Map<String, dynamic> room = data["room"] ?? {};

      if (_userProfile != null && _userProfile!["uid"] == userUid) {
        final bool alreadyHasRoom = _rooms.any((r) => r["id"] == room["id"]);
        if (!alreadyHasRoom && room.isNotEmpty) {
          _rooms.insert(0, room);
        }
        for (final req in _mySentRequests) {
          if (req["id"] == reqId) {
            req["status"] = "approved";
            break;
          }
        }
        notifyListeners();
      }

      final String roomId = room["id"] ?? "";
      if (roomId.isNotEmpty) {
        _roomMembers.putIfAbsent(roomId, () => []);
        final bool alreadyMember = _roomMembers[roomId]!.any((m) => m["uid"] == userUid);
        if (!alreadyMember) {
          _roomMembers[roomId]!.add({
            "uid": userUid,
            "name": data["userName"] ?? "Member",
            "phone": data["userPhone"] ?? "",
            "lat": null,
            "lng": null,
            "battery": 90,
            "status": "sharing",
            "lastSeen": "Approved by Owner",
          });
          notifyListeners();
        }
      }
    } else if (type == "JOIN_DECLINED") {
      final String reqId = data["reqId"] ?? "";
      final String userUid = data["userUid"] ?? "";

      if (_userProfile != null && _userProfile!["uid"] == userUid) {
        for (final req in _mySentRequests) {
          if (req["id"] == reqId) {
            req["status"] = "declined";
            break;
          }
        }
        notifyListeners();
      }
    } else if (type == "LOCATION_UPDATE") {
      final String roomId = data["roomId"] ?? "";
      final String uid = data["uid"] ?? "";
      if (_roomMembers.containsKey(roomId)) {
        for (final m in _roomMembers[roomId]!) {
          if (m["uid"] == uid) {
            m["lat"] = data["lat"];
            m["lng"] = data["lng"];
            m["lastSeen"] = "Updated Live";
            break;
          }
        }
        notifyListeners();
      }
    } else if (type == "CHAT_MESSAGE") {
      final String roomId = data["roomId"] ?? "";
      final msg = data["msg"];
      if (roomId.isNotEmpty && msg != null) {
        _roomMessages.putIfAbsent(roomId, () => []);
        _roomMessages[roomId]!.add(msg);
        notifyListeners();
      }
    } else if (type == "SOS_ALERT") {
      final String roomId = data["roomId"] ?? "";
      final alert = data["alert"];
      if (roomId.isNotEmpty && alert != null) {
        _roomSosAlerts.putIfAbsent(roomId, () => []);
        _roomSosAlerts[roomId]!.add(alert);
        notifyListeners();
      }
    } else if (type == "ROOM_BACKGROUND_UPDATE") {
      final String roomId = data["roomId"] ?? "";
      final String background = data["background"] ?? "";
      if (roomId.isNotEmpty) {
        for (final r in _rooms) {
          if (r["id"] == roomId) {
            r["chatBackground"] = background;
            break;
          }
        }
        notifyListeners();
      }
    }
  }

  // --- Profile Operations ---
  void saveProfile({
    required String name,
    String? email,
    required String phone,
    required List<Map<String, dynamic>> emergencyContacts,
  }) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? "user_${phone.replaceAll(RegExp(r'\D'), '')}";
    
    _userProfile = {
      "uid": uid,
      "name": name,
      "email": email ?? "",
      "phone": phone,
      "emergencyContacts": emergencyContacts,
      "updatedAt": DateTime.now().toIso8601String(),
    };

    if (!_isSandbox) {
      FirebaseFirestore.instance.collection('users').doc(uid).set({
        'name': name,
        'emergencyContacts': emergencyContacts,
        'createdAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
        'status': 'online',
      }, SetOptions(merge: true));

      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc('info')
          .set({
        'phoneNumber': phone,
        'email': email ?? "",
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    notifyListeners();
  }

  // --- Room Operations ---
  Future<Map<String, dynamic>> createRoom({
    required String name,
    required int memberLimit,
  }) async {
    if (_isSandbox) {
      final String roomId = "room_${DateTime.now().millisecondsSinceEpoch}";
      final String inviteCode = (100000 + (DateTime.now().millisecondsSinceEpoch % 899999)).toString();
      
      final room = {
        "id": roomId,
        "name": name,
        "inviteCode": inviteCode,
        "memberLimit": memberLimit,
        "createdAt": DateTime.now().toIso8601String(),
        "createdBy": _userProfile?["name"] ?? "User #1",
        "membersCount": 1,
        "sharingCount": 1,
        "lastUpdate": "Just created",
      };

      _rooms.insert(0, room);
      _roomMembers[roomId] = [
        {
          "uid": _userProfile?["uid"] ?? "user_me",
          "name": _userProfile?["name"] ?? "Room Owner",
          "phone": _userProfile?["phone"] ?? "+15550199",
          "lat": 37.7749,
          "lng": -122.4194,
          "battery": 95,
          "status": "sharing",
          "lastSeen": "Just now",
        }
      ];

      _broadcast({
        "type": "ROOM_CREATED",
        "room": room,
      });
      notifyListeners();
      return room;
    } else {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        try {
          final token = await user.getIdToken();
          final response = await http.post(
            Uri.parse("$functionsBaseUrl/createRoom"),
            headers: {
              "Authorization": "Bearer $token",
              "Content-Type": "application/json",
            },
            body: jsonEncode({
              "name": name,
              "memberLimit": memberLimit,
            }),
          );
          if (response.statusCode == 200) {
            final resData = jsonDecode(response.body);
            if (resData["status"] == "success") {
              final String serverRoomId = resData["roomId"];
              final String serverInviteCode = resData["inviteCode"];
              final room = {
                "id": serverRoomId,
                "name": name,
                "inviteCode": serverInviteCode,
                "memberLimit": memberLimit,
                "createdAt": DateTime.now().toIso8601String(),
                "createdBy": _userProfile?["name"] ?? "User #1",
                "membersCount": 1,
                "sharingCount": 1,
                "lastUpdate": "Just created",
              };
              
              // Optimistically insert to local _rooms list to avoid UI lookup race conditions
              _rooms.insert(0, room);
              _optimisticRoomIds.add(serverRoomId);
              notifyListeners();

              return room;
            } else {
              throw Exception(resData["error"] ?? "Failed to create room");
            }
          } else {
            throw Exception("Server returned status code ${response.statusCode}: ${response.body}");
          }
        } catch (e) {
          print("Error creating room on server: $e");
          rethrow;
        }
      } else {
        throw Exception("User is not authenticated");
      }
    }
  }

  // Submit Join Request: Sends request to Room Owner
  Map<String, dynamic> submitJoinRequest(String code) {
    String cleanCode = code.trim();
    final String reqId = "req_${DateTime.now().millisecondsSinceEpoch}";

    final requestInfo = {
      "id": reqId,
      "code": cleanCode,
      "timestamp": DateTime.now().toIso8601String(),
      "status": "pending",
    };

    if (_isSandbox) {
      _mySentRequests.insert(0, requestInfo);

      _broadcast({
        "type": "JOIN_REQUEST",
        "reqId": reqId,
        "code": cleanCode,
        "sender": {
          "uid": _userProfile?["uid"] ?? "user_2",
          "name": _userProfile?["name"] ?? "User #2",
          "phone": _userProfile?["phone"] ?? "+15550299",
        }
      });
      notifyListeners();
    } else {
      _mySentRequests.insert(0, requestInfo);
      notifyListeners();

      // Call functions API in background
      _callSubmitJoinRequest(cleanCode, reqId);
    }

    return requestInfo;
  }

  Future<void> _callSubmitJoinRequest(String code, String reqId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final token = await user.getIdToken();
      final response = await http.post(
        Uri.parse("$functionsBaseUrl/submitJoinRequest"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: jsonEncode({
          "inviteCode": code,
        }),
      );

      if (response.statusCode != 200) {
        print("Failed to submit join request: ${response.body}");
      }
    } catch (e) {
      print("Network error submitting request: $e");
    }
  }

  // Room Owner Approves Pending Request
  void approveJoinRequest(String requestId) {
    if (_isSandbox) {
      Map<String, dynamic>? targetReq;
      for (final req in _pendingRequests) {
        if (req["id"] == requestId) {
          req["status"] = "approved";
          targetReq = req;
          break;
        }
      }

      if (targetReq != null) {
        final String roomId = targetReq["roomId"];
        final String userUid = targetReq["userUid"];

        _roomMembers.putIfAbsent(roomId, () => []);
        final bool alreadyMember = _roomMembers[roomId]!.any((m) => m["uid"] == userUid);

        if (!alreadyMember) {
          _roomMembers[roomId]!.add({
            "uid": userUid,
            "name": targetReq["userName"],
            "phone": targetReq["userPhone"],
            "lat": null,
            "lng": null,
            "battery": 90,
            "status": "sharing",
            "lastSeen": "Approved by Owner",
          });

          for (final r in _rooms) {
            if (r["id"] == roomId) {
              r["membersCount"] = _roomMembers[roomId]!.length;
              r["sharingCount"] = _roomMembers[roomId]!.where((m) => m["status"] == "sharing").length;
              
              _broadcast({
                "type": "JOIN_APPROVED",
                "reqId": requestId,
                "userUid": userUid,
                "userName": targetReq["userName"],
                "userPhone": targetReq["userPhone"],
                "room": r,
              });
              break;
            }
          }
        }
      }
      notifyListeners();
    } else {
      final req = _pendingRequests.firstWhere((r) => r["id"] == requestId, orElse: () => {});
      if (req.isNotEmpty) {
        final String roomId = req["roomId"];
        final String requesterUid = req["userUid"];
        
        _pendingRequests.removeWhere((r) => r["id"] == requestId);
        notifyListeners();

        _callReviewJoinRequest(roomId, requesterUid, "approve");
      }
    }
  }

  // Room Owner Declines Pending Request
  void declineJoinRequest(String requestId) {
    if (_isSandbox) {
      Map<String, dynamic>? targetReq;
      for (final req in _pendingRequests) {
        if (req["id"] == requestId) {
          req["status"] = "declined";
          targetReq = req;
          break;
        }
      }

      if (targetReq != null) {
        _broadcast({
          "type": "JOIN_DECLINED",
          "reqId": requestId,
          "userUid": targetReq["userUid"],
        });
      }
      notifyListeners();
    } else {
      final req = _pendingRequests.firstWhere((r) => r["id"] == requestId, orElse: () => {});
      if (req.isNotEmpty) {
        final String roomId = req["roomId"];
        final String requesterUid = req["userUid"];

        _pendingRequests.removeWhere((r) => r["id"] == requestId);
        notifyListeners();

        _callReviewJoinRequest(roomId, requesterUid, "decline");
      }
    }
  }

  Future<void> _callReviewJoinRequest(String roomId, String requesterUid, String action) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final token = await user.getIdToken();
      final response = await http.post(
        Uri.parse("$functionsBaseUrl/reviewJoinRequest"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: jsonEncode({
          "roomId": roomId,
          "requesterUid": requesterUid,
          "action": action,
        }),
      );

      if (response.statusCode != 200) {
        print("Failed to review join request: ${response.body}");
      }
    } catch (e) {
      print("Network error reviewing request: $e");
    }
  }

  // --- Room Invitations (Mailbox Management) ---
  Future<void> acceptInvitation(String inviteId) async {
    if (_isSandbox) {
      _incomingInvitations.removeWhere((i) => i["id"] == inviteId);
      final mockRoom = {
        "id": inviteId,
        "name": "Premium Location Circle",
        "inviteCode": "847291",
        "memberLimit": 30,
        "membersCount": 2,
        "sharingCount": 2,
        "createdAt": DateTime.now().toIso8601String(),
        "createdBy": "Alice Smith",
        "lastUpdate": "Just joined",
      };
      _rooms.insert(0, mockRoom);
      _roomMembers[inviteId] = [
        {"uid": "alice", "name": "Alice Smith", "phone": "+15551000", "lat": 37.7749, "lng": -122.4194, "battery": 88, "status": "sharing", "lastSeen": "Just now"},
        {"uid": _userProfile?["uid"] ?? "user_me", "name": _userProfile?["name"] ?? "You", "phone": _userProfile?["phone"] ?? "", "lat": 37.7749, "lng": -122.4194, "battery": 100, "status": "sharing", "lastSeen": "Just now"},
      ];
      notifyListeners();
    } else {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        try {
          final token = await user.getIdToken();
          final response = await http.post(
            Uri.parse("$functionsBaseUrl/acceptMailboxInvitation"),
            headers: {
              "Authorization": "Bearer $token",
              "Content-Type": "application/json",
            },
            body: jsonEncode({
              "inviteId": inviteId,
            }),
          );
          if (response.statusCode != 200) {
            print("Failed to accept invitation: ${response.body}");
          }
        } catch (e) {
          print("Network error accepting invitation: $e");
        }
      }
    }
  }

  Future<void> declineInvitation(String inviteId) async {
    if (_isSandbox) {
      _incomingInvitations.removeWhere((i) => i["id"] == inviteId);
      notifyListeners();
    } else {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('invitations')
          .doc(inviteId)
          .delete();
    }
  }

  // Real-time Location Broadcast (Local Sandbox)
  void updateDeviceLocation(String roomId, Position position) {
    final String uid = _userProfile?["uid"] ?? "user_me";
    if (_roomMembers.containsKey(roomId)) {
      for (final m in _roomMembers[roomId]!) {
        if (m["uid"] == uid) {
          m["lat"] = position.latitude;
          m["lng"] = position.longitude;
          m["lastSeen"] = "Updated Live";
          break;
        }
      }
    }

    _broadcast({
      "type": "LOCATION_UPDATE",
      "roomId": roomId,
      "uid": uid,
      "lat": position.latitude,
      "lng": position.longitude,
    });

    notifyListeners();
  }

  List<Map<String, dynamic>> getRoomMembers(String roomId) {
    return _roomMembers[roomId] ?? [];
  }

  // Real-time Chat
  void sendChatMessage(String roomId, String text) {
    final String senderName = _userProfile?["name"] ?? "User";
    
    if (_isSandbox) {
      final msg = {
        "id": "msg_${DateTime.now().millisecondsSinceEpoch}",
        "sender": senderName,
        "text": text,
        "timestamp": DateTime.now().toIso8601String(),
        "isMe": true,
      };

      _roomMessages.putIfAbsent(roomId, () => []);
      _roomMessages[roomId]!.add(msg);

      _broadcast({
        "type": "CHAT_MESSAGE",
        "roomId": roomId,
        "msg": {
          "id": msg["id"],
          "sender": senderName,
          "text": text,
          "timestamp": msg["timestamp"],
          "isMe": false,
        }
      });
      notifyListeners();
    } else {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        FirebaseFirestore.instance
            .collection('rooms')
            .doc(roomId)
            .collection('messages')
            .add({
          'senderId': uid,
          'senderName': senderName,
          'text': text,
          'timestamp': FieldValue.serverTimestamp(),
        });
      }
    }
  }

  List<Map<String, dynamic>> getRoomMessages(String roomId) {
    return _roomMessages[roomId] ?? [];
  }

  // Real-time SOS
  void triggerSos(String roomId, String reason) {
    final String senderName = _userProfile?["name"] ?? "User";
    final alert = {
      "id": "sos_${DateTime.now().millisecondsSinceEpoch}",
      "sender": senderName,
      "reason": reason,
      "timestamp": DateTime.now().toIso8601String(),
      "resolved": false,
    };

    _roomSosAlerts.putIfAbsent(roomId, () => []);
    _roomSosAlerts[roomId]!.add(alert);

    _broadcast({
      "type": "SOS_ALERT",
      "roomId": roomId,
      "alert": alert,
    });

    notifyListeners();
  }

  List<Map<String, dynamic>> getActiveSosAlerts(String roomId) {
    return (_roomSosAlerts[roomId] ?? []).where((s) => s["resolved"] == false).toList();
  }

  // Get room background
  String? getRoomBackground(String roomId) {
    for (final r in _rooms) {
      if (r["id"] == roomId) {
        return r["chatBackground"] as String?;
      }
    }
    return null;
  }

  // Update room background
  void updateRoomBackground(String roomId, String backgroundDataUrl) {
    for (final r in _rooms) {
      if (r["id"] == roomId) {
        r["chatBackground"] = backgroundDataUrl;
        break;
      }
    }

    _broadcast({
      "type": "ROOM_BACKGROUND_UPDATE",
      "roomId": roomId,
      "background": backgroundDataUrl,
    });

    notifyListeners();
  }
}
