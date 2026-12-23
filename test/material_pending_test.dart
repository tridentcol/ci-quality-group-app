import 'package:ci_quality_group/features/material/data/material_metrics.dart';
import 'package:ci_quality_group/features/material/domain/material_entry.dart';
import 'package:flutter_test/flutter_test.dart';

MaterialEntry _salida(String id, num qty, {bool pending = false}) =>
    MaterialEntry(
      id: id,
      consecutive: 'SAL-$id',
      type: MaterialMovementType.salida,
      date: DateTime(2026, 12, 23),
      material: 'LAMINA',
      quantity: qty,
      unit: 'Kilogramos',
      clientName: 'Nelson',
      materialPhotoUrl: pending ? '' : 'https://x/y.jpg',
      createdBy: 'u',
      createdByName: 'Hugo',
      createdAt: DateTime(2026, 12, 23),
      pendingDelivery: pending,
    );

void main() {
  test('una salida pendiente no cuenta en los totales', () {
    final m = MaterialMetrics.compute([
      _salida('1', 100),
      _salida('2', 900, pending: true),
    ]);
    expect(m.entryCount, 1);
    expect(m.quantityByUnit['Kilogramos'], 100);
  });

  test('si todo está pendiente, el resumen queda vacío', () {
    final m = MaterialMetrics.compute([_salida('1', 50, pending: true)]);
    expect(m.entryCount, 0);
    expect(m.quantityByUnit, isEmpty);
  });
}
