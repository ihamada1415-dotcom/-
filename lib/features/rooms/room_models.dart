import 'package:cloud_firestore/cloud_firestore.dart';

import '../avatar/avatar_model.dart';

enum SeatState { sitting, leaving, celebrating }

class Seat {
  const Seat({
    required this.index,
    required this.uid,
    required this.name,
    required this.avatar,
    required this.sessionId,
    required this.endsAt,
    this.state = SeatState.sitting,
  });

  final int index;
  final String uid;
  final String name;
  final Avatar avatar;
  final String sessionId;
  final DateTime endsAt;
  final SeatState state;

  factory Seat.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Seat(
      index: int.parse(doc.id),
      uid: d['uid'] as String,
      name: d['name'] as String? ?? '',
      avatar: Avatar.fromMap((d['avatar'] as Map?)?.cast<String, dynamic>()),
      sessionId: d['sessionId'] as String? ?? '',
      endsAt: (d['endsAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      state: SeatState.values.asNameMap()[d['state']] ?? SeatState.sitting,
    );
  }
}

class Room {
  const Room({
    required this.id,
    required this.name,
    required this.isPublic,
    this.code,
    this.capacity = Room.defaultCapacity,
    this.ownerUid,
  });

  static const defaultCapacity = 12;

  final String id;
  final String name;
  final bool isPublic;
  final String? code;
  final int capacity;
  final String? ownerUid;

  factory Room.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Room(
      id: doc.id,
      name: d['name'] as String? ?? 'المكتبة',
      isPublic: d['type'] != 'private',
      code: d['code'] as String?,
      capacity: (d['capacity'] as num?)?.toInt() ?? defaultCapacity,
      ownerUid: d['ownerUid'] as String?,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.avatar,
    this.coins = 0,
    this.totalFocusMin = 0,
    this.friendCode,
    this.focus,
  });

  final String uid;
  final String name;
  final Avatar avatar;
  final int coins;
  final int totalFocusMin;
  final String? friendCode;

  /// لو يركّز الحين: وين ولين متى (يشوفها أصدقاؤه).
  final FocusStatus? focus;

  /// يركّز فعلًا (الوقت ما خلص).
  bool focusingAt(DateTime now) => focus != null && focus!.endsAt.isAfter(now);

  factory UserProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return UserProfile(
      uid: doc.id,
      name: d['name'] as String? ?? '',
      avatar: Avatar.fromMap((d['avatar'] as Map?)?.cast<String, dynamic>()),
      coins: (d['coins'] as num?)?.toInt() ?? 0,
      totalFocusMin: (d['totalFocusMin'] as num?)?.toInt() ?? 0,
      friendCode: d['friendCode'] as String?,
      focus: FocusStatus.fromMap(d['focus']),
    );
  }
}

class FocusStatus {
  const FocusStatus({required this.roomId, required this.roomName, required this.endsAt});
  final String roomId;
  final String roomName;
  final DateTime endsAt;

  static FocusStatus? fromMap(Object? m) {
    if (m is! Map) return null;
    final end = m['endsAt'];
    if (m['roomId'] is! String || end is! Timestamp) return null;
    return FocusStatus(roomId: m['roomId'] as String, roomName: m['roomName'] as String? ?? '', endsAt: end.toDate());
  }
}

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.durationMin,
    required this.startedAt,
    required this.result,
  });

  final String id;
  final int durationMin;
  final DateTime startedAt;
  final String result; // running | success | burned

  factory SessionRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return SessionRecord(
      id: doc.id,
      durationMin: (d['durationMin'] as num?)?.toInt() ?? 0,
      startedAt: (d['startedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      result: d['result'] as String? ?? 'running',
    );
  }
}
