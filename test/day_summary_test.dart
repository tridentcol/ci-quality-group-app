import 'package:ci_quality_group/features/cashier/domain/day_summary.dart';
import 'package:ci_quality_group/features/expenses/domain/expense.dart';
import 'package:ci_quality_group/features/material/domain/material_entry.dart';
import 'package:ci_quality_group/features/sales/domain/payment.dart';
import 'package:ci_quality_group/features/sales/domain/sale.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/day_summary_fixture.dart';

DaySummary _compute({
  List<Sale> sales = const [],
  List<SalePayment> payments = const [],
  Map<String, String> saleIdByPayment = const {},
  Map<String, Sale> otherSales = const {},
  List<Expense> expenses = const [],
  List<MaterialEntry> material = const [],
  Map<String, num>? costs = const {},
  Set<String> unavailable = const {},
}) =>
    DaySummary.compute(
      shift: fixtureShift(),
      sales: sales,
      payments: payments,
      saleIdByPayment: saleIdByPayment,
      otherSales: otherSales,
      expenses: expenses,
      material: material,
      costs: costs,
      unavailable: unavailable,
    );

void main() {
  group('DaySummary.compute', () {
    test('solo cuentan las ventas del día con pago total o parcial', () {
      final s = _compute(
        sales: [
          fixtureSale('1', 1000000, paid: 1000000),
          fixtureSale('2', 500000, state: SaleState.generada, paid: 200000),
          fixtureSale('3', 300000, state: SaleState.generada),
          fixtureSale('4', 999999, state: SaleState.cancelada, paid: 999999),
        ],
      );
      expect(s.salesToday.map((l) => l.consecutive).toList(), [
        'CQG-1',
        'CQG-2',
      ]);
      expect(s.salesTotal, 1500000);
      expect(s.unpaidCount, 1);
      expect(s.unpaidTotal, 300000);
      expect(s.canceledCount, 1);
    });

    test('el dinero de ventas de otros días va aparte y no es vendido de hoy',
        () {
      final old = fixtureSale('9', 400000, date: DateTime(2026, 11, 1));
      final debt = fixtureSale(
        '8',
        600000,
        date: DateTime(2026, 10, 20),
        creditDue: DateTime(2026, 11, 10),
      );
      final today = fixtureSale('1', 500000, paid: 100000);
      final s = _compute(
        sales: [today],
        otherSales: {'9': old, '8': debt},
        payments: [
          fixturePayment('p1', amount: 100000),
          fixturePayment('p2', amount: 150000),
          fixturePayment('p3', amount: 250000, method: 'Transferencia'),
        ],
        saleIdByPayment: {'p1': '1', 'p2': '9', 'p3': '8'},
      );
      expect(s.salesTotal, 500000);
      expect(s.paidFromTodaySales, 100000);
      expect(s.otherPayments.length, 2);
      expect(s.otherPaymentsTotal, 400000);
      expect(
        s.otherPayments.map((p) => p.kind).toSet(),
        {OtherPaymentKind.previousSale, OtherPaymentKind.debt},
      );
      // Todo el dinero recibido sigue cuadrando con la caja.
      expect(s.totalReceived, 500000);
    });

    test('el resultado es vendido menos gastos menos compras de material', () {
      final s = _compute(
        sales: [fixtureSale('1', 1000000, paid: 1000000)],
        expenses: [fixtureExpense('e', 'Gasolina', 120000, 'Caja')],
        material: [
          fixtureMaterial('i1', MaterialMovementType.ingreso, 'LÁMINA', 100),
          fixtureMaterial('i2', MaterialMovementType.ingreso, 'CHATARRA', 50),
        ],
        costs: {'i1': 300000},
      );
      expect(s.purchasesTotal, 300000);
      expect(s.purchasesWithoutCost, 1);
      expect(s.result, 1000000 - 120000 - 300000);
    });

    test('sin permiso para ver costos no se inventa un resultado', () {
      final s = _compute(
        sales: [fixtureSale('1', 1000000, paid: 1000000)],
        costs: null,
      );
      expect(s.unavailable, contains('costs'));
      expect(s.result, isNull);
    });

    test('la actividad queda en orden de hora con quién lo hizo', () {
      final s = _compute(
        sales: [fixtureSale('1', 1000000, paid: 1000000)],
        payments: [fixturePayment('p1', amount: 1000000)],
        saleIdByPayment: {'p1': '1'},
        expenses: [fixtureExpense('e', 'Gasolina', 120000, 'Caja')],
      );
      final times = s.activity.map((e) => e.at).toList();
      expect([...times]..sort(), times);
      expect(s.activity.first.title, 'Se abrió la caja');
      expect(s.activity.last.title, 'Se cerró la caja');
      expect(s.activity.any((e) => e.actor == 'Vendedor'), isTrue);
    });

    test('separa efectivo y transferencia, e infiere en abonos viejos', () {
      final s = _compute(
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
      final s = _compute(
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
      final s = _compute(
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
      final s = _compute(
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

    test('los pagos van aparte de los gastos y también restan del resultado',
        () {
      final s = _compute(
        expenses: [
          fixtureExpense('1', 'Gasolina', 100000, 'Caja'),
          fixtureExpense(
            '2',
            'Nómina',
            300000,
            'Caja',
            kind: ExpenseKind.payment,
          ),
        ],
      );
      expect(s.expensesTotal, 100000);
      expect(s.expensesCount, 1);
      expect(s.payoutsTotal, 300000);
      expect(s.payoutsCount, 1);
      expect(s.topPayouts.single.description, 'Nómina');
      expect(s.result, -400000);
    });

    test('separa ingresos y salidas de material sin mezclar unidades', () {
      final s = _compute(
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
      final s = _compute(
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
