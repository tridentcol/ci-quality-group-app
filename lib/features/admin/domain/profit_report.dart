import '../../expenses/domain/expense.dart';
import '../../material/domain/material_cost.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/sale.dart';

/// Costo promedio ponderado por unidad de un material, a partir de los
/// ingresos que tienen costo cargado: `Σ costo / Σ cantidad`.
class AverageCosts {
  AverageCosts._(this._byVariant, this._byMaterial);

  final Map<String, ({num cost, num qty})> _byVariant;
  final Map<String, ({num cost, num qty})> _byMaterial;

  static String _variantKey(String material, String? variant, String unit) =>
      '$material|${variant ?? ''}|$unit';
  static String _materialKey(String material, String unit) => '$material|$unit';

  factory AverageCosts.from(
    Iterable<MaterialEntry> entries,
    Map<String, MaterialCost> costs,
  ) {
    final byVariant = <String, ({num cost, num qty})>{};
    final byMaterial = <String, ({num cost, num qty})>{};
    for (final e in entries) {
      if (e.type != MaterialMovementType.ingreso || e.quantity <= 0) continue;
      final cost = costs[e.id];
      if (cost == null) continue;
      void add(Map<String, ({num cost, num qty})> m, String k) {
        final prev = m[k];
        m[k] = (
          cost: (prev?.cost ?? 0) + cost.totalCost,
          qty: (prev?.qty ?? 0) + e.quantity,
        );
      }

      add(byMaterial, _materialKey(e.material, e.unit));
      if (e.materialVariant != null) {
        add(byVariant, _variantKey(e.material, e.materialVariant, e.unit));
      }
    }
    return AverageCosts._(byVariant, byMaterial);
  }

  /// Costo por unidad de un material (usa el del tipo si lo hay, si no el
  /// del material en general), o null si nunca se ha cargado costo.
  num? unitCost(String material, String? variant, String unit) {
    if (variant != null) {
      final v = _byVariant[_variantKey(material, variant, unit)];
      if (v != null && v.qty > 0) return v.cost / v.qty;
    }
    final m = _byMaterial[_materialKey(material, unit)];
    if (m != null && m.qty > 0) return m.cost / m.qty;
    return null;
  }
}

class MaterialProfitRow {
  const MaterialProfitRow({
    required this.label,
    required this.unit,
    required this.quantity,
    required this.revenue,
    required this.cost,
    required this.coveredRevenue,
    required this.hasCost,
  });

  final String label;
  final String unit;
  final num quantity;
  final num revenue;

  /// Costo de lo vendido (solo de lo que tiene costo cargado).
  final num cost;

  /// Ventas de este material que sí tienen costo para comparar.
  final num coveredRevenue;
  final bool hasCost;

  num get profit => coveredRevenue - cost;
  num? get margin => coveredRevenue > 0 ? profit / coveredRevenue : null;
}

class ClientProfitRow {
  const ClientProfitRow({
    required this.name,
    required this.revenue,
    required this.profit,
    required this.salesCount,
  });

  final String name;
  final num revenue;
  final num profit;
  final int salesCount;
}

class SaleProfitRow {
  const SaleProfitRow({
    required this.sale,
    required this.cost,
    required this.coveredRevenue,
  });

  final Sale sale;
  final num cost;
  final num coveredRevenue;

  bool get fullyCosted => coveredRevenue >= sale.totalValue;
  num get profit => coveredRevenue - cost;
}

class StockRow {
  const StockRow({
    required this.label,
    required this.unit,
    required this.inQty,
    required this.outQty,
    required this.unitCost,
  });

  final String label;
  final String unit;
  final num inQty;
  final num outQty;
  final num? unitCost;

  num get balance => inQty - outQty;
  num? get value => unitCost == null ? null : balance * unitCost!;
}

/// Utilidad de un periodo, calculada automáticamente a partir de lo que entra
/// (ingresos de material con su costo) y lo que sale (ventas entregadas).
///
/// - **Ventas**: las procesadas del rango (las canceladas y las solicitudes
///   aún sin procesar no cuentan).
/// - **Costo**: cantidad vendida × costo promedio ponderado del material.
///   Solo se calcula donde hay costo cargado; el resto se informa aparte
///   como `uncoveredRevenue` para no inflar la utilidad.
/// - **Gastos**: los gastos de bodega del rango, completos.
/// - **Pérdidas**: saldo de ventas marcado como pérdida de cartera.
/// Las comisiones no restan: hoy solo se guarda a quién corresponden, no el
/// valor.
class ProfitReport {
  ProfitReport._({
    required this.revenue,
    required this.coveredRevenue,
    required this.cogs,
    required this.lossAmount,
    required this.expensesTotal,
    required this.paymentsTotal,
    required this.byMaterial,
    required this.byClient,
    required this.bySale,
    required this.stock,
  });

  final num revenue;
  final num coveredRevenue;
  final num cogs;
  final num lossAmount;
  final num expensesTotal;

  /// Pagos (otra salida de plata, aparte de los gastos de bodega).
  final num paymentsTotal;
  final List<MaterialProfitRow> byMaterial;
  final List<ClientProfitRow> byClient;
  final List<SaleProfitRow> bySale;
  final List<StockRow> stock;

