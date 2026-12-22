import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/clock.dart';

/// Conteo de caja de un día, opcional: alguien cuenta el efectivo y confirma
/// las transferencias, y queda guardado en `cash_days/{YYYY-MM-DD}`.
///
/// El día en sí no se abre ni se cierra: su informe se arma solo con lo
/// registrado. Este documento solo guarda lo que una persona contó y lo que el
/// sistema esperaba en ese momento, para saber si faltó o sobró plata. Si se
/// vuelve a contar el mismo día, se reemplaza por el último conteo.
class CashDayCount {
  const CashDayCount({
    required this.businessDate,
    required this.countedCash,
    required this.expectedCash,
    required this.cashDiscrepancy,
    required this.confirmedTransfer,
    required this.expectedTransfer,
    required this.transferDiscrepancy,
    required this.countedBy,
    required this.countedByName,
    required this.countedAt,
    this.cashDiscrepancyReason,
    this.transferDiscrepancyReason,
    this.withdrawalAmount,
    this.remainingCash,
    this.note,
  });

  /// `YYYY-MM-DD`; también es el id del documento.
  final String businessDate;

  final num countedCash;

  /// Efectivo que el sistema esperaba cuando se contó.
  final num expectedCash;

  /// `countedCash - expectedCash`. Positivo = sobra; negativo = falta.
  final num cashDiscrepancy;
  final String? cashDiscrepancyReason;

  final num confirmedTransfer;
  final num expectedTransfer;
  final num transferDiscrepancy;
  final String? transferDiscrepancyReason;

  /// Retiro o consignación opcional.
  final num? withdrawalAmount;

  /// `countedCash - (withdrawalAmount ?? 0)`.
  final num? remainingCash;
  final String? note;

  final String countedBy;
  final String countedByName;
  final DateTime countedAt;

  bool get balances => cashDiscrepancy == 0 && transferDiscrepancy == 0;

  Map<String, dynamic> toMap() => {
        'businessDate': businessDate,
        'countedCash': countedCash,
        'expectedCash': expectedCash,
        'cashDiscrepancy': cashDiscrepancy,
        if (cashDiscrepancyReason != null)
          'cashDiscrepancyReason': cashDiscrepancyReason,
        'confirmedTransfer': confirmedTransfer,
        'expectedTransfer': expectedTransfer,
        'transferDiscrepancy': transferDiscrepancy,
        if (transferDiscrepancyReason != null)
          'transferDiscrepancyReason': transferDiscrepancyReason,
        if (withdrawalAmount != null) 'withdrawalAmount': withdrawalAmount,
        if (remainingCash != null) 'remainingCash': remainingCash,
        if (note != null) 'note': note,
        'countedBy': countedBy,
        'countedByName': countedByName,
        'countedAt': Timestamp.fromDate(AppClock.toInstant(countedAt)),
      };

  factory CashDayCount.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    final d = snap.data()!;
    final at = d['countedAt'];
    return CashDayCount(
      businessDate: (d['businessDate'] as String?) ?? snap.id,
      countedCash: (d['countedCash'] as num?) ?? 0,
      expectedCash: (d['expectedCash'] as num?) ?? 0,
      cashDiscrepancy: (d['cashDiscrepancy'] as num?) ?? 0,
      cashDiscrepancyReason: d['cashDiscrepancyReason'] as String?,
      confirmedTransfer: (d['confirmedTransfer'] as num?) ?? 0,
      expectedTransfer: (d['expectedTransfer'] as num?) ?? 0,
      transferDiscrepancy: (d['transferDiscrepancy'] as num?) ?? 0,
      transferDiscrepancyReason: d['transferDiscrepancyReason'] as String?,
      withdrawalAmount: d['withdrawalAmount'] as num?,
      remainingCash: d['remainingCash'] as num?,
      note: d['note'] as String?,
      countedBy: (d['countedBy'] as String?) ?? '',
      countedByName: (d['countedByName'] as String?) ?? '',
      countedAt:
          at is Timestamp ? AppClock.fromInstant(at.toDate()) : AppClock.now(),
    );
  }
}
