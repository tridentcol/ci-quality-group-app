import 'package:flutter_test/flutter_test.dart';

import 'package:ci_quality_group/features/admin/domain/profit_report.dart';
import 'package:ci_quality_group/features/expenses/domain/expense.dart';
import 'package:ci_quality_group/features/material/domain/material_cost.dart';
import 'package:ci_quality_group/features/material/domain/material_entry.dart';
import 'package:ci_quality_group/features/sales/domain/sale.dart';

MaterialEntry _entry(
  String id,
  MaterialMovementType type,
  String material,
  num qty, {
  String? variant,
}) =>
    MaterialEntry(
      id: id,
      consecutive: id,
      type: type,
      date: DateTime(2026, 11, 1),
      material: material,
      materialVariant: variant,
      quantity: qty,
      unit: 'Kilogramos',
      materialPhotoUrl: 'x',
      createdBy: 'u',
      createdByName: 'U',
      createdAt: DateTime(2026, 11, 1),
    );

MaterialCost _cost(String id, num total) => MaterialCost(
      entryId: id,
      totalCost: total,
      createdBy: 'u',
      createdByName: 'U',
      createdAt: DateTime(2026, 11, 1),
    );

Sale _sale(
  String id,
  String client,
  List<SaleItem> items, {
  SaleState state = SaleState.procesada,
  num lossAmount = 0,
}) =>
    Sale(
      id: id,
      consecutive: id,
      date: DateTime(2026, 11, 5),
      documentType: 'Cédula',
      documentNumber: '1',
      providerName: client,
      items: items,
      totalValue: items.fold<num>(0, (a, i) => a + i.totalValue),
      paymentMethod: '',
      payerName: '',
      createdBy: 'u',
      createdByName: 'U',
      createdAt: DateTime(2026, 11, 5),
      state: state,
      lossAmount: lossAmount,
    );

SaleItem _item(String material, num qty, num price, {String? variant}) =>
    SaleItem(
      material: material,
      materialVariant: variant,
      unit: 'Kilogramos',
      quantity: qty,
      unitPrice: price,
    );

Expense _expense(num amount, {ExpenseKind kind = ExpenseKind.expense}) =>
    Expense(
      kind: kind,
      id: 'e',
      date: DateTime(2026, 11, 5),
      description: 'x',
      amount: amount,
      paidBy: 'p',
      createdBy: 'u',
      createdByName: 'U',
      createdAt: DateTime(2026, 11, 5),
    );

void main() {
  test('los pagos se informan aparte de los gastos y también restan', () {
    final r = ProfitReport.compute(
      sales: const [],
      expenses: [
        _expense(50000),
        _expense(300000, kind: ExpenseKind.payment),
      ],
      allEntries: const [],
      costs: const {},
    );
    expect(r.expensesTotal, 50000);
    expect(r.paymentsTotal, 300000);
    expect(r.netProfit, -350000);
  });

  test('costo promedio ponderado y utilidad bruta/neta', () {
    final entries = [
      _entry('i1', MaterialMovementType.ingreso, 'LAMINA', 100),
      _entry('i2', MaterialMovementType.ingreso, 'LAMINA', 300),
    ];
    // (100*1000 + 300*2000) / 400 = 1750 por kg.
    final costs = {'i1': _cost('i1', 100000), 'i2': _cost('i2', 600000)};
    final sale = _sale('s1', 'Cliente', [_item('LAMINA', 200, 3000)]);

    final r = ProfitReport.compute(
      sales: [sale],
      expenses: [_expense(50000)],
      allEntries: entries,
      costs: costs,
    );

    expect(r.revenue, 600000);
    expect(r.cogs, 350000); // 200 * 1750
    expect(r.grossProfit, 250000);
    expect(r.netProfit, 200000); // - 50000 de gastos
    expect(r.coverage, 1);
  });

  test('lo vendido sin costo cargado no infla la utilidad', () {
    final entries = [_entry('i1', MaterialMovementType.ingreso, 'LAMINA', 100)];
    final costs = {'i1': _cost('i1', 100000)}; // 1000 por kg
    final sale = _sale('s1', 'Cliente', [
      _item('LAMINA', 100, 2000),
      _item('CHATARRA', 50, 1500), // sin costo
    ]);

    final r = ProfitReport.compute(
      sales: [sale],
      expenses: const [],
      allEntries: entries,
      costs: costs,
    );

    expect(r.revenue, 275000);
    expect(r.coveredRevenue, 200000);
    expect(r.uncoveredRevenue, 75000);
    expect(r.grossProfit, 100000);
    expect(r.coverage, closeTo(200000 / 275000, 1e-9));
  });

  test('solo cuentan las ventas procesadas', () {
    final entries = [_entry('i1', MaterialMovementType.ingreso, 'LAMINA', 10)];
    final costs = {'i1': _cost('i1', 10000)};
    final r = ProfitReport.compute(
      sales: [
        _sale('a', 'C', [_item('LAMINA', 10, 2000)]),
        _sale('b', 'C', [_item('LAMINA', 10, 2000)], state: SaleState.generada),
        _sale('c', 'C', [_item('LAMINA', 10, 2000)],
            state: SaleState.cancelada,),
      ],
      expenses: const [],
      allEntries: entries,
      costs: costs,
    );
    expect(r.revenue, 20000);
  });

  test('existencias: ingresos menos salidas por material', () {
    final r = ProfitReport.compute(
      sales: const [],
      expenses: const [],
      allEntries: [
        _entry('i1', MaterialMovementType.ingreso, 'LAMINA', 500),
        _entry('o1', MaterialMovementType.salida, 'LAMINA', 120),
      ],
      costs: const {},
    );
    expect(r.stock.single.balance, 380);
  });

  test('pérdidas de cartera restan de la utilidad neta', () {
    final entries = [_entry('i1', MaterialMovementType.ingreso, 'LAMINA', 10)];
    final costs = {'i1': _cost('i1', 10000)};
    final r = ProfitReport.compute(
      sales: [
        _sale('a', 'C', [_item('LAMINA', 10, 2000)], lossAmount: 5000),
      ],
      expenses: const [],
      allEntries: entries,
      costs: costs,
    );
    expect(r.grossProfit, 10000);
    expect(r.netProfit, 5000);
  });
}
