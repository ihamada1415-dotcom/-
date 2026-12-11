import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'features/avatar/character_atlas.dart';
import 'demo/demo_backend.dart';
import 'features/presence/presence_service.dart';
import 'providers.dart';

/// نسخة تجريبية تشتغل بدون Firebase (للويب والعرض):
/// flutter run -t lib/main_demo.dart
/// flutter build web -t lib/main_demo.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // صور الشخصيات الـ 3D تتحمل بالخلفية؛ لين تجهز تنرسم بالفيكتور
  CharacterAtlas.instance.load();
  final db = FakeFirebaseFirestore();
  await DemoSimulator(db).start();

  runApp(ProviderScope(
    overrides: [
      isDemoProvider.overrideWithValue(true),
      firestoreProvider.overrideWithValue(db),
      authServiceProvider.overrideWithValue(DemoAuthService(db)),
      presenceProvider.overrideWithValue(NoopPresence()),
    ],
    child: const LibraryFocusApp(),
  ));
}
