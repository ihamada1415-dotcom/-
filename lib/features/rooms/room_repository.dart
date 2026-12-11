import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'room_models.dart';

class RoomFullException implements Exception {
  @override
  String toString() => 'المكتبة ممتلئة';
}

class RoomNotFoundException implements Exception {
  @override
  String toString() => 'ما فيه غرفة بهذا الكود';
}

class RoomRepository {
  RoomRepository(this._db, {Random? random}) : _random = random ?? Random();

  final FirebaseFirestore _db;
  final Random _random;

  static const publicPrefix = 'public-';
  static const maxPublicShards = 50;

  // بدون حروف متشابهة (O/0, I/1)
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  CollectionReference<Map<String, dynamic>> get _rooms => _db.collection('rooms');

  CollectionReference<Map<String, dynamic>> _seats(String roomId) =>
      _rooms.doc(roomId).collection('seats');

  Stream<Room> watchRoom(String roomId) =>
      _rooms.doc(roomId).snapshots().map(Room.fromDoc);

  Stream<List<Seat>> watchSeats(String roomId) => _seats(roomId).snapshots().map(
      (s) => s.docs.map(Seat.fromDoc).toList()..sort((a, b) => a.index.compareTo(b.index)));

  /// أول مكتبة عامة فيها كرسي فاضي (public-1، public-2، ...).
  Future<String> publicRoomWithSpace() async {
    for (var i = 1; i <= maxPublicShards; i++) {
      final id = '$publicPrefix$i';
      final count = (await _seats(id).count().get()).count ?? 0;
      if (count < Room.defaultCapacity) {
        await _ensurePublicRoom(id, i);
        return id;
      }
    }
    throw RoomFullException();
  }

  Future<void> _ensurePublicRoom(String id, int n) async {
    final ref = _rooms.doc(id);
    if ((await ref.get()).exists) return;
    await ref.set({
      'name': n == 1 ? 'المكتبة العامة' : 'المكتبة العامة $n',
      'type': 'public',
      'capacity': Room.defaultCapacity,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  String generateCode() =>
      List.generate(6, (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)]).join();

  Future<Room> createPrivateRoom({required String name, required String ownerUid}) async {
    // نتأكد إن الكود ما تكرر
    var code = generateCode();
    while ((await _rooms.where('code', isEqualTo: code).limit(1).get()).docs.isNotEmpty) {
      code = generateCode();
    }
    final ref = _rooms.doc();
    await ref.set({
      'name': name,
      'type': 'private',
      'code': code,
      'ownerUid': ownerUid,
      'capacity': Room.defaultCapacity,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return Room(id: ref.id, name: name, isPublic: false, code: code, ownerUid: ownerUid);
  }

  Future<Room> findByCode(String code) async {
    final q = await _rooms
        .where('code', isEqualTo: code.trim().toUpperCase())
        .limit(1)
        .get();
    if (q.docs.isEmpty) throw RoomNotFoundException();
    return Room.fromDoc(q.docs.first);
  }

  /// يحجز أول كرسي فاضي داخل transaction عشان ما يجلس اثنين على نفس الكرسي.
  /// يرجّع رقم الكرسي.
  Future<int> takeSeat({
    required String roomId,
    required UserProfile user,
    required String sessionId,
    required DateTime endsAt,
    int capacity = Room.defaultCapacity,
  }) {
    return _db.runTransaction<int>((tx) async {
      final refs = List.generate(capacity, (i) => _seats(roomId).doc('$i'));
      final snaps = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final r in refs) {
        snaps.add(await tx.get(r));
      }
      final free = snaps.indexWhere((s) => !s.exists || s.data()?['uid'] == user.uid);
      if (free == -1) throw RoomFullException();
      tx.set(refs[free], {
        'uid': user.uid,
        'name': user.name,
        'avatar': user.avatar.toMap(),
        'sessionId': sessionId,
        'startedAt': FieldValue.serverTimestamp(),
        'endsAt': Timestamp.fromDate(endsAt),
        'state': SeatState.sitting.name,
      });
      return free;
    });
  }

  Future<void> setSeatState(String roomId, int index, SeatState state) =>
      _seats(roomId).doc('$index').update({'state': state.name});

  Future<void> freeSeat(String roomId, int index) => _seats(roomId).doc('$index').delete();
}
