import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../sales/domain/payment.dart';
import '../domain/cash_day_count.dart';
import '../domain/cash_shift.dart';

/// Lo que el sistema espera tener de un día, sacado de los abonos recibidos.
/// La base de cada día es cero, así que el efectivo esperado es solo lo
/// cobrado en efectivo.
class CashShiftExpectation {
  const CashShiftExpectation({
    required this.expectedCash,
    required this.expectedTransfer,
    required this.paymentsCount,
    this.otherCash = 0,
    this.otherTransfer = 0,
  });

  final num expectedCash;
  final num expectedTransfer;
  final int paymentsCount;

  /// Parte que viene de abonos a deudas o a ventas de otros días (no de las
  /// ventas de ese día).
  final num otherCash;
  final num otherTransfer;

  num get todayCash => expectedCash - otherCash;
  num get todayTransfer => expectedTransfer - otherTransfer;
}

/// Acceso a la caja. Cada día es un informe que se arma solo, sin abrir ni
/// cerrar nada: lo que se cobró, se gastó y se pagó ese día calendario
/// (hora de Colombia). Lo único que se guarda es el conteo opcional de un día
/// (`cash_days/{YYYY-MM-DD}`). Los turnos antiguos (`cash_shifts`) se siguen
/// leyendo para el historial.
class CashShiftRepository {
  CashShiftRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _shiftsCol =>
      _firestore.collection(FirestorePaths.cashShifts);

  CollectionReference<Map<String, dynamic>> get _daysCol =>
      _firestore.collection(FirestorePaths.cashDays);

  /// Turnos antiguos ya cerrados, más recientes primero. Filtramos por
  /// `status` en memoria para no requerir un índice compuesto.
  Stream<List<CashShift>> watchClosedShifts({int limit = 150}) {
    return _shiftsCol
        .orderBy('businessDate', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(CashShift.fromSnapshot)
              .where((s) => s.status == CashShiftStatus.closed)
              .toList(),
        );
  }

  /// Conteo de un día, en vivo. `null` si ese día no se contó.
  Stream<CashDayCount?> watchCount(String businessDate) {
    return _daysCol.doc(businessDate).snapshots().map(
          (snap) => snap.exists && snap.data() != null
              ? CashDayCount.fromSnapshot(snap)
              : null,
        );
  }

  Future<CashDayCount?> getCount(String businessDate) async {
    final snap = await _daysCol.doc(businessDate).get();
    return snap.exists && snap.data() != null
        ? CashDayCount.fromSnapshot(snap)
        : null;
  }

