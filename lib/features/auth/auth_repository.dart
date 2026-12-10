import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../avatar/avatar_model.dart';
import '../rooms/room_models.dart';

class AuthRepository {
  AuthRepository(this._auth, this._db);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Stream<User?> authState() => _auth.authStateChanges();

  /// دخول مجهول: ما يحتاج إيميل، وتقدر تربطه بحساب لاحقًا.
  Future<User> ensureSignedIn() async {
    final current = _auth.currentUser;
    if (current != null) return current;
    final cred = await _auth.signInAnonymously();
    return cred.user!;
  }

  Stream<UserProfile?> watchProfile(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => d.exists && d.data()?['name'] != null ? UserProfile.fromDoc(d) : null);

  /// العملات وإجمالي الدقائق يكتبها السيرفر بس (Cloud Functions).
  Future<void> saveProfile(String uid, {required String name, required Avatar avatar}) =>
      _db.collection('users').doc(uid).set({
        'name': name.trim(),
        'avatar': avatar.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
