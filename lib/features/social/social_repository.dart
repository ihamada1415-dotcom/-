import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../rooms/room_models.dart';

class FriendNotFoundException implements Exception {
  @override
  String toString() => 'ما لقينا أحد بهذا الكود';
}

class SelfFriendException implements Exception {
  @override
  String toString() => 'هذا كودك أنت 😄';
}

/// دعوة من صديق لغرفة.
class RoomInvite {
  const RoomInvite({
    required this.roomId,
    required this.roomName,
    required this.fromUid,
    required this.fromName,
    required this.at,
  });

  final String roomId;
  final String roomName;
  final String fromUid;
  final String fromName;
  final DateTime at;

  factory RoomInvite.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return RoomInvite(
      roomId: d.id,
      roomName: m['roomName'] as String? ?? 'غرفة',
      fromUid: m['fromUid'] as String? ?? '',
      fromName: m['fromName'] as String? ?? '',
      at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// غرفة خاصة دخلتها قبل (للرجوع لها بسرعة).
class RecentRoom {
  const RecentRoom({required this.id, required this.name, this.code, required this.at});
  final String id;
  final String name;
  final String? code;
  final DateTime at;

  factory RecentRoom.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return RecentRoom(
      id: d.id,
      name: m['name'] as String? ?? 'غرفة',
      code: m['code'] as String?,
      at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// الأصدقاء، حالة "يركّز الحين"، الدعوات، وغرفي.
///
/// الصداقة متبادلة: اللي يضيف يكتب المستندين (users/A/friends/B و users/B/friends/A)،
/// والقواعد تسمح لأي طرف ينشئ أو يحذف الاثنين.
class SocialRepository {
  SocialRepository(this._db, {Random? random}) : _random = random ?? Random();

  final FirebaseFirestore _db;
  final Random _random;

  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const maxFriends = 30;

  DocumentReference<Map<String, dynamic>> _user(String uid) => _db.collection('users').doc(uid);

  String generateCode() => List.generate(6, (_) => _alphabet[_random.nextInt(_alphabet.length)]).join();

  /// يعطي المستخدم كود صداقة لو ما عنده.
  Future<String> ensureFriendCode(String uid) async {
    final snap = await _user(uid).get();
    final existing = snap.data()?['friendCode'] as String?;
    if (existing != null && existing.isNotEmpty) return existing;
    var code = generateCode();
    while ((await _db.collection('users').where('friendCode', isEqualTo: code).limit(1).get()).docs.isNotEmpty) {
      code = generateCode();
    }
    await _user(uid).set({'friendCode': code}, SetOptions(merge: true));
    return code;
  }

  Future<UserProfile> findByCode(String code) async {
    final q = await _db
        .collection('users')
        .where('friendCode', isEqualTo: code.trim().toUpperCase())
        .limit(1)
        .get();
    if (q.docs.isEmpty) throw FriendNotFoundException();
    return UserProfile.fromDoc(q.docs.first);
  }

  Future<UserProfile> addFriendByCode(String myUid, String code) async {
    final other = await findByCode(code);
    if (other.uid == myUid) throw SelfFriendException();
    final b = _db.batch();
    final now = FieldValue.serverTimestamp();
    b.set(_user(myUid).collection('friends').doc(other.uid), {'since': now});
    b.set(_user(other.uid).collection('friends').doc(myUid), {'since': now});
    await b.commit();
    return other;
  }

  Future<void> removeFriend(String myUid, String otherUid) async {
    final b = _db.batch();
    b.delete(_user(myUid).collection('friends').doc(otherUid));
    b.delete(_user(otherUid).collection('friends').doc(myUid));
    await b.commit();
  }

  Stream<List<String>> watchFriendIds(String uid) => _user(uid)
      .collection('friends')
      .limit(maxFriends)
      .snapshots()
      .map((s) => s.docs.map((d) => d.id).toList());

  Stream<List<UserProfile>> watchProfiles(List<String> uids) {
    if (uids.isEmpty) return Stream.value(const []);
    return _db
        .collection('users')
        .where(FieldPath.documentId, whereIn: uids.take(maxFriends).toList())
        .snapshots()
        .map((s) => s.docs.where((d) => d.data()['name'] != null).map(UserProfile.fromDoc).toList());
  }

  /// ملفات الأصدقاء، وتتحدث لو انضاف أو انحذف أحد (يبدّل الاشتراك).
  Stream<List<UserProfile>> watchFriends(String uid) {
    late StreamController<List<UserProfile>> c;
    StreamSubscription<List<String>>? ids;
    StreamSubscription<List<UserProfile>>? profiles;
    c = StreamController<List<UserProfile>>(
      onListen: () {
        ids = watchFriendIds(uid).listen((list) {
          profiles?.cancel();
          profiles = watchProfiles(list).listen(c.add, onError: c.addError);
        }, onError: c.addError);
      },
      onCancel: () async {
        await profiles?.cancel();
        await ids?.cancel();
      },
    );
    return c.stream;
  }

  // ── حالة التركيز (يشوفها الأصدقاء) ──
  Future<void> setFocus(String uid, {required String roomId, required String roomName, required DateTime endsAt}) =>
      _user(uid).set({
        'focus': {'roomId': roomId, 'roomName': roomName, 'endsAt': Timestamp.fromDate(endsAt)},
      }, SetOptions(merge: true));

  Future<void> clearFocus(String uid) => _user(uid).set({'focus': null}, SetOptions(merge: true));

  // ── الدعوات ──
  Future<void> invite({required UserProfile from, required String toUid, required Room room}) =>
      _user(toUid).collection('invites').doc(room.id).set({
        'fromUid': from.uid,
        'fromName': from.name,
        'roomName': room.name,
        'at': FieldValue.serverTimestamp(),
      });

  Stream<List<RoomInvite>> watchInvites(String uid) => _user(uid)
      .collection('invites')
      .snapshots()
      .map((s) => s.docs.map(RoomInvite.fromDoc).toList()..sort((a, b) => b.at.compareTo(a.at)));

  Future<void> dismissInvite(String uid, String roomId) => _user(uid).collection('invites').doc(roomId).delete();

  // ── غرفي ──
  Future<void> rememberRoom(String uid, Room room) => _user(uid).collection('rooms').doc(room.id).set({
        'name': room.name,
        'code': room.code,
        'at': FieldValue.serverTimestamp(),
      });

  Future<void> forgetRoom(String uid, String roomId) => _user(uid).collection('rooms').doc(roomId).delete();

  Stream<List<RecentRoom>> watchMyRooms(String uid) => _user(uid)
      .collection('rooms')
      .snapshots()
      .map((s) => s.docs.map(RecentRoom.fromDoc).toList()..sort((a, b) => b.at.compareTo(a.at)));

  Future<void> renameRoom(String roomId, String name) =>
      _db.collection('rooms').doc(roomId).update({'name': name.trim()});
}
