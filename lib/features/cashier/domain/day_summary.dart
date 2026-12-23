import '../../../core/utils/money.dart';
import '../../expenses/domain/expense.dart';
import '../../material/data/material_metrics.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/payment.dart';
import '../../sales/domain/sale.dart';
import '../../../core/utils/dates.dart';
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
    this.fundingSource,
    this.category,
    this.registeredBy,
    this.at,
  });

  /// Motivo: en qué se gastó.
  final String description;

  /// Quién lo hizo.
  final String paidBy;
  final num amount;

  /// De dónde salió la plata (texto libre), si se indicó.
  final String? fundingSource;
  final String? category;

  /// Quién lo registró en la app y cuándo.
  final String? registeredBy;
  final DateTime? at;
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

/// Venta del día que **sí cuenta** en el cierre: tuvo pago total o parcial.
class SaleLine {
  const SaleLine({
    required this.consecutive,
    required this.client,
    required this.createdAt,
    required this.createdByName,
    required this.total,
    required this.paidInWindow,
    required this.outstanding,
  });

  final String consecutive;
  final String client;
  final DateTime createdAt;
  final String createdByName;
  final num total;

  /// Lo cobrado de esta venta dentro de la ventana del cierre.
  final num paidInWindow;
  final num outstanding;
}

/// Qué tipo de dinero entró que no es de una venta del día.
enum OtherPaymentKind {
  /// Abono a una venta que tiene plazo de crédito (una deuda).
  debt('Abono de deuda'),

  /// Abono a una venta de un día anterior.
  previousSale('Abono de venta anterior'),

  /// Abono a una venta con fecha posterior al día del cierre.
  laterSale('Abono de venta posterior');

  const OtherPaymentKind(this.label);
  final String label;
}

/// Dinero recibido en la ventana del cierre que NO corresponde a una venta
/// del día: se muestra aparte para no mezclarlo con lo vendido hoy.
class OtherPaymentLine {
  const OtherPaymentLine({
    required this.kind,
    required this.consecutive,
    required this.client,
    required this.saleDate,
    required this.amount,
    required this.method,
    required this.receivedBy,
    required this.at,
  });

  final OtherPaymentKind kind;
  final String consecutive;
  final String client;
  final DateTime? saleDate;
  final num amount;
  final String method;
  final String receivedBy;
  final DateTime at;
}

/// Compra de material del día (ingreso) con su costo, si se conoce.
class PurchaseLine {
  const PurchaseLine({
    required this.consecutive,
    required this.supplier,
    required this.material,
    required this.quantity,
    required this.cost,
  });

  final String consecutive;
  final String supplier;
  final String material;
  final String quantity;
  final num? cost;
}

enum ActivityKind { cash, sale, payment, delivery, expense, material }

/// Algo que pasó durante el día: qué, quién y a qué hora.
class ActivityEvent {
  const ActivityEvent({
    required this.at,
    required this.kind,
    required this.title,
    required this.detail,
    required this.actor,
  });

  final DateTime at;
  final ActivityKind kind;
  final String title;
  final String detail;
  final String actor;
}

/// Resumen de un cierre de caja: lo vendido en el día, el dinero recibido
/// (separando lo de hoy de lo de otros días), el cuadre, los gastos, las
/// compras y movimientos de material, el resultado y la actividad del día.
///
/// Reglas de qué cuenta:
///  - En **ventas** solo cuentan las del día que tuvieron pago total o
///    parcial. Las que no tienen ningún pago se informan aparte, sin sumarse.
///  - El dinero de **ventas de otros días** (abonos, deudas) no entra a lo
///    vendido: se lista aparte para que se distinga de lo de hoy.
///  - El **dinero recibido** sale de los abonos de la ventana contigua del
///    cierre `(periodStart, closedAt]`, la misma con la que se calculó el
///    esperado de caja.
///  - Gastos y material son los del día de negocio (`businessDate`).
class DaySummary {
  const DaySummary({
    required this.shift,
    required this.salesToday,
    required this.salesTotal,
    required this.paidFromTodaySales,
    required this.unpaidCount,
    required this.unpaidTotal,
    required this.canceledCount,
    required this.otherPayments,
    required this.cashReceived,
    required this.transferReceived,
    required this.paymentsCount,
    required this.byReceiver,
    required this.byDestination,
    required this.expensesTotal,
    required this.expensesCount,
    required this.expensesByPayer,
    required this.topExpenses,
    required this.payoutsTotal,
    required this.payoutsCount,
    required this.payoutsByPayer,
    required this.topPayouts,
    required this.materialIn,
    required this.materialOut,
    required this.purchases,
    required this.purchasesTotal,
    required this.purchasesWithoutCost,
    required this.activity,
    this.unavailable = const {},
  });

