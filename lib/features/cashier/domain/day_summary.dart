import '../../expenses/domain/expense.dart';
import '../../material/data/material_metrics.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/payment.dart';
import '../../sales/domain/sale.dart';
import 'cash_shift.dart';

/// Efectivo y transferencia recibidos bajo un mismo nombre (quién lo
/// recibió, o a qué banco entró).
class ReceivedLine {
  const ReceivedLine({
    required this.name,
    required this.cash,
    required this.transfer,
  });

  final String name;
  final num cash;
  final num transfer;

  num get total => cash + transfer;
}

/// Gasto de bodega resumido para listar en el PDF.
class ExpenseLine {
  const ExpenseLine({
    required this.description,
    required this.paidBy,
    required this.amount,
  });

  final String description;
  final String paidBy;
  final num amount;
}

/// Lado del movimiento de material (ingresos o salidas) del día.
class MaterialSummary {
  const MaterialSummary({
    required this.count,
    required this.quantityByUnit,
    required this.topMaterials,
  });

  /// Cantidad de movimientos ("vagones").
  final int count;

  /// Cantidad total por unidad; nunca se mezclan unidades distintas.
  final Map<String, num> quantityByUnit;

  /// Materiales con más cantidad, de mayor a menor.
  final List<({String label, Map<String, num> quantityByUnit})> topMaterials;

  static const empty =
      MaterialSummary(count: 0, quantityByUnit: {}, topMaterials: []);

  factory MaterialSummary.from(List<MaterialEntry> entries) {
    if (entries.isEmpty) return empty;
    final metrics = MaterialMetrics.compute(entries);
    final top = metrics.byMaterial.entries
        .map((e) => (label: e.key, quantityByUnit: e.value))
        .toList()
      ..sort(
        (a, b) => _sum(b.quantityByUnit).compareTo(_sum(a.quantityByUnit)),
      );
    return MaterialSummary(
      count: metrics.entryCount,
      quantityByUnit: metrics.quantityByUnit,
      topMaterials: top,
    );
  }

  static num _sum(Map<String, num> byUnit) =>
      byUnit.values.fold<num>(0, (a, b) => a + b);
}

/// Resumen ejecutivo de un cierre de caja: lo vendido en el día, a quién se
/// le entregó el dinero, el cuadre de caja, los gastos y los movimientos de
/// material. Es la entrada del PDF de una página que se envía por correo.
///
/// Dos ventanas de tiempo distintas, a propósito:
///  - El **dinero recibido** sale de los abonos de la ventana contigua del
///    cierre `(periodStart, closedAt]`, la misma con la que se calculó el
///    esperado de caja.
///  - Las **ventas, gastos y material** son los del día de negocio
///    (`businessDate`).
class DaySummary {
  const DaySummary({
    required this.shift,
    required this.salesCount,
    required this.salesTotal,
    required this.canceledCount,
    required this.cashReceived,
    required this.transferReceived,
    required this.paymentsCount,
    required this.byReceiver,
    required this.byDestination,
    required this.expensesTotal,
    required this.expensesCount,
    required this.expensesByPayer,
    required this.topExpenses,
    required this.materialIn,
    required this.materialOut,
    this.unavailable = const {},
  });

  final CashShift shift;

  // Ventas del día (sin canceladas en el total).
  final int salesCount;
  final num salesTotal;
  final int canceledCount;

  // Dinero recibido en la ventana del cierre.
  final num cashReceived;
  final num transferReceived;
  final int paymentsCount;
  final List<ReceivedLine> byReceiver;

  /// Transferencias por banco/billetera (en `transfer`; `cash` va en 0).
  final List<ReceivedLine> byDestination;

  // Gastos del día.
  final num expensesTotal;
  final int expensesCount;
  final List<({String name, num amount})> expensesByPayer;
  final List<ExpenseLine> topExpenses;

  // Material del día.
  final MaterialSummary materialIn;
  final MaterialSummary materialOut;

  /// Secciones que no se pudieron leer (`sales`, `expenses`, `material`).
  /// El PDF las marca como "No disponible" en vez de mostrar ceros que
  /// parecerían datos reales.
  final Set<String> unavailable;

  num get totalReceived => cashReceived + transferReceived;

  static const unnamedReceiver = 'Sin asignar';
  static const unnamedDestination = 'Sin destino';

  factory DaySummary.compute({
    required CashShift shift,
    required List<Sale> sales,
    required List<SalePayment> payments,
    required List<Expense> expenses,
    required List<MaterialEntry> material,
    Set<String> unavailable = const {},
  }) {
    // Ventas del día: las canceladas no cuentan como vendidas.
    final live = sales.where((s) => s.state != SaleState.cancelada).toList();
    final salesTotal = live.fold<num>(0, (a, s) => a + s.totalValue);

    // Dinero recibido. Mismo criterio de método que
    // `CashShiftRepository.computeExpected`: un abono viejo sin
    // `cashAmount`/`transferAmount` se infiere por su método de pago.
    num cash = 0;
    num transfer = 0;
    final receivers = <String, ({num cash, num transfer})>{};
    final destinations = <String, num>{};
    for (final p in payments) {
      final method = p.paymentMethod.toLowerCase();
      final pCash = p.cashAmount ?? (method == 'efectivo' ? p.amount : 0);
      final pTransfer =
          p.transferAmount ?? (method == 'transferencia' ? p.amount : 0);
      cash += pCash;
      transfer += pTransfer;

      final who = _clean(p.payerName) ?? unnamedReceiver;
      final prev = receivers[who] ?? (cash: 0, transfer: 0);
      receivers[who] =
          (cash: prev.cash + pCash, transfer: prev.transfer + pTransfer);

      if (pTransfer > 0) {
        final bank = _clean(p.transferDestination) ?? unnamedDestination;
        destinations[bank] = (destinations[bank] ?? 0) + pTransfer;
      }
    }

    final byReceiver = [
      for (final e in receivers.entries)
        ReceivedLine(name: e.key, cash: e.value.cash, transfer: e.value.transfer),
    ]..sort((a, b) => b.total.compareTo(a.total));
    final byDestination = [
      for (final e in destinations.entries)
        ReceivedLine(name: e.key, cash: 0, transfer: e.value),
    ]..sort((a, b) => b.total.compareTo(a.total));

    // Gastos.
    final expensesTotal = expenses.fold<num>(0, (a, e) => a + e.amount);
    final payers = <String, num>{};
    for (final e in expenses) {
      final who = _clean(e.paidBy) ?? 'Sin dato';
      payers[who] = (payers[who] ?? 0) + e.amount;
    }
    final expensesByPayer = [
      for (final e in payers.entries) (name: e.key, amount: e.value),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    final topExpenses = [
      for (final e in expenses)
        ExpenseLine(
          description: e.description,
          paidBy: _clean(e.paidBy) ?? 'Sin dato',
          amount: e.amount,
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    return DaySummary(
      shift: shift,
      salesCount: live.length,
      salesTotal: salesTotal,
      canceledCount: sales.length - live.length,
      cashReceived: cash,
      transferReceived: transfer,
      paymentsCount: payments.length,
      byReceiver: byReceiver,
      byDestination: byDestination,
      expensesTotal: expensesTotal,
      expensesCount: expenses.length,
      expensesByPayer: expensesByPayer,
      topExpenses: topExpenses,
      materialIn: MaterialSummary.from(
        material.where((m) => m.type == MaterialMovementType.ingreso).toList(),
      ),
      materialOut: MaterialSummary.from(
        material.where((m) => m.type == MaterialMovementType.salida).toList(),
      ),
      unavailable: unavailable,
    );
  }

  static String? _clean(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
