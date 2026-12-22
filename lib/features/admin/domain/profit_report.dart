import '../../expenses/domain/expense.dart';
import '../../material/domain/material_cost.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/sale.dart';

/// Utilidad de un periodo: lo que entra menos lo que sale, en general.
///
/// - **Ingresos**: las ventas procesadas del rango (las canceladas y las
///   solicitudes aún sin procesar no cuentan).
/// - **Costos**: las compras de material del rango (el valor cargado a cada
///   ingreso), los gastos de bodega, los pagos y las pérdidas de cartera.
///
/// Un costo no se asocia a una venta ni a un material: son sumas generales de
/// plata que entra y plata que sale. Las comisiones no restan: hoy solo se
/// guarda a quién corresponden, no el valor.
class ProfitReport {
  const ProfitReport({
    required this.revenue,
    required this.salesCount,
    required this.purchasesTotal,
    required this.purchasesCount,
    required this.purchasesWithoutValue,
    required this.expensesTotal,
    required this.paymentsTotal,
    required this.lossAmount,
  });

  final num revenue;
  final int salesCount;

  /// Compras de material del rango (ingresos con su valor cargado).
  final num purchasesTotal;
  final int purchasesCount;

  /// Ingresos de material del rango a los que todavía no se les cargó valor.
  final int purchasesWithoutValue;
  final num expensesTotal;

  /// Pagos (otra salida de plata, aparte de los gastos de bodega).
  final num paymentsTotal;

  /// Saldo de ventas marcado como pérdida de cartera.
  final num lossAmount;

  num get costsTotal =>
      purchasesTotal + expensesTotal + paymentsTotal + lossAmount;
  num get netProfit => revenue - costsTotal;

  /// Utilidad sobre ventas (0–1), o null si no hubo ventas.
  num? get margin => revenue > 0 ? netProfit / revenue : null;

  static ProfitReport compute({
    required Iterable<Sale> sales,
    required Iterable<Expense> expenses,
    required Iterable<MaterialEntry> entries,
    required Map<String, MaterialCost> costs,
  }) {
    final processed =
        sales.where((s) => s.state == SaleState.procesada).toList();
    num purchases = 0;
    var purchased = 0;
    var withoutValue = 0;
    for (final e in entries) {
      if (e.type != MaterialMovementType.ingreso) continue;
      final cost = costs[e.id];
      if (cost == null) {
        withoutValue++;
      } else {
        purchases += cost.totalCost;
        purchased++;
      }
    }
    num sumKind(ExpenseKind k) => expenses
        .where((e) => e.kind == k)
        .fold<num>(0, (a, e) => a + e.amount);
    return ProfitReport(
      revenue: processed.fold<num>(0, (a, s) => a + s.totalValue),
      salesCount: processed.length,
      purchasesTotal: purchases,
      purchasesCount: purchased,
      purchasesWithoutValue: withoutValue,
      expensesTotal: sumKind(ExpenseKind.expense),
      paymentsTotal: sumKind(ExpenseKind.payment),
      lossAmount: processed.fold<num>(0, (a, s) => a + s.lossAmount),
    );
  }
}
