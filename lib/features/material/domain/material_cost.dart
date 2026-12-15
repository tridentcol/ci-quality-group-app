import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/clock.dart';

/// Costo de compra de un ingreso de material. Vive en `material_costs/{id}`
/// con el mismo id del `MaterialEntry`, aparte del movimiento: el costo es
/// información sensible (de él sale la utilidad) y solo el admin puede
/// leerlo, mientras que quien registra el ingreso solo puede crearlo.
class MaterialCost {
  const MaterialCost({
    required this.entryId,
    required this.totalCost,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.updatedAt,
  });

  /// Id del `material_entries` al que corresponde (es también el id del doc).
  final String entryId;

  /// Valor total pagado por el ingreso, en COP.
  final num totalCost;

  final String createdBy;
  final String createdByName;
  final DateTime createdAt;
  final DateTime? updatedAt;

  Map<String, dynamic> toMap() => {
        'totalCost': totalCost,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(AppClock.toInstant(createdAt)),
        'updatedAt': updatedAt == null
            ? null
            : Timestamp.fromDate(AppClock.toInstant(updatedAt!)),
      };

  factory MaterialCost.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    final data = snap.data()!;
    return MaterialCost(
      entryId: snap.id,
      totalCost: (data['totalCost'] as num?) ?? 0,
      createdBy: (data['createdBy'] as String?) ?? '',
      createdByName: (data['createdByName'] as String?) ?? '',
      createdAt:
          AppClock.fromInstant((data['createdAt'] as Timestamp).toDate()),
      updatedAt: data['updatedAt'] == null
          ? null
          : AppClock.fromInstant((data['updatedAt'] as Timestamp).toDate()),
    );
  }
}
