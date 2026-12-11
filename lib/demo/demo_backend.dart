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
    await _seedFriends();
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
    final ni = (n + _rnd.nextInt(_names.length)) % _names.length;
    final name = _names[ni];
    // الأسماء بالقائمة: بنت، ولد، بنت، ولد...
    final g = ni.isEven ? Gender.girl : Gender.boy;
    final styles = Avatar.stylesFor(g);
    final outfits = Avatar.outfitsFor(g);
    final avatar = Avatar(
      gender: g,
      skin: _rnd.nextInt(Avatar.skinTones.length),
      hair: styles[_rnd.nextInt(styles.length)].index,
      hairColor: _rnd.nextInt(Avatar.hairColors.length),
      outfit: outfits[_rnd.nextInt(outfits.length)],
      beard: g == Gender.boy && _rnd.nextInt(3) > 0,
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

  /// أصدقاء تجريبيين: بعضهم يركّز الحين، وواحد دعاك لغرفة. وفيه واحد
  /// تقدر تضيفه بالكود RAWI42.
  Future<void> _seedFriends() async {
    final users = db.collection('users');
    final now = DateTime.now();
    const friends = [
      ('f1', 'ريم', Gender.girl, 1, 1, 1, 2, false, 410, true),
      ('f2', 'عبدالله', Gender.boy, 3, 6, 0, 4, true, 1260, true),
      ('f3', 'لمى', Gender.girl, 0, 5, 4, 5, false, 760, false),
      ('f4', 'فهد', Gender.boy, 2, 0, 0, 0, true, 95, false),
    ];
    // غرفة خاصة تجريبية (يدعوك لها عبدالله)
    await db.collection('rooms').doc('demo-room').set({
      'name': 'مذاكرة الكيمياء',
      'type': 'private',
      'code': 'KIMYA7',
      'ownerUid': 'f2',
      'capacity': SceneLayout.seatCount,
    });
    for (final (uid, name, gender, skin, hair, color, outfit, beard, mins, live) in friends) {
      await users.doc(uid).set({
        'name': name,
        'avatar': Avatar(gender: gender, skin: skin, hair: hair, hairColor: color, outfit: outfit, beard: beard)
            .toMap(),
        'totalFocusMin': mins,
        'friendCode': 'DEMO${uid.toUpperCase()}',
        if (live)
          'focus': {
            'roomId': uid == 'f2' ? 'demo-room' : roomId,
            'roomName': uid == 'f2' ? 'مذاكرة الكيمياء' : 'المكتبة العامة',
            'endsAt': Timestamp.fromDate(now.add(Duration(minutes: uid == 'f2' ? 38 : 17))),
          },
      });
      await users.doc(DemoAuthService.myUid).collection('friends').doc(uid).set({'since': Timestamp.now()});
      await users.doc(uid).collection('friends').doc(DemoAuthService.myUid).set({'since': Timestamp.now()});
    }
    await users.doc('f5').set({
      'name': 'جود',
      'avatar': const Avatar(gender: Gender.girl, skin: 4, hair: 2, hairColor: 2, outfit: 1).toMap(),
      'totalFocusMin': 530,
      'friendCode': 'RAWI42',
    });
    await users.doc(DemoAuthService.myUid).collection('invites').doc('demo-room').set({
      'fromUid': 'f2',
      'fromName': 'عبدالله',
      'roomName': 'مذاكرة الكيمياء',
      'at': Timestamp.now(),
    });
    // عبدالله جالس بالغرفة الخاصة
    await db.collection('rooms').doc('demo-room').collection('seats').doc('2').set({
      'uid': 'f2',
      'name': 'عبدالله',
      'avatar': const Avatar(skin: 3, hair: 6, hairColor: 0, outfit: 4, beard: true).toMap(),
      'sessionId': 'f2-session',
      'startedAt': Timestamp.now(),
      'endsAt': Timestamp.fromDate(now.add(const Duration(minutes: 38))),
      'state': 'sitting',
    });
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
