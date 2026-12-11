import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/auth/auth_repository.dart';
import 'features/presence/presence_service.dart';
import 'features/rooms/room_models.dart';
import 'features/rooms/room_repository.dart';
import 'features/session/session_repository.dart';
import 'features/social/social_repository.dart';

/// النسخة التجريبية (بدون Firebase، وفيها شخصيات وهمية). تنعدّل في main_demo.dart.
final isDemoProvider = Provider<bool>((_) => false);

final firestoreProvider = Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);

final authServiceProvider = Provider<AuthService>(
    (ref) => FirebaseAuthService(FirebaseAuth.instance, ref.watch(firestoreProvider)));

final presenceProvider = Provider<PresenceGateway>((_) => PresenceService(FirebaseDatabase.instance));

final roomRepositoryProvider = Provider((ref) => RoomRepository(ref.watch(firestoreProvider)));
final sessionRepositoryProvider =
    Provider((ref) => SessionRepository(ref.watch(firestoreProvider)));

final uidStreamProvider =
    StreamProvider<String?>((ref) => ref.watch(authServiceProvider).uidChanges());

final uidProvider = Provider<String?>((ref) => ref.watch(uidStreamProvider).value);

final profileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(authServiceProvider).watchProfile(uid);
});

final seatsProvider = StreamProvider.family<List<Seat>, String>(
    (ref, roomId) => ref.watch(roomRepositoryProvider).watchSeats(roomId));

final roomProvider = StreamProvider.family<Room, String>(
    (ref, roomId) => ref.watch(roomRepositoryProvider).watchRoom(roomId));

final historyProvider = StreamProvider<List<SessionRecord>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchHistory(uid);
});

/// ملخص التركيز: اليوم، السلسلة، وآخر 7 أيام.
class FocusSummary {
  const FocusSummary({
    required this.todayMinutes,
    required this.streakDays,
    required this.successCount,
    required this.burnedCount,
    required this.lastWeek,
  });

  final int todayMinutes;
  final int streakDays;
  final int successCount;
  final int burnedCount;

  /// 7 قيم: من قبل 6 أيام لين اليوم.
  final List<({DateTime day, int minutes})> lastWeek;

  static FocusSummary from(List<SessionRecord> sessions, DateTime now) {
    DateTime d(DateTime t) => DateTime(t.year, t.month, t.day);
    final today = d(now);
    final perDay = <DateTime, int>{};
    for (final s in sessions.where((s) => s.result == 'success')) {
      perDay.update(d(s.startedAt), (v) => v + s.durationMin, ifAbsent: () => s.durationMin);
    }
    var streak = 0;
    var cursor = today;
    if (!perDay.containsKey(cursor)) cursor = cursor.subtract(const Duration(days: 1));
    while (perDay.containsKey(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return FocusSummary(
      todayMinutes: perDay[today] ?? 0,
      streakDays: streak,
      successCount: sessions.where((s) => s.result == 'success').length,
      burnedCount: sessions.where((s) => s.result == 'burned').length,
      lastWeek: [
        for (var i = 6; i >= 0; i--)
          (day: today.subtract(Duration(days: i)), minutes: perDay[today.subtract(Duration(days: i))] ?? 0),
      ],
    );
  }
}

final focusSummaryProvider = Provider<FocusSummary>((ref) {
  final list = ref.watch(historyProvider).value ?? const <SessionRecord>[];
  return FocusSummary.from(list, DateTime.now());
});

// ── الأصدقاء والغرف ──
final socialRepositoryProvider = Provider((ref) => SocialRepository(ref.watch(firestoreProvider)));

final friendsProvider = StreamProvider<List<UserProfile>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(socialRepositoryProvider).watchFriends(uid);
});

final invitesProvider = StreamProvider<List<RoomInvite>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(socialRepositoryProvider).watchInvites(uid);
});

final myRoomsProvider = StreamProvider<List<RecentRoom>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(socialRepositoryProvider).watchMyRooms(uid);
});

/// كود الصداقة (ينولد أول مرة).
final friendCodeProvider = FutureProvider<String?>((ref) async {
  final uid = ref.watch(uidProvider);
  if (uid == null) return null;
  return ref.watch(socialRepositoryProvider).ensureFriendCode(uid);
});
