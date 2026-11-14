import 'package:ci_quality_group/features/cashier/domain/day_summary.dart';
import 'package:ci_quality_group/features/material/domain/material_entry.dart';
import 'package:ci_quality_group/features/sales/domain/sale.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/day_summary_fixture.dart';

void main() {
  group('DaySummary.compute', () {
    test('lo vendido no cuenta las ventas canceladas', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: [
          fixtureSale('1', 1000000),
          fixtureSale('2', 500000, state: SaleState.generada),
          fixtureSale('3', 999999, state: SaleState.cancelada),
        ],
        payments: const [],
        expenses: const [],
        material: const [],
      );
      expect(s.salesCount, 2);
      expect(s.salesTotal, 1500000);
      expect(s.canceledCount, 1);
    });

    test('separa efectivo y transferencia, e infiere en abonos viejos', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: [
          // Abono viejo: sin cashAmount/transferAmount, se infiere del método.
          fixturePayment('a', amount: 300000, payer: 'Ana'),
          fixturePayment(
            'b',
            amount: 200000,
            method: 'Transferencia',
            payer: 'Ana',
            destination: 'Bancolombia',
          ),
          fixturePayment(
            'c',
            amount: 500000,
            method: 'Mixto',
            cash: 100000,
            transfer: 400000,
            payer: 'Luis',
            destination: 'Nequi',
          ),
          fixturePayment('d', amount: 50000),
        ],
        expenses: const [],
        material: const [],
      );
      expect(s.cashReceived, 450000);
      expect(s.transferReceived, 600000);
      expect(s.totalReceived, 1050000);
      expect(s.paymentsCount, 4);
    });

    test('agrupa por quien recibió y ordena de mayor a menor', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: [
          fixturePayment('a', amount: 100000, payer: 'Ana'),
          fixturePayment('b', amount: 400000, payer: 'Luis'),
          fixturePayment('c', amount: 50000, payer: ' Ana '),
          fixturePayment('d', amount: 20000, payer: '  '),
        ],
        expenses: const [],
        material: const [],
      );
      expect(s.byReceiver.map((r) => r.name).toList(), [
        'Luis',
        'Ana',
        DaySummary.unnamedReceiver,
      ]);
      expect(s.byReceiver[1].cash, 150000);
      expect(s.byReceiver.last.total, 20000);
    });

    test('los destinos solo cuentan transferencias', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: [
          fixturePayment('a', amount: 100000, destination: 'Bancolombia'),
          fixturePayment(
            'b',
            amount: 300000,
            method: 'Transferencia',
            destination: 'Nequi',
          ),
          fixturePayment('c', amount: 80000, method: 'Transferencia'),
        ],
        expenses: const [],
        material: const [],
      );
      expect(s.byDestination.map((d) => d.name).toList(), [
        'Nequi',
        DaySummary.unnamedDestination,
      ]);
      expect(s.byDestination.first.transfer, 300000);
    });

    test('suma los gastos, por quién pagó y deja los más grandes primero', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: const [],
        expenses: [
          fixtureExpense('1', 'Gasolina', 120000, 'Caja'),
          fixtureExpense('2', 'Almuerzos', 80000, 'Juan'),
          fixtureExpense('3', 'Soldadura', 300000, 'Caja'),
        ],
        material: const [],
      );
      expect(s.expensesTotal, 500000);
      expect(s.expensesCount, 3);
      expect(s.expensesByPayer.first.name, 'Caja');
      expect(s.expensesByPayer.first.amount, 420000);
      expect(s.topExpenses.map((e) => e.description).toList(), [
        'Soldadura',
        'Gasolina',
        'Almuerzos',
      ]);
    });

    test('separa ingresos y salidas de material sin mezclar unidades', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: const [],
        expenses: const [],
        material: [
          fixtureMaterial('i1', MaterialMovementType.ingreso, 'LÁMINA', 1000),
          fixtureMaterial('i2', MaterialMovementType.ingreso, 'CHATARRA', 500),
          fixtureMaterial(
            'i3',
            MaterialMovementType.ingreso,
            'CHATARRA',
            2,
            unit: 'Toneladas',
          ),
          fixtureMaterial('o1', MaterialMovementType.salida, 'LÁMINA', 800),
        ],
      );
      expect(s.materialIn.count, 3);
      expect(s.materialIn.quantityByUnit, {'Kilogramos': 1500, 'Toneladas': 2});
      expect(s.materialIn.topMaterials.first.label, 'LÁMINA');
      expect(s.materialOut.count, 1);
      expect(s.materialOut.quantityByUnit, {'Kilogramos': 800});
    });

    test('un día sin movimientos da un resumen vacío, no errores', () {
      final s = DaySummary.compute(
        shift: fixtureShift(),
        sales: const [],
        payments: const [],
        expenses: const [],
        material: const [],
        unavailable: const {'material'},
      );
      expect(s.salesTotal, 0);
      expect(s.totalReceived, 0);
      expect(s.byReceiver, isEmpty);
      expect(s.materialIn.count, 0);
      expect(s.unavailable, {'material'});
    });
  });
}
