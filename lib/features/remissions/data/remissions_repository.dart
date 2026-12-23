import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/remission.dart';

/// Acceso a la colección `remissions`. El consecutivo `REM-XXX` sale de un
/// contador atómico, igual que ventas y movimientos de material.
class RemissionsRepository {
  RemissionsRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestorePaths.remissions);

  DocumentReference<Map<String, dynamic>> get _counterRef => _firestore
      .collection(FirestorePaths.counters)
      .doc(FirestorePaths.remissionsCounter);

  static String formatConsecutive(int n) =>
      'REM-${n.toString().padLeft(3, '0')}';

  Future<Remission> create({
    required DateTime date,
    required String originCompany,
    required String originCity,
    required String recipient,
    required String destinationCity,
    required String goods,
    required String driverName,
    required String driverIdNumber,
    required String driverPhone,
    required String plate,
    required String createdBy,
    required String createdByName,
  }) {
    final ref = _col.doc();
    return _firestore.runTransaction<Remission>((txn) async {
      final snap = await txn.get(_counterRef);
      final next = ((snap.data()?['value'] as num?)?.toInt() ?? 0) + 1;
      final remission = Remission(
        id: ref.id,
        consecutive: formatConsecutive(next),
        date: date,
        originCompany: originCompany,
        originCity: originCity,
        recipient: recipient,
        destinationCity: destinationCity,
        goods: goods,
        driverName: driverName,
        driverIdNumber: driverIdNumber,
        driverPhone: driverPhone,
        plate: plate,
        createdBy: createdBy,
        createdByName: createdByName,
        createdAt: AppClock.now(),
      );
      txn.set(_counterRef, {'value': next}, SetOptions(merge: true));
      txn.set(ref, remission.toMap());
      return remission;
    });
  }

  Future<void> update(
    String id, {
    required DateTime date,
    required String originCompany,
    required String originCity,
    required String recipient,
    required String destinationCity,
    required String goods,
    required String driverName,
    required String driverIdNumber,
    required String driverPhone,
    required String plate,
  }) {
    return _col.doc(id).update({
      'date': Timestamp.fromDate(AppClock.toInstant(date)),
      'originCompany': originCompany,
      'originCity': originCity,
      'recipient': recipient,
      'destinationCity': destinationCity,
      'goods': goods,
      'driverName': driverName,
      'driverIdNumber': driverIdNumber,
      'driverPhone': driverPhone,
      'plate': plate,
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
