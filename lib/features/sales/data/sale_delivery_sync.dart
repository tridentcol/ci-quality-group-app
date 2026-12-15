import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../material/domain/material_entry.dart';
import '../domain/sale.dart';

/// Lecturas previas de una sincronización venta → salidas de material.
/// Firestore exige que todas las lecturas de una transacción ocurran antes
/// de cualquier escritura, así que se cargan aparte con [SaleDeliverySync.load].
class DeliverySyncPlan {
  DeliverySyncPlan._(this._counter, this._existing);

  final DocumentSnapshot<Map<String, dynamic>> _counter;
  final List<DocumentSnapshot<Map<String, dynamic>>> _existing;
}

/// Mantiene las salidas de material (`material_entries` con `type: salida`)
/// que genera una venta cuando se entrega. Una salida por ítem, con id
/// `{saleId}_{índice}`: al ser determinístico, marcar de nuevo la entrega,
/// cambiar los ítems o quitar la entrega solo reescribe o borra esos docs,
/// sin consultas ni duplicados. Todo ocurre en la transacción de la venta.
class SaleDeliverySync {
  SaleDeliverySync(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _entries =>
      _firestore.collection(FirestorePaths.materialEntries);

  DocumentReference<Map<String, dynamic>> get _counterRef => _firestore
      .collection(FirestorePaths.counters)
      .doc(FirestorePaths.materialExitsCounter);

  static String entryId(String saleId, int index) => '${saleId}_$index';

  /// Todos los ids de salidas que una venta tiene hoy (para borrarlas).
  static List<String> entryIds(String saleId, int count) =>
      [for (var i = 0; i < count; i++) entryId(saleId, i)];

  Future<DeliverySyncPlan> load(
    Transaction txn, {
    required String saleId,
    required int existingCount,
  }) async {
    final counter = await txn.get(_counterRef);
    final existing = <DocumentSnapshot<Map<String, dynamic>>>[];
    for (var i = 0; i < existingCount; i++) {
      existing.add(await txn.get(_entries.doc(entryId(saleId, i))));
    }
    return DeliverySyncPlan._(counter, existing);
  }

  /// Escribe el estado final de las salidas y devuelve cuántas quedan.
  ///
  /// - `delivered == false`: borra todas las que existan.
  /// - `delivered == true`: crea (con consecutivo `SAL-XXX` nuevo) las que
  ///   falten, actualiza las existentes conservando su consecutivo y borra
  ///   las que sobren si la venta tiene menos ítems que antes.
  int apply(
    Transaction txn,
    DeliverySyncPlan plan, {
    required String saleId,
    required String saleConsecutive,
    required String clientName,
    required List<SaleItem> items,
    required bool delivered,
    required DateTime? deliveredAt,
    required List<String> photoUrls,
    required String actorUid,
    required String actorName,
  }) {
    if (!delivered) {
      for (final snap in plan._existing) {
        if (snap.exists) txn.delete(snap.reference);
      }
      return 0;
    }

    final now = AppClock.now();
    final at = deliveredAt ?? now;
    var counter = (plan._counter.data()?['value'] as num?)?.toInt() ?? 0;
    var counterChanged = false;

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final existing = i < plan._existing.length ? plan._existing[i] : null;
      final found = existing != null && existing.exists;
      final String consecutive;
      final String createdBy;
      final String createdByName;
      final DateTime createdAt;
      if (found) {
        final old = MaterialEntry.fromSnapshot(existing);
        consecutive = old.consecutive;
        createdBy = old.createdBy;
        createdByName = old.createdByName;
        createdAt = old.createdAt;
      } else {
        counter += 1;
        counterChanged = true;
        consecutive = 'SAL-${counter.toString().padLeft(3, '0')}';
        createdBy = actorUid;
        createdByName = actorName;
        createdAt = now;
      }
      final entry = MaterialEntry(
        id: entryId(saleId, i),
        consecutive: consecutive,
        type: MaterialMovementType.salida,
        date: at,
        material: item.material,
        materialVariant: item.materialVariant,
        quantity: item.quantity,
        unit: item.unit,
        clientName: clientName,
        originDescription: 'Venta $saleConsecutive',
        materialPhotoUrl: photoUrls.first,
        originPhotoUrl: photoUrls.length > 1 ? photoUrls[1] : null,
        notes: 'Generada por la venta $saleConsecutive',
        createdBy: createdBy,
        createdByName: createdByName,
        createdAt: createdAt,
        updatedAt: found ? now : null,
        saleId: saleId,
        saleConsecutive: saleConsecutive,
      );
      txn.set(_entries.doc(entry.id), entry.toMap());
    }

    // Salidas que sobran porque la venta ahora tiene menos ítems.
    for (var i = items.length; i < plan._existing.length; i++) {
      final snap = plan._existing[i];
      if (snap.exists) txn.delete(snap.reference);
    }

    if (counterChanged) {
      txn.set(_counterRef, {'value': counter}, SetOptions(merge: true));
    }
    return items.length;
  }
}
