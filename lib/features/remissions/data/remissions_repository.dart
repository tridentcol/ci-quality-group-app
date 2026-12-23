import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/remission.dart';

/// Acceso a la colección `remissions`. El consecutivo (001, 002…) sale de un
/// contador atómico, igual que ventas y movimientos de material.
class RemissionsRepository {
  RemissionsRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestorePaths.remissions);

  DocumentReference<Map<String, dynamic>> get _counterRef => _firestore
      .collection(FirestorePaths.counters)
      .doc(FirestorePaths.remissionsCounter);

  Future<Remission> create(
    RemissionData data, {
    required String createdBy,
    required String createdByName,
  }) {
    final ref = _col.doc();
    return _firestore.runTransaction<Remission>((txn) async {
      final snap = await txn.get(_counterRef);
      final next = ((snap.data()?['value'] as num?)?.toInt() ?? 0) + 1;
      final remission = Remission(
        id: ref.id,
        consecutive: Remission.formatConsecutive(next),
        data: data,
        createdBy: createdBy,
        createdByName: createdByName,
        createdAt: AppClock.now(),
      );
      txn.set(_counterRef, {'value': next}, SetOptions(merge: true));
      txn.set(ref, remission.toMap());
      return remission;
    });
  }

  Future<void> update(String id, RemissionData data) {
    return _col.doc(id).update({
      ...data.toMap(),
      'updatedAt': Timestamp.fromDate(AppClock.toInstant(AppClock.now())),
    });
  }

  Future<void> delete(String id) => _col.doc(id).delete();

  /// Las más recientes primero. 500 alcanzan para meses de operación; la
  /// búsqueda se hace en el cliente.
  Stream<List<Remission>> watchRecent({int limit = 500}) {
    return _col
        .orderBy('date', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(Remission.fromSnapshot).toList());
  }

  Stream<Remission?> watchById(String id) {
    return _col
        .doc(id)
        .snapshots()
        .map((snap) => snap.exists ? Remission.fromSnapshot(snap) : null);
  }
}

final remissionsRepositoryProvider = Provider<RemissionsRepository>((ref) {
  return RemissionsRepository(FirebaseFirestore.instance);
});

final remissionsProvider = StreamProvider.autoDispose<List<Remission>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(remissionsRepositoryProvider).watchRecent();
});

final remissionByIdProvider =
    StreamProvider.family.autoDispose<Remission?, String>((ref, id) {
  ref.watch(authStateProvider);
  return ref.watch(remissionsRepositoryProvider).watchById(id);
});
