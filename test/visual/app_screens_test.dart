import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/app.dart';
import 'package:library_focus/demo/demo_backend.dart';
import 'package:library_focus/features/avatar/avatar_model.dart';
import 'package:library_focus/features/presence/presence_service.dart';
import 'package:library_focus/providers.dart';
import 'package:material_ui/material_ui.dart';

import 'snap.dart';

/// يشغّل التطبيق كامل بالنسخة التجريبية ويصوّر كل الشاشات.
void main() {
  setUpAll(loadAppFonts);

  Future<(DemoSimulator, ProviderContainer)> boot(WidgetTester tester, {bool withProfile = true}) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    final sim = DemoSimulator(db);
    await tester.runAsync(sim.start);
    final auth = DemoAuthService(db);
    if (withProfile) {
      await auth.saveProfile(DemoAuthService.myUid,
          name: 'محمد', avatar: const Avatar(skin: 2, hair: 6, hairColor: 0, outfit: 4, beard: true));
    }
    final container = ProviderContainer(overrides: [
      isDemoProvider.overrideWithValue(true),
      firestoreProvider.overrideWithValue(db),
      authServiceProvider.overrideWithValue(auth),
      presenceProvider.overrideWithValue(NoopPresence()),
    ]);
    await tester.pumpWidget(RepaintBoundary(
      key: const Key('app'),
      child: UncontrolledProviderScope(container: container, child: const LibraryFocusApp()),
    ));
    await settle(tester);
    return (sim, container);
  }

  testWidgets('الترحيب والشخصية', (tester) async {
    final (sim, _) = await boot(tester, withProfile: false);
    await snap(tester, find.byKey(const Key('app')), 'screen_welcome');
    await tester.tap(find.text('يلا نبدأ'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'محمد');
    await settle(tester);
    await snap(tester, find.byKey(const Key('app')), 'screen_name');
    await tester.tap(find.text('التالي'));
    await settle(tester);
    await snap(tester, find.byKey(const Key('app')), 'screen_avatar');
    await tester.tap(find.text('ادخل المكتبة'));
    await settle(tester, ms: 1500);
    expect(find.textContaining('محمد'), findsWidgets);
    sim.dispose();
  });

  testWidgets('الرئيسية، المكتبة، الجلسة، الحرق، والسجل', (tester) async {
    final (sim, container) = await boot(tester);
    await snap(tester, find.byKey(const Key('app')), 'screen_home');

    await tester.tap(find.text('ادخل'));
    await settle(tester, ms: 1500);
    await snap(tester, find.byKey(const Key('app')), 'screen_library');

    // لوحة الجو: نختار ليلة مطر
    await tester.tap(find.byTooltip('الجو والأصوات'));
    await settle(tester, ms: 900);
    await tester.tap(find.text('🌧️ ليلة مطر'));
    await settle(tester, ms: 600);
    await snap(tester, find.byKey(const Key('app')), 'screen_ambience');
    await tester.tapAt(const Offset(200, 120));
    await settle(tester, ms: 1200);
    await snap(tester, find.byKey(const Key('app')), 'screen_library_rain');

    await tester.tap(find.text('اجلس وابدأ التركيز'));
    await settle(tester, ms: 3000);
    expect(find.text('اضغط مطوّل للاستسلام'), findsOneWidget);
    await snap(tester, find.byKey(const Key('app')), 'screen_session');

    // استسلام بالضغط المطول
    final gesture = await tester.startGesture(tester.getCenter(find.text('اضغط مطوّل للاستسلام')));
    await settle(tester, ms: 1500);
    await gesture.up();
    await settle(tester, ms: 1200);
    expect(find.text('حرقت الروم!'), findsOneWidget);
    await snap(tester, find.byKey(const Key('app')), 'screen_burned');

    await tester.tap(find.text('الرئيسية'));
    await settle(tester, ms: 3500);
    await tester.scrollUntilVisible(find.text('سجلّك وإحصائياتك'), 250, scrollable: find.byType(Scrollable).first);
    await settle(tester, ms: 300);
    await tester.tap(find.text('سجلّك وإحصائياتك'));
    await settle(tester, ms: 1500);
    await snap(tester, find.byKey(const Key('app')), 'screen_stats');
    container.read(routerProvider).pop();
    await settle(tester, ms: 1200);
    await tester.scrollUntilVisible(find.text('الأصدقاء'), -250, scrollable: find.byType(Scrollable).first);
    await settle(tester, ms: 300);
    await tester.tap(find.text('الأصدقاء'));
    await settle(tester, ms: 1500);
    expect(find.text('يركّزون الحين'), findsOneWidget);
    await snap(tester, find.byKey(const Key('app')), 'screen_friends');
    sim.dispose();
    await settle(tester, ms: 3000);
  });
}

/// نمشي الوقت بخطوات (المشهد متحرك دايمًا، فما ينفع pumpAndSettle).
Future<void> settle(WidgetTester tester, {int ms = 900}) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
}
