import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/avatar_model.dart';
import 'package:library_focus/features/avatar/character_painter.dart';
import 'package:material_ui/material_ui.dart';

import 'snap.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('لوحة الشخصيات', (tester) async {
    tester.view.physicalSize = const Size(1800, 1300);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final poses = CharacterPose.values;
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: Container(
          color: const Color(0xFF2A211C),
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 14, runSpacing: 14, children: [
            for (var i = 0; i < 16; i++)
              Character(
                avatar: Avatar(skin: i % 6, hair: i % 8, hairColor: (i * 3) % 8, outfit: i % 8),
                width: 90,
                pose: i < 8 ? CharacterPose.standing : poses[i % poses.length],
                mood: CharacterMood.values[i % 4],
                animate: false,
                seed: i,
              ),
          ]),
        ),
      ),
    ));
    await snap(tester, find.byKey(key), 'characters_sheet', ratio: 1.5);
  });
}