  num get uncoveredRevenue => revenue - coveredRevenue;

  /// Fracción (0–1) de las ventas que tienen costo cargado.
  double get coverage =>
      revenue <= 0 ? 1 : (coveredRevenue / revenue).toDouble();

  num get grossProfit => coveredRevenue - cogs;
  num get netProfit => grossProfit - expensesTotal - paymentsTotal - lossAmount;
  num? get grossMargin =>
      coveredRevenue > 0 ? grossProfit / coveredRevenue : null;

  static ProfitReport compute({
    required Iterable<Sale> sales,
    required Iterable<Expense> expenses,
    required Iterable<MaterialEntry> allEntries,
    required Map<String, MaterialCost> costs,
  }) {
    final avg = AverageCosts.from(allEntries, costs);
    final processed =
        sales.where((s) => s.state == SaleState.procesada).toList();

    num revenue = 0;
    num covered = 0;
    num cogs = 0;
    num loss = 0;
    final materials = <String, _MaterialAcc>{};
    final clients = <String, _ClientAcc>{};
    final saleRows = <SaleProfitRow>[];

    for (final s in processed) {
      revenue += s.totalValue;
      loss += s.lossAmount;
      num saleCost = 0;
      num saleCovered = 0;
      for (final item in s.items) {
        final unit =
            avg.unitCost(item.material, item.materialVariant, item.unit);
        final key = '${item.displayLabel}|${item.unit}';
        final acc = materials.putIfAbsent(
          key,
          () => _MaterialAcc(item.displayLabel, item.unit),
        );
        acc.quantity += item.quantity;
        acc.revenue += item.totalValue;
        if (unit != null) {
          final c = item.quantity * unit;
          saleCost += c;
          saleCovered += item.totalValue;
          acc.cost += c;
          acc.covered += item.totalValue;
          acc.hasCost = true;
        }
      }
      covered += saleCovered;
      cogs += saleCost;
      saleRows.add(
        SaleProfitRow(sale: s, cost: saleCost, coveredRevenue: saleCovered),
      );
      final name = s.providerName.trim();
      final c = clients.putIfAbsent(name, () => _ClientAcc(name));
      c.revenue += s.totalValue;
      c.profit += saleCovered - saleCost;
      c.count += 1;
    }

    final stockAcc = <String, _StockAcc>{};
    for (final e in allEntries) {
      final label = e.materialVariant != null
          ? '${e.material} · ${e.materialVariant}'
          : e.material;
      final acc = stockAcc.putIfAbsent(
        '$label|${e.unit}',
        () => _StockAcc(
          label,
          e.unit,
          avg.unitCost(e.material, e.materialVariant, e.unit),
        ),
      );
      if (e.type == MaterialMovementType.ingreso) {
        acc.inQty += e.quantity;
      } else {
        acc.outQty += e.quantity;
      }
    }

    return ProfitReport._(
      revenue: revenue,
      coveredRevenue: covered,
      cogs: cogs,
      lossAmount: loss,
      expensesTotal: expenses
          .where((e) => e.kind == ExpenseKind.expense)
          .fold<num>(0, (a, e) => a + e.amount),
      paymentsTotal: expenses
          .where((e) => e.kind == ExpenseKind.payment)
          .fold<num>(0, (a, e) => a + e.amount),
      byMaterial: (materials.values
          .map(
            (m) => MaterialProfitRow(
              label: m.label,
              unit: m.unit,
              quantity: m.quantity,
              revenue: m.revenue,
              cost: m.cost,
              coveredRevenue: m.covered,
              hasCost: m.hasCost,
            ),
          )
          .toList()
        ..sort((a, b) => b.revenue.compareTo(a.revenue))),
      byClient: (clients.values
          .map(
            (c) => ClientProfitRow(
              name: c.name,
              revenue: c.revenue,
              profit: c.profit,
              salesCount: c.count,
            ),
          )
          .toList()
        ..sort((a, b) => b.revenue.compareTo(a.revenue))),
      bySale: saleRows..sort((a, b) => b.sale.date.compareTo(a.sale.date)),
      stock: (stockAcc.values
          .map(
            (s) => StockRow(
              label: s.label,
              unit: s.unit,
              inQty: s.inQty,
              outQty: s.outQty,
              unitCost: s.unitCost,
            ),
          )
          .toList()
        ..sort((a, b) => a.label.compareTo(b.label))),
    );
  }
}

class _MaterialAcc {
  _MaterialAcc(this.label, this.unit);
  final String label;
  final String unit;
  num quantity = 0;
  num revenue = 0;
  num cost = 0;
  num covered = 0;
  bool hasCost = false;
}

class _ClientAcc {
  _ClientAcc(this.name);
  final String name;
  num revenue = 0;
  num profit = 0;
  int count = 0;
}

class _StockAcc {
  _StockAcc(this.label, this.unit, this.unitCost);
  final String label;
  final String unit;
  final num? unitCost;
  num inQty = 0;
  num outQty = 0;
}
