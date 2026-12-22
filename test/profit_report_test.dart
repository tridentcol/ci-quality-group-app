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
  test('utilidad = ventas − compras − gastos − pagos − pérdidas, en general',
      () {
    final r = ProfitReport.compute(
      sales: [
        _sale('s1', 'Cliente', [_item('LAMINA', 200, 3000)]), // 600.000
        _sale('s2', 'Otro', [_item('CHATARRA', 100, 1000)], lossAmount: 20000),
        _sale('s3', 'Nada', [_item('LAMINA', 10, 3000)],
            state: SaleState.cancelada,),
      ],
      expenses: [
        _expense(50000),
        _expense(300000, kind: ExpenseKind.payment),
      ],
      entries: [
        _entry('i1', MaterialMovementType.ingreso, 'LAMINA', 100),
        _entry('i2', MaterialMovementType.ingreso, 'CHATARRA', 50),
      ],
      costs: {'i1': _cost('i1', 100000), 'i2': _cost('i2', 150000)},
    );
    expect(r.revenue, 700000); // las canceladas no cuentan
    expect(r.salesCount, 2);
    expect(r.purchasesTotal, 250000);
    expect(r.expensesTotal, 50000);
    expect(r.paymentsTotal, 300000);
    expect(r.lossAmount, 20000);
    expect(r.costsTotal, 620000);
    expect(r.netProfit, 80000);
    expect(r.margin! > 0.11 && r.margin! < 0.12, true);
  });

  test(
      'no se asocia un costo a cada venta: sin costos cargados no hay negativo falso',
      () {
    final r = ProfitReport.compute(
      sales: [
        _sale('s1', 'Cliente', [_item('LAMINA', 100, 3000)]),
      ],
      expenses: [_expense(50000)],
      entries: [_entry('i1', MaterialMovementType.ingreso, 'LAMINA', 100)],
      costs: const {},
    );
    // 300.000 de ventas − 50.000 de gastos; el ingreso sin valor se avisa.
    expect(r.netProfit, 250000);
    expect(r.purchasesTotal, 0);
    expect(r.purchasesWithoutValue, 1);
  });

  test('las salidas de material no son compras', () {
    final r = ProfitReport.compute(
      sales: const [],
      expenses: const [],
      entries: [_entry('o1', MaterialMovementType.salida, 'LAMINA', 100)],
      costs: {'o1': _cost('o1', 999)},
    );
    expect(r.purchasesTotal, 0);
    expect(r.purchasesWithoutValue, 0);
  });

  test('sin ventas no hay margen', () {
    final r = ProfitReport.compute(
      sales: const [],
      expenses: [_expense(1000)],
      entries: const [],
      costs: const {},
    );
    expect(r.margin, isNull);
    expect(r.netProfit, -1000);
  });
}