  final CashShift shift;

  // Ventas del día con pago (las únicas que cuentan).
  final List<SaleLine> salesToday;
  final num salesTotal;

  /// Cobrado en la ventana por esas ventas de hoy.
  final num paidFromTodaySales;

  // Ventas del día sin ningún pago: no cuentan.
  final int unpaidCount;
  final num unpaidTotal;
  final int canceledCount;

  // Dinero que entró de ventas de otros días.
  final List<OtherPaymentLine> otherPayments;

  // Dinero recibido en la ventana del cierre (hoy + otros días).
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

  // Pagos del día (otro rubro, igual que los gastos pero aparte).
  final num payoutsTotal;
  final int payoutsCount;
  final List<({String name, num amount})> payoutsByPayer;
  final List<ExpenseLine> topPayouts;

  // Material del día.
  final MaterialSummary materialIn;
  final MaterialSummary materialOut;

  /// Compras de material (ingresos) con su costo.
  final List<PurchaseLine> purchases;
  final num purchasesTotal;
  final int purchasesWithoutCost;

  /// Todo lo que pasó, ordenado por hora.
  final List<ActivityEvent> activity;

  /// Secciones que no se pudieron leer (`sales`, `expenses`, `material`,
  /// `costs`). Se marcan como "No disponible" en vez de mostrar ceros que
  /// parecerían datos reales.
  final Set<String> unavailable;

  num get totalReceived => cashReceived + transferReceived;
  num get otherPaymentsTotal =>
      otherPayments.fold<num>(0, (a, p) => a + p.amount);

  /// Vendido − gastos − pagos − compras de material. `null` si falta alguna de las
  /// tres cifras (por ejemplo, quien cierra no puede ver los costos).
  num? get result {
    if (unavailable.contains('sales') ||
        unavailable.contains('expenses') ||
        unavailable.contains('costs')) {
      return null;
    }
    return salesTotal - expensesTotal - payoutsTotal - purchasesTotal;
  }

  static const unnamedReceiver = 'Sin asignar';
  static const unnamedDestination = 'Sin destino';

  factory DaySummary.compute({
    required CashShift shift,
    required List<Sale> sales,
    required List<SalePayment> payments,
    required Map<String, String> saleIdByPayment,
    required Map<String, Sale> otherSales,
    required List<Expense> expenses,
    required List<MaterialEntry> material,
    required Map<String, num>? costs,
    Set<String> unavailable = const {},
  }) {
    // Una salida pendiente de entrega todavía no salió de la bodega.
    material = material.where((m) => !m.isPending).toList();
    final unavail = {...unavailable, if (costs == null) 'costs'};
    final daySales = {for (final s in sales) s.id: s};
    final allSales = {...otherSales, ...daySales};

    // Dinero recibido. Mismo criterio de método que
    // `CashShiftRepository.computeExpected`: un abono viejo sin
    // `cashAmount`/`transferAmount` se infiere por su método de pago.
    num cash = 0;
    num transfer = 0;
    final receivers = <String, ({num cash, num transfer})>{};
    final destinations = <String, num>{};
    final paidBySale = <String, num>{};
    final others = <OtherPaymentLine>[];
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

      final saleId = saleIdByPayment[p.id];
      if (saleId != null && daySales.containsKey(saleId)) {
        paidBySale[saleId] = (paidBySale[saleId] ?? 0) + p.amount;
      } else {
        final sale = saleId == null ? null : allSales[saleId];
        final day = DateTime.tryParse(shift.businessDate);
        final kind = sale?.creditDueDate != null
            ? OtherPaymentKind.debt
            : (sale != null && day != null && sale.date.isAfter(endOfDay(day)))
                ? OtherPaymentKind.laterSale
                : OtherPaymentKind.previousSale;
        others.add(
          OtherPaymentLine(
            kind: kind,
            consecutive: sale?.consecutive ?? 'Venta no disponible',
            client: sale?.providerName ?? '—',
            saleDate: sale?.date,
            amount: p.amount,
            method: p.paymentMethod,
            receivedBy: _clean(p.payerName) ?? p.registeredByName,
            at: p.registeredAt,
          ),
        );
      }
    }
    others.sort((a, b) => a.at.compareTo(b.at));