  /// Conteos entre dos fechas `YYYY-MM-DD` (ambas incluidas).
  Future<List<CashDayCount>> countsBetween(String from, String to) async {
    final snap = await _daysCol
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: from)
        .where(FieldPath.documentId, isLessThanOrEqualTo: to)
        .get();
    return snap.docs.map(CashDayCount.fromSnapshot).toList();
  }

  /// Hasta cuándo llega el informe de [day]: ahora si es hoy, o el final de ese
  /// día si ya pasó.
  static DateTime untilFor(DateTime day) {
    final now = AppClock.now();
    final end = endOfDay(day);
    return end.isAfter(now) ? now : end;
  }

  /// Suma el efectivo y la transferencia de los abonos recibidos en [day].
  ///
  /// Mismo criterio de método que `SalesMetrics.compute` para no divergir: si
  /// el abono no trae `cashAmount`/`transferAmount` (abonos viejos), se infiere
  /// por `paymentMethod`. Lo cobrado de ventas que no son de ese día se
  /// informa aparte (`other*`).
  Future<CashShiftExpectation> expectationForDay(DateTime day) async {
    final from = startOfDay(day).subtract(const Duration(milliseconds: 1));
    final until = untilFor(day);
    final snap = await _firestore
        .collectionGroup('payments')
        .where(
          'registeredAt',
          isGreaterThan: Timestamp.fromDate(AppClock.toInstant(from)),
        )
        .where(
          'registeredAt',
          isLessThanOrEqualTo: Timestamp.fromDate(AppClock.toInstant(until)),
        )
        .get();

    Set<String>? dayIds;
    try {
      final sales = await _firestore
          .collection(FirestorePaths.sales)
          .where(
            'date',
            isGreaterThanOrEqualTo:
                Timestamp.fromDate(AppClock.toInstant(startOfDay(day))),
          )
          .where(
            'date',
            isLessThanOrEqualTo:
                Timestamp.fromDate(AppClock.toInstant(endOfDay(day))),
          )
          .get();
      dayIds = {for (final d in sales.docs) d.id};
    } catch (_) {
      dayIds = null;
    }

    num cash = 0;
    num transfer = 0;
    num otherCash = 0;
    num otherTransfer = 0;
    for (final doc in snap.docs) {
      final p = SalePayment.fromSnapshot(doc);
      final method = p.paymentMethod.toLowerCase();
      final pCash = p.cashAmount ?? (method == 'efectivo' ? p.amount : 0);
      final pTransfer =
          p.transferAmount ?? (method == 'transferencia' ? p.amount : 0);
      cash += pCash;
      transfer += pTransfer;
      final saleId = doc.reference.parent.parent?.id;
      if (dayIds != null && (saleId == null || !dayIds.contains(saleId))) {
        otherCash += pCash;
        otherTransfer += pTransfer;
      }
    }
    return CashShiftExpectation(
      expectedCash: cash,
      expectedTransfer: transfer,
      paymentsCount: snap.docs.length,
      otherCash: otherCash,
      otherTransfer: otherTransfer,
    );
  }

  /// Guarda el conteo de [day] (opcional, se puede repetir: queda el último).
  /// El esperado se recalcula aquí, justo antes de guardar. Exige razón por
  /// cada método que no cuadre.
  Future<CashDayCount> saveCount({
    required AppUser actor,
    required DateTime day,
    required num countedCash,
    required num confirmedTransfer,
    String? cashReason,
    String? transferReason,
    num? withdrawalAmount,
    String? note,
  }) async {
    if (startOfDay(day).isAfter(AppClock.now())) {
      throw ArgumentError('No se puede contar un día que aún no llega.');
    }
    final expected = await expectationForDay(day);
    final cashDiscrepancy = countedCash - expected.expectedCash;
    final transferDiscrepancy = confirmedTransfer - expected.expectedTransfer;

    final cleanedCashReason = cashReason?.trim();
    final cleanedTransferReason = transferReason?.trim();
    if (cashDiscrepancy != 0 &&
        (cleanedCashReason == null || cleanedCashReason.isEmpty)) {
      throw ArgumentError(
        'El efectivo no cuadra: indica una razón para la diferencia.',
      );
    }
    if (transferDiscrepancy != 0 &&
        (cleanedTransferReason == null || cleanedTransferReason.isEmpty)) {
      throw ArgumentError(
        'Las transferencias no cuadran: indica una razón para la diferencia.',
      );
    }
    final withdrawal = withdrawalAmount ?? 0;
    if (withdrawal < 0) {
      throw ArgumentError('El retiro no puede ser negativo.');
    }
    if (withdrawal > countedCash) {
      throw ArgumentError(
        'El retiro no puede ser mayor al efectivo contado.',
      );
    }
    final cleanedNote = note?.trim();
    final label = CashShift.businessDateLabel(day);
    final count = CashDayCount(
      businessDate: label,
      countedCash: countedCash,
      expectedCash: expected.expectedCash,
      cashDiscrepancy: cashDiscrepancy,
      cashDiscrepancyReason:
          (cleanedCashReason?.isEmpty ?? true) ? null : cleanedCashReason,
      confirmedTransfer: confirmedTransfer,
      expectedTransfer: expected.expectedTransfer,
      transferDiscrepancy: transferDiscrepancy,
      transferDiscrepancyReason: (cleanedTransferReason?.isEmpty ?? true)
          ? null
          : cleanedTransferReason,
      withdrawalAmount: withdrawal > 0 ? withdrawal : null,
      remainingCash: countedCash - withdrawal,
      note: (cleanedNote?.isEmpty ?? true) ? null : cleanedNote,
      countedBy: actor.uid,
      countedByName: actor.fullName,
      countedAt: AppClock.now(),
    );
    await _daysCol.doc(label).set(count.toMap());
    return count;
  }
}

final cashShiftRepositoryProvider = Provider<CashShiftRepository>((ref) {
  return CashShiftRepository(FirebaseFirestore.instance);
});

/// Turnos antiguos cerrados a mano, para el historial.
final closedCashShiftsProvider =
    StreamProvider.autoDispose<List<CashShift>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(cashShiftRepositoryProvider).watchClosedShifts();
});

/// Conteo de un día (`YYYY-MM-DD`), en vivo.
final cashDayCountProvider = StreamProvider.autoDispose
    .family<CashDayCount?, String>((ref, businessDate) {
  ref.watch(authStateProvider);
  return ref.watch(cashShiftRepositoryProvider).watchCount(businessDate);
});
