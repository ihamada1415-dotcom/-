import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/character_atlas.dart';
import 'package:library_focus/features/library/library_backdrop.dart';
import 'package:material_ui/material_ui.dart' show AssetImage, precacheImage;

/// أدوات لتصوير الواجهات من الاختبارات (تشتغل بس لو SCREENSHOT_DIR موجود).
String? get screenshotDir => Platform.environment['SCREENSHOT_DIR'];

/// الصور تستخدم شخصيات الـ 3D (لو VECTOR=1 ترسم بالفيكتور).
bool get use3dCharacters => Platform.environment['VECTOR'] != '1';

Future<void> loadAppFonts() async {
  final loader = FontLoader('IBMPlexSansArabic');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/IBMPlexSansArabic-$w.ttf');
    if (f.existsSync()) {
      loader.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
  }
  await loader.load();
  const icons = '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(icons).existsSync()) {
    final i = FontLoader('MaterialIcons')
      ..addFont(File(icons).readAsBytes().then((b) => ByteData.view(b.buffer)));
    await i.load();
  }
  const emoji = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';
  if (File(emoji).existsSync()) {
    final e = FontLoader('NotoColorEmoji')
      ..addFont(File(emoji).readAsBytes().then((b) => ByteData.view(b.buffer)));
    await e.load();
  }
}

Future<void> snap(WidgetTester tester, Finder target, String name, {double ratio = 2}) async {
  final dir = screenshotDir;
  if (dir == null) return;
  // صور المشهد (رندر Blender) تتحمّل بشكل غير متزامن
  final ctx = tester.binding.rootElement!;
  await tester.runAsync(() => Future.wait([
        for (final p in LibraryArt.all) precacheImage(AssetImage(p), ctx),
        if (!use3dCharacters) Future.value() else CharacterAtlas.instance.load(),
      ]));
  await tester.pump();
  RenderObject? ro = tester.renderObject(target);
  while (ro != null && ro is! RenderRepaintBoundary) {
    ro = ro.parent;
  }
  final boundary = ro! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