    final byReceiver = [
      for (final e in receivers.entries)
        ReceivedLine(
          name: e.key,
          cash: e.value.cash,
          transfer: e.value.transfer,
        ),
    ]..sort((a, b) => b.total.compareTo(a.total));
    final byDestination = [
      for (final e in destinations.entries)
        ReceivedLine(name: e.key, cash: 0, transfer: e.value),
    ]..sort((a, b) => b.total.compareTo(a.total));

    // Ventas del día: cuentan las que tienen algún pago (total o parcial).
    final live = sales.where((s) => s.state != SaleState.cancelada).toList();
    bool counts(Sale s) => s.paidAmount > 0 || paidBySale.containsKey(s.id);
    final counted = live.where(counts).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final unpaid = live.where((s) => !counts(s)).toList();
    final lines = [
      for (final s in counted)
        SaleLine(
          consecutive: s.consecutive,
          client: s.providerName,
          createdAt: s.createdAt,
          createdByName: s.createdByName,
          total: s.totalValue,
          paidInWindow: paidBySale[s.id] ?? 0,
          outstanding: s.outstandingBalance,
        ),
    ];

    // Gastos y pagos: misma colección, se informan por separado.
    ({
      num total,
      List<({String name, num amount})> byPayer,
      List<ExpenseLine> top,
    }) group(List<Expense> list) {
      final byWho = <String, num>{};
      for (final e in list) {
        final who = _clean(e.paidBy) ?? 'Sin dato';
        byWho[who] = (byWho[who] ?? 0) + e.amount;
      }
      return (
        total: list.fold<num>(0, (a, e) => a + e.amount),
        byPayer: [
          for (final e in byWho.entries) (name: e.key, amount: e.value),
        ]..sort((a, b) => b.amount.compareTo(a.amount)),
        top: [
          for (final e in list)
            ExpenseLine(
              description: e.description,
              paidBy: _clean(e.paidBy) ?? 'Sin dato',
              amount: e.amount,
              fundingSource: _clean(e.fundingSource),
              category: _clean(e.category),
              registeredBy: _clean(e.createdByName),
              at: e.createdAt,
            ),
        ]..sort((a, b) => b.amount.compareTo(a.amount)),
      );
    }

    final gastos =
        expenses.where((e) => e.kind == ExpenseKind.expense).toList();
    final pagos = expenses.where((e) => e.kind == ExpenseKind.payment).toList();
    final gastosG = group(gastos);
    final pagosG = group(pagos);

    // Compras de material: los ingresos del día con su costo.
    final ingresos = material
        .where((m) => m.type == MaterialMovementType.ingreso)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    num purchasesTotal = 0;
    var withoutCost = 0;
    final purchases = <PurchaseLine>[];
    for (final m in ingresos) {
      final cost = costs?[m.id];
      if (cost == null) {
        withoutCost++;
      } else {
        purchasesTotal += cost;
      }
      purchases.add(
        PurchaseLine(
          consecutive: m.consecutive,
          supplier: _clean(m.providerName) ?? 'Sin proveedor',
          material: m.material,
          quantity: '${formatQuantity(m.quantity)} ${m.unit.toLowerCase()}',
          cost: cost,
        ),
      );
    }

