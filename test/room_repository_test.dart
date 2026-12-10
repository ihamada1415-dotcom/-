import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/avatar_model.dart';
import 'package:library_focus/features/rooms/room_models.dart';
import 'package:library_focus/features/rooms/room_repository.dart';

UserProfile user(String id) => UserProfile(uid: id, name: id, avatar: const Avatar());

void main() {
  late FakeFirebaseFirestore db;
  late RoomRepository repo;
  final endsAt = DateTime(2026, 12, 10, 12);

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = RoomRepository(db);
  });

  test('الشخصيات تجلس جنب بعض بالترتيب', () async {
    final a = await repo.takeSeat(roomId: 'r', user: user('a'), sessionId: 's1', endsAt: endsAt);
    final b = await repo.takeSeat(roomId: 'r', user: user('b'), sessionId: 's2', endsAt: endsAt);
    expect([a, b], [0, 1]);

    final seats = await repo.watchSeats('r').first;
    expect(seats.map((s) => s.uid), ['a', 'b']);
    expect(seats.first.state, SeatState.sitting);
  });

  test('اللي يقوم يفضى كرسيه وأحد ثاني يقدر يجلس فيه', () async {
    await repo.takeSeat(roomId: 'r', user: user('a'), sessionId: 's1', endsAt: endsAt);
    await repo.takeSeat(roomId: 'r', user: user('b'), sessionId: 's2', endsAt: endsAt);
    await repo.setSeatState('r', 0, SeatState.leaving);
    expect((await repo.watchSeats('r').first).first.state, SeatState.leaving);

    await repo.freeSeat('r', 0);
    final c = await repo.takeSeat(roomId: 'r', user: user('c'), sessionId: 's3', endsAt: endsAt);
    expect(c, 0);
  });

  test('نفس المستخدم ما ياخذ كرسيين', () async {
    final first = await repo.takeSeat(roomId: 'r', user: user('a'), sessionId: 's1', endsAt: endsAt);
    final again = await repo.takeSeat(roomId: 'r', user: user('a'), sessionId: 's2', endsAt: endsAt);
    expect(again, first);
    expect((await repo.watchSeats('r').first), hasLength(1));
  });

  test('المكتبة الممتلئة ترمي RoomFullException', () async {
    for (var i = 0; i < Room.defaultCapacity; i++) {
      await repo.takeSeat(roomId: 'r', user: user('u$i'), sessionId: 's$i', endsAt: endsAt);
    }
    expect(
      () => repo.takeSeat(roomId: 'r', user: user('late'), sessionId: 'x', endsAt: endsAt),
      throwsA(isA<RoomFullException>()),
    );
  });

  test('المكتبة العامة: لو الأولى امتلأت نروح للثانية', () async {
    expect(await repo.publicRoomWithSpace(), 'public-1');
    for (var i = 0; i < Room.defaultCapacity; i++) {
      await repo.takeSeat(roomId: 'public-1', user: user('u$i'), sessionId: 's$i', endsAt: endsAt);
    }
    expect(await repo.publicRoomWithSpace(), 'public-2');
    final room = await repo.watchRoom('public-2').first;
    expect(room.isPublic, isTrue);
  });

  test('الغرفة الخاصة تنلقى بالكود', () async {
    final room = await repo.createPrivateRoom(name: 'شلة المذاكرة', ownerUid: 'a');
    expect(room.code, hasLength(6));
    final found = await repo.findByCode(room.code!.toLowerCase());
    expect(found.id, room.id);
    expect(found.isPublic, isFalse);
    expect(() => repo.findByCode('ZZZZZZ'), throwsA(isA<RoomNotFoundException>()));
  });
}
