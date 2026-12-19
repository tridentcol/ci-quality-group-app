import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../expenses/domain/expense.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/payment.dart';
import '../../sales/domain/sale.dart';
import '../domain/cash_shift.dart';
import '../domain/day_summary.dart';
import 'day_summary_pdf.dart';

/// Arma el resumen del día de un cierre y su informe en PDF.
///
/// Corre en el cliente, cuando se pide descargar el informe. El cierre es
/// inmutable, así que el PDF sale idéntico cada vez que se genera.
class CashSummaryService {
  CashSummaryService(this._firestore);

  final FirebaseFirestore _firestore;

  Timestamp _ts(DateTime d) => Timestamp.fromDate(AppClock.toInstant(d));

  /// Lee los datos del día y calcula el resumen. Los abonos son
  /// imprescindibles; si alguna otra sección no se puede leer (ej. falta de
  /// permiso), queda marcada como no disponible en vez de mostrar ceros.
  Future<DaySummary> build(CashShift shift) async {
    final closedAt = shift.closedAt;
    if (closedAt == null) {
      throw StateError('El cierre todavía no está cerrado.');
    }
    final day = DateTime.tryParse(shift.businessDate) ?? closedAt;
    final start = startOfDay(day);
    final end = endOfDay(day);

    final paymentsSnap = await _firestore
        .collectionGroup('payments')
        .where('registeredAt', isGreaterThan: _ts(shift.periodStart))
        .where('registeredAt', isLessThanOrEqualTo: _ts(closedAt))
        .get();
    final payments = paymentsSnap.docs.map(SalePayment.fromSnapshot).toList();
    // El abono vive en `sales/{saleId}/payments/{id}`: de ahí sale la venta.
    final saleIdByPayment = {
      for (final d in paymentsSnap.docs)
        if (d.reference.parent.parent != null)
          d.id: d.reference.parent.parent!.id,
    };

    final unavailable = <String>{};
    Future<List<T>> section<T>(
      String name,
      String collection,
      T Function(DocumentSnapshot<Map<String, dynamic>>) decode,
    ) async {
      try {
        final snap = await _firestore
            .collection(collection)
            .where('date', isGreaterThanOrEqualTo: _ts(start))
            .where('date', isLessThanOrEqualTo: _ts(end))
            .get();
        return snap.docs.map(decode).toList();
      } catch (_) {
        unavailable.add(name);
        return <T>[];
      }
    }

    final sales = await section<Sale>(
      'sales',
      FirestorePaths.sales,
      Sale.fromSnapshot,
    );
    final expenses = await section<Expense>(
      'expenses',
      FirestorePaths.expenses,
      Expense.fromSnapshot,
    );
    final material = await section<MaterialEntry>(
      'material',
      FirestorePaths.materialEntries,
      MaterialEntry.fromSnapshot,
    );

    // Ventas de otros días que recibieron dinero en la ventana del cierre.
    final dayIds = {for (final s in sales) s.id};
    final otherSales = <String, Sale>{};
    final missing = {
      for (final id in saleIdByPayment.values)
        if (!dayIds.contains(id)) id,
    };
    await Future.wait([
      for (final id in missing)
        _firestore
            .collection(FirestorePaths.sales)
            .doc(id)
            .get()
            .then((snap) {
          if (snap.exists) otherSales[id] = Sale.fromSnapshot(snap);
        }).catchError((_) {}),
    ]);

    // Costos de compra: solo los lee la gerencia. Sin permiso, el resultado
    // del día queda como "No disponible" en vez de calcularse sin costos.
    Map<String, num>? costs;
    final ingresoIds = [
      for (final m in material)
        if (m.type == MaterialMovementType.ingreso) m.id,
    ];
    if (ingresoIds.isEmpty) {
      costs = <String, num>{};
    } else {
      try {
        final snap = await _firestore
            .collection(FirestorePaths.materialCosts)
            .get();
        costs = {
          for (final d in snap.docs)
            if (ingresoIds.contains(d.id))
              d.id: (d.data()['totalCost'] as num?) ?? 0,
        };
      } catch (_) {
        costs = null;
      }
    }

    return DaySummary.compute(
      shift: shift,
      sales: sales,
      payments: payments,
      saleIdByPayment: saleIdByPayment,
      otherSales: otherSales,
      expenses: expenses,
      material: material,
      costs: costs,
      unavailable: unavailable,
    );
  }

  /// Informe en PDF del cierre [shift].
  Future<Uint8List> buildPdf(CashShift shift) async {
    final summary = await build(shift);
    return DaySummaryPdf.build(summary, generatedAt: AppClock.now());
  }

  static String filenameFor(CashShift shift) =>
      'Cierre_de_caja_${shift.businessDate}.pdf';
}

final cashSummaryServiceProvider = Provider<CashSummaryService>((ref) {
  return CashSummaryService(FirebaseFirestore.instance);
});