    // Actividad del día, en orden de hora.
    final events = <ActivityEvent>[
      if (!shift.isDay) ...[
        ActivityEvent(
          at: shift.openedAt,
          kind: ActivityKind.cash,
          title: 'Se abrió la caja',
          detail: 'Base ${formatCop(shift.openingFloat)}',
          actor: shift.openedByName,
        ),
        if (shift.closedAt != null)
          ActivityEvent(
            at: shift.closedAt!,
            kind: ActivityKind.cash,
            title: 'Se cerró la caja',
            detail: shift.balances ? 'La caja cuadra' : 'Con diferencias',
            actor: shift.closedByName ?? '—',
          ),
      ] else if (shift.countedAt != null)
        ActivityEvent(
          at: shift.countedAt!,
          kind: ActivityKind.cash,
          title: 'Se contó la caja',
          detail: shift.balances ? 'La caja cuadra' : 'Con diferencias',
          actor: shift.countedByName ?? '—',
        ),
      for (final s in sales)
        ActivityEvent(
          at: s.createdAt,
          kind: ActivityKind.sale,
          title: 'Venta ${s.consecutive} · ${s.providerName}',
          detail: '${formatCop(s.totalValue)}'
              '${s.state == SaleState.cancelada ? ' · cancelada' : counts(s) ? '' : ' · sin pago, no cuenta'}',
          actor: s.createdByName,
        ),
      for (final s in sales)
        if (s.deliveredAt != null && s.isDelivered)
          ActivityEvent(
            at: s.deliveredAt!,
            kind: ActivityKind.delivery,
            title: 'Entrega de ${s.consecutive} · ${s.providerName}',
            detail: 'Material entregado',
            actor: s.deliveredByName ?? '—',
          ),
      for (final p in payments)
        ActivityEvent(
          at: p.registeredAt,
          kind: ActivityKind.payment,
          title: _paymentTitle(p, saleIdByPayment, allSales, daySales),
          detail: '${formatCop(p.amount)} · ${p.paymentMethod}',
          actor: p.registeredByName,
        ),
      for (final e in expenses)
        ActivityEvent(
          at: e.createdAt,
          kind: ActivityKind.expense,
          title: e.kind == ExpenseKind.payment
              ? 'Pago realizado: ${e.description}'
              : 'Gasto: ${e.description}',
          detail:
              '${formatCop(e.amount)} · pagó ${_clean(e.paidBy) ?? 'sin dato'}',
          actor: e.createdByName,
        ),
      for (final m in material)
        ActivityEvent(
          at: m.createdAt,
          kind: ActivityKind.material,
          title:
              '${m.type == MaterialMovementType.ingreso ? 'Ingreso' : 'Salida'}'
              ' ${m.consecutive} · ${m.material}',
          detail: '${formatQuantity(m.quantity)} ${m.unit.toLowerCase()}',
          actor: m.createdByName,
        ),
    ]..sort((a, b) => a.at.compareTo(b.at));

    return DaySummary(
      shift: shift,
      salesToday: lines,
      salesTotal: counted.fold<num>(0, (a, s) => a + s.totalValue),
      paidFromTodaySales: paidBySale.values.fold<num>(0, (a, v) => a + v),
      unpaidCount: unpaid.length,
      unpaidTotal: unpaid.fold<num>(0, (a, s) => a + s.totalValue),
      canceledCount: sales.length - live.length,
      otherPayments: others,
      cashReceived: cash,
      transferReceived: transfer,
      paymentsCount: payments.length,
      byReceiver: byReceiver,
      byDestination: byDestination,
      expensesTotal: gastosG.total,
      expensesCount: gastos.length,
      expensesByPayer: gastosG.byPayer,
      topExpenses: gastosG.top,
      payoutsTotal: pagosG.total,
      payoutsCount: pagos.length,
      payoutsByPayer: pagosG.byPayer,
      topPayouts: pagosG.top,
      materialIn: MaterialSummary.from(ingresos),
      materialOut: MaterialSummary.from(
        material.where((m) => m.type == MaterialMovementType.salida).toList(),
      ),
      purchases: purchases,
      purchasesTotal: purchasesTotal,
      purchasesWithoutCost: withoutCost,
      activity: events,
      unavailable: unavail,
    );
  }

  static String _paymentTitle(
    SalePayment p,
    Map<String, String> saleIdByPayment,
    Map<String, Sale> allSales,
    Map<String, Sale> daySales,
  ) {
    final id = saleIdByPayment[p.id];
    final sale = id == null ? null : allSales[id];
    final label = sale == null
        ? 'Pago recibido'
        : daySales.containsKey(id)
            ? 'Pago de ${sale.consecutive}'
            : 'Abono a ${sale.consecutive} (de otro día)';
    return sale == null ? label : '$label · ${sale.providerName}';
  }

  static String? _clean(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
