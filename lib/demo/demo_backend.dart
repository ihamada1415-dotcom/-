import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';

import '../features/auth/auth_repository.dart';
import '../features/avatar/avatar_model.dart';
import '../features/library/scene_layout.dart';

/// هوية تجريبية ثابتة.
class DemoAuthService with FirestoreProfiles implements AuthService {
  DemoAuthService(this.db);

  static const myUid = 'me';

  @override
  final FirebaseFirestore db;

  @override
  Stream<String?> uidChanges() => Stream.value(myUid);
}

/// يحاكي ناس حقيقيين بالمكتبة العامة: يدخلون، يجلسون، يحرقون الروم،
/// ويخلّصون جلساتهم. ويضيف العملات بدل Cloud Functions.
class DemoSimulator {
  DemoSimulator(this.db, {math.Random? random}) : _rnd = random ?? math.Random();

  final FakeFirebaseFirestore db;
  final math.Random _rnd;
  Timer? _timer;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sessionsSub;
  final _rewarded = <String>{};
  var _botCounter = 0;

  static const roomId = 'public-1';

  static const _names = [
    'سارة', 'محمد', 'ريم', 'عبدالله', 'نورة', 'فهد', 'لمى', 'خالد', 'جود', 'تركي',
    'هيا', 'سلطان', 'رهف', 'يوسف', 'دانة', 'عمر', 'شهد', 'ناصر', 'غلا', 'بدر',
  ];

  CollectionReference<Map<String, dynamic>> get _seats =>
      db.collection('rooms').doc(roomId).collection('seats');

  Future<void> start() async {
    await db.collection('rooms').doc(roomId).set({
      'name': 'المكتبة العامة',
      'type': 'public',
      'capacity': SceneLayout.seatCount,
    });
    // ناس جالسين من قبل
    final seats = List.generate(SceneLayout.seatCount, (i) => i)..shuffle(_rnd);
    for (final i in seats.take(7)) {
      await _sit(i);
    }
    await _seedHistory();
    _listenForRewards();
    _schedule();
  }

  void dispose() {
    _timer?.cancel();
    _sessionsSub?.cancel();
  }

  void _schedule() {
    _timer = Timer(Duration(milliseconds: 5500 + _rnd.nextInt(5000)), () async {
      await _tick();
      _schedule();
    });
  }

  Future<void> _tick() async {
    final snap = await _seats.get();
    final bots = snap.docs.where((d) => d['uid'] != DemoAuthService.myUid && d['state'] == 'sitting').toList();
    final taken = snap.docs.map((d) => int.parse(d.id)).toSet();
    final free = [for (var i = 0; i < SceneLayout.seatCount; i++) if (!taken.contains(i)) i];

    final roll = _rnd.nextDouble();
    if ((bots.length < 5 || roll < 0.45) && free.isNotEmpty) {
      await _sit(free[_rnd.nextInt(free.length)]);
    } else if (bots.isNotEmpty) {
      final victim = bots[_rnd.nextInt(bots.length)];
      final burn = bots.length > 9 || roll < 0.78;
      await victim.reference.update({'state': burn ? 'leaving' : 'celebrating'});
      await Future<void>.delayed(Duration(milliseconds: burn ? 2600 : 3200));
      final still = await victim.reference.get();
      if (still.exists && still['sessionId'] == victim['sessionId']) await victim.reference.delete();
    }
  }

  Future<void> _sit(int seat) async {
    final n = _botCounter++;
    final name = _names[(n + _rnd.nextInt(_names.length)) % _names.length];
    final avatar = Avatar(
      skin: _rnd.nextInt(Avatar.skinTones.length),
      hair: _rnd.nextInt(Avatar.hairStyles.length),
      hairColor: _rnd.nextInt(Avatar.hairColors.length),
      outfit: _rnd.nextInt(Avatar.outfits.length),
    );
    await _seats.doc('$seat').set({
      'uid': 'bot$n',
      'name': name,
      'avatar': avatar.toMap(),
      'sessionId': 'bot-session-$n',
      'startedAt': Timestamp.now(),
      'endsAt': Timestamp.fromDate(DateTime.now().add(Duration(minutes: 10 + _rnd.nextInt(50)))),
      'state': 'sitting',
    });
  }

  /// سجل تجريبي لآخر أيام عشان الإحصائيات ما تكون فاضية.
  Future<void> _seedHistory() async {
    final now = DateTime.now();
    var total = 0;
    for (var d = 6; d >= 1; d--) {
      final sessions = d == 4 ? 0 : 1 + _rnd.nextInt(3);
      for (var k = 0; k < sessions; k++) {
        final burned = _rnd.nextInt(5) == 0;
        final mins = [15, 25, 25, 30, 45, 60][_rnd.nextInt(6)];
        final start = DateTime(now.year, now.month, now.day - d, 9 + k * 4, _rnd.nextInt(50));
        final ref = db.collection('sessions').doc();
        _rewarded.add(ref.id);
        await ref.set({
          'uid': DemoAuthService.myUid,
          'roomId': roomId,
          'durationMin': mins,
          'startedAt': Timestamp.fromDate(start),
          'endedAt': Timestamp.fromDate(start.add(Duration(minutes: mins))),
          'result': burned ? 'burned' : 'success',
        });
        if (!burned) total += mins;
      }
    }
    await db.collection('users').doc(DemoAuthService.myUid).set(
      {'coins': total, 'totalFocusMin': total},
      SetOptions(merge: true),
    );
  }

  void _listenForRewards() {
    _sessionsSub = db
        .collection('sessions')
        .where('uid', isEqualTo: DemoAuthService.myUid)
        .snapshots()
        .listen((snap) async {
      for (final d in snap.docs) {
        if (d['result'] != 'success' || !_rewarded.add(d.id)) continue;
        final mins = (d['durationMin'] as num).toInt();
        await db.collection('users').doc(DemoAuthService.myUid).set({
          'coins': FieldValue.increment(mins),
          'totalFocusMin': FieldValue.increment(mins),
        }, SetOptions(merge: true));
      }
    });
  }
}
