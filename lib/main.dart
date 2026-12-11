import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'features/avatar/character_atlas.dart';

/// للتجربة المحلية مع Firebase Emulator:
/// flutter run --dart-define=USE_EMULATOR=true --dart-define=EMULATOR_HOST=10.0.2.2
const _useEmulator = bool.fromEnvironment('USE_EMULATOR');
const _emulatorHost = String.fromEnvironment('EMULATOR_HOST', defaultValue: 'localhost');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // صور الشخصيات الـ 3D تتحمل بالخلفية؛ لين تجهز تنرسم بالفيكتور
  CharacterAtlas.instance.load();
  // يقرأ إعدادات Firebase من google-services.json و GoogleService-Info.plist
  // (تنحط تلقائيًا لما تشغّل: flutterfire configure)
  await Firebase.initializeApp();

  if (_useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(_emulatorHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(_emulatorHost, 8080);
    FirebaseDatabase.instance.useDatabaseEmulator(_emulatorHost, 9000);
  }

  runApp(const ProviderScope(child: LibraryFocusApp()));
}
