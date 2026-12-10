import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/character_painter.dart';
import 'package:library_focus/features/library/library_scene.dart';
import 'package:library_focus/features/rooms/room_models.dart';
import 'package:material_ui/material_ui.dart';

import 'visual/snap.dart';

Widget _host(List<Seat> seats, {Key? boundary, ValueChanged<SceneEvent>? onEvent}) => MaterialApp(
      theme: ThemeData(fontFamily: 'IBMPlexSansArabic', fontFamilyFallback: const ['NotoColorEmoji']),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: LibraryScene(seats: seats, myUid: 'u0', onEvent: onEvent),
            ),
          ),
        ),
      ),
    );

Seat _withState(Seat s, SeatState state) => Seat(
      index: s.index,
      uid: s.uid,
      name: s.name,
      avatar: s.avatar,
      sessionId: s.sessionId,
      endsAt: s.endsAt,
      state: state,
    );

Future<void> _advance(WidgetTester tester, Duration d) async {
  for (var t = 0; t < d.inMilliseconds; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

List<CharacterPainter> _characters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<CharacterPainter>()
    .toList();

void main() {
  setUpAll(loadAppFonts);

  testWidgets('الموجودين جالسين، الجديد يدخل يمشي ويجلس، والمحروق يقوم ويطلع', (tester) async {
    tester.view.physicalSize = const Size(780, 1320);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final events = <SceneEvent>[];

    final seats = demoSeats();
    await tester.pumpWidget(_host(seats, boundary: key, onEvent: events.add));
    await _advance(tester, const Duration(milliseconds: 300));

    // كل الموجودين جالسين يقرأون من أول ما تفتح المكتبة، وما فيه أحداث
    expect(_characters(tester), hasLength(seats.length));
    expect(_characters(tester).every((c) => c.pose == CharacterPose.sitting), isTrue);
    expect(find.text('أنت'), findsOneWidget);
    expect(find.text('محمد'), findsOneWidget);
    expect(events, isEmpty);
    await snap(tester, find.byKey(key), 'library_sitting');

    // شخص جديد يدخل → يمشي أول
    final newcomer = Seat(
      index: 4,
      uid: 'n',
      name: 'خالد',
      avatar: seats[1].avatar.copyWith(hair: 7, outfit: 4),
      sessionId: 'new',
      endsAt: DateTime(2026),
    );
    await tester.pumpWidget(_host([...seats, newcomer], boundary: key, onEvent: events.add));
    await _advance(tester, const Duration(milliseconds: 600));
    expect(_characters(tester).where((c) => c.pose == CharacterPose.walking), hasLength(1));
    expect(events.single.kind, SceneEventKind.joined);
    await snap(tester, find.byKey(key), 'library_entering');

    // يوصل ويجلس
    await _advance(tester, const Duration(seconds: 3));
    expect(_characters(tester).every((c) => c.pose == CharacterPose.sitting), isTrue);

    // محمد يحرق الروم → يقوم من الكرسي وفوقه 🔥، وريم تخلص جلستها وتحتفل
    final changed = [
      for (final s in [...seats, newcomer])
        s.uid == 'u1'
            ? _withState(s, SeatState.leaving)
            : s.uid == 'u2'
                ? _withState(s, SeatState.celebrating)
                : s,
    ];
    await tester.pumpWidget(_host(changed, boundary: key, onEvent: events.add));
    await _advance(tester, const Duration(milliseconds: 450));
    expect(find.text('🔥 محمد'), findsOneWidget);
    expect(find.text('⭐ ريم'), findsOneWidget);
    expect(_characters(tester).where((c) => c.pose == CharacterPose.cheering), hasLength(1));
    expect(events.map((e) => e.kind), containsAll([SceneEventKind.burned, SceneEventKind.completed]));
    await snap(tester, find.byKey(key), 'library_burned');

    // بعد ما يطلعون تنحذف كراسيهم وتختفي شخصياتهم
    await tester.pumpWidget(_host(
        [for (final s in [...seats, newcomer]) if (s.uid != 'u1' && s.uid != 'u2') s],
        boundary: key,
        onEvent: events.add));
    await _advance(tester, const Duration(seconds: 7));
    expect(find.text('🔥 محمد'), findsNothing);
    expect(_characters(tester), hasLength(seats.length - 1));
  });

  testWidgets('لو انحذف الكرسي فجأة (انقطع النت) الشخصية تقوم برضو', (tester) async {
    final seats = demoSeats();
    await tester.pumpWidget(_host(seats));
    await _advance(tester, const Duration(milliseconds: 100));
    await tester.pumpWidget(_host(seats.skip(1).toList()));
    await _advance(tester, const Duration(milliseconds: 200));
    expect(_characters(tester), hasLength(seats.length)); // للحين تقوم
    await _advance(tester, const Duration(seconds: 7));
    expect(_characters(tester), hasLength(seats.length - 1));
  });
}
