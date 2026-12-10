import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/auth/auth_repository.dart';
import 'features/presence/presence_service.dart';
import 'features/rooms/room_models.dart';
import 'features/rooms/room_repository.dart';
import 'features/session/session_repository.dart';

final firestoreProvider = Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);
final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final rtdbProvider = Provider<FirebaseDatabase>((_) => FirebaseDatabase.instance);

final authRepositoryProvider = Provider(
    (ref) => AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(firestoreProvider)));
final roomRepositoryProvider = Provider((ref) => RoomRepository(ref.watch(firestoreProvider)));
final sessionRepositoryProvider =
    Provider((ref) => SessionRepository(ref.watch(firestoreProvider)));
final presenceServiceProvider = Provider((ref) => PresenceService(ref.watch(rtdbProvider)));

final authUserProvider =
    StreamProvider<User?>((ref) => ref.watch(authRepositoryProvider).authState());

final uidProvider = Provider<String?>((ref) => ref.watch(authUserProvider).value?.uid);

final profileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchProfile(uid);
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
