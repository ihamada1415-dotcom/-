import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../avatar/avatar_model.dart';
import '../rooms/room_models.dart';

/// الهوية والملف الشخصي. فيه نسخة Firebase ونسخة تجريبية (demo).
abstract class AuthService {
  Stream<String?> uidChanges();
  Stream<UserProfile?> watchProfile(String uid);
  Future<void> saveProfile(String uid, {required String name, required Avatar avatar});
}

/// يقرأ ويكتب الملف الشخصي في Firestore (مشتركة بين Firebase والتجريبي).
mixin FirestoreProfiles implements AuthService {
  FirebaseFirestore get db;

  @override
  Stream<UserProfile?> watchProfile(String uid) => db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => d.exists && d.data()?['name'] != null ? UserProfile.fromDoc(d) : null);

  /// العملات وإجمالي الدقائق يكتبها السيرفر بس (Cloud Functions).
  @override
  Future<void> saveProfile(String uid, {required String name, required Avatar avatar}) =>
      db.collection('users').doc(uid).set({
        'name': name.trim(),
        'avatar': avatar.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}

class FirebaseAuthService with FirestoreProfiles implements AuthService {
  FirebaseAuthService(this._auth, this.db);

  final FirebaseAuth _auth;
  @override
  final FirebaseFirestore db;

  /// دخول مجهول: ما يحتاج إيميل، وتقدر تربطه بحساب لاحقًا.
  @override
  Stream<String?> uidChanges() async* {
    if (_auth.currentUser == null) await _auth.signInAnonymously();
    yield* _auth.authStateChanges().map((u) => u?.uid);
  }
}
