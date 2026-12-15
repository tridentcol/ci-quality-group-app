import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/material_cost.dart';

/// Acceso a `material_costs` (costo de compra por ingreso). Lectura y
/// edición solo para admin; cualquier usuario que opera material puede
/// crear el costo al registrar un ingreso (ver `firestore.rules`).
class MaterialCostsRepository {
  MaterialCostsRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestorePaths.materialCosts);

  DocumentReference<Map<String, dynamic>> refFor(String entryId) =>
      _col.doc(entryId);

  /// Crea o reemplaza el costo del ingreso [entryId]. Solo admin puede
  /// reemplazar uno existente.
  Future<void> setCost({
    required String entryId,
    required num totalCost,
    required String uid,
    required String name,
  }) async {
    final now = AppClock.now();
    final existing = await _col.doc(entryId).get();
    if (existing.exists) {
      await _col.doc(entryId).update({
        'totalCost': totalCost,
        'updatedAt': Timestamp.fromDate(AppClock.toInstant(now)),
      });
      return;
    }
    await _col.doc(entryId).set(
          MaterialCost(
            entryId: entryId,
            totalCost: totalCost,
            createdBy: uid,
            createdByName: name,
            createdAt: now,
          ).toMap(),
        );
  }

  Future<void> deleteCost(String entryId) => _col.doc(entryId).delete();

  Stream<List<MaterialCost>> watchAll() => _col
      .snapshots()
      .map((snap) => snap.docs.map(MaterialCost.fromSnapshot).toList());

  Stream<MaterialCost?> watch(String entryId) => _col
      .doc(entryId)
      .snapshots()
      .map((s) => s.exists ? MaterialCost.fromSnapshot(s) : null);
}

final materialCostsRepositoryProvider =
    Provider<MaterialCostsRepository>((ref) {
  return MaterialCostsRepository(FirebaseFirestore.instance);
});

/// Todos los costos, indexados por id de ingreso. Solo admin puede
/// leerlos: para el resto el stream falla con permission-denied.
final materialCostsByEntryProvider =
    StreamProvider.autoDispose<Map<String, MaterialCost>>((ref) {
  ref.watch(authStateProvider);
  return ref
      .watch(materialCostsRepositoryProvider)
      .watchAll()
      .map((list) => {for (final c in list) c.entryId: c});
});

final materialCostProvider =
    StreamProvider.family.autoDispose<MaterialCost?, String>((ref, entryId) {
  ref.watch(authStateProvider);
  return ref.watch(materialCostsRepositoryProvider).watch(entryId);
});
