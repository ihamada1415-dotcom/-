import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/pixel_avatar_painter.dart';
import 'package:library_focus/features/library/library_scene.dart';
import 'package:library_focus/features/rooms/room_models.dart';
import 'package:material_ui/material_ui.dart';

/// خط حقيقي فيه عربي عشان صور الاختبار تكون مقروءة (اختياري).
Future<void> _loadFont() async {
  const path = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';
  if (!File(path).existsSync()) return;
  final loader = FontLoader('Scene')
    ..addFont(File(path).readAsBytes().then((b) => ByteData.view(b.buffer)));
  await loader.load();
}

Widget _host(List<Seat> seats, {Key? boundary}) => MaterialApp(
      theme: ThemeData(fontFamily: 'Scene'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: LibraryScene(seats: seats, myUid: 'u0'),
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

Future<void> _snap(WidgetTester tester, Key key, String name) async {
  final dir = Platform.environment['SCREENSHOT_DIR'];
  if (dir == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _advance(WidgetTester tester, Duration d) async {
  for (var t = 0; t < d.inMilliseconds; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(_loadFont);

  testWidgets('الموجودين جالسين، والجديد يدخل يمشي ويجلس، والمحروق يقوم ويطلع',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1120);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();

    final seats = demoSeats();
    await tester.pumpWidget(_host(seats, boundary: key));
    await tester.pump(const Duration(milliseconds: 100));

    // كل الموجودين جالسين يقرأون من أول ما تفتح المكتبة
    PixelAvatarPainter painterOf(Finder f) =>
        tester.widget<CustomPaint>(find.descendant(of: f, matching: find.byType(CustomPaint)))
            .painter! as PixelAvatarPainter;
    final avatars = find.byType(PixelAvatar);
    expect(avatars, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      expect(painterOf(avatars.at(i)).pose, AvatarPose.sittingReading);
    }
    expect(find.text('سارة'), findsNothing); // u0 = أنا → "أنت"
    expect(find.text('أنت'), findsOneWidget);
    expect(find.text('محمد'), findsOneWidget);
    await _snap(tester, key, 'library_sitting');

    // شخص جديد يدخل → يمشي أول
    final newcomer = Seat(
      index: 1,
      uid: 'n',
      name: 'خالد',
      avatar: seats[1].avatar.copyWith(hair: 6, outfit: 4),
      sessionId: 'new',
      endsAt: DateTime(2026),
    );
    await tester.pumpWidget(_host([...seats, newcomer], boundary: key));
    await tester.pump(const Duration(milliseconds: 600));
    expect(avatars, findsNWidgets(6));
    List<AvatarPose> poses() =>
        [for (var i = 0; i < avatars.evaluate().length; i++) painterOf(avatars.at(i)).pose];
    expect(poses().where((p) => p == AvatarPose.walkA || p == AvatarPose.walkB), hasLength(1));
    await _snap(tester, key, 'library_entering');

    // يوصل ويجلس
    await _advance(tester, const Duration(seconds: 4));
    expect(poses(), everyElement(AvatarPose.sittingReading));

    // محمد يحرق الروم → يقوم من الكرسي وفوقه 🔥
    final burned = [
      seats[0],
      _withState(seats[1], SeatState.leaving),
      ...seats.skip(2),
      newcomer,
    ];
    await tester.pumpWidget(_host(burned, boundary: key));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('🔥 محمد'), findsOneWidget);
    await _snap(tester, key, 'library_burned');

    // بعد ما يطلع ينحذف الكرسي، وشخصيته تختفي من المكتبة
    await tester.pumpWidget(_host([seats[0], ...seats.skip(2), newcomer], boundary: key));
    await _advance(tester, const Duration(seconds: 6));
    expect(find.text('🔥 محمد'), findsNothing);
    expect(avatars, findsNWidgets(5));
  });

  testWidgets('لو انحذف الكرسي فجأة (انقطع النت) الشخصية تقوم برضو', (tester) async {
    final seats = demoSeats();
    await tester.pumpWidget(_host(seats));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_host(seats.skip(1).toList()));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(PixelAvatar), findsNWidgets(5)); // للحين تقوم
    await _advance(tester, const Duration(seconds: 6));
    expect(find.byType(PixelAvatar), findsNWidgets(4));
  });
}
