import 'package:flutter/material.dart';

import '../../../core/utils/dates.dart';
import '../../../core/utils/text_match.dart';
import 'sale.dart';

/// Filtro rápido por estado de entrega. Las ventas anteriores al seguimiento
/// de entrega (sin estado) solo aparecen en [all].
enum DeliveryFilter {
  all('Todas'),
  pending('Pendientes'),
  delivered('Entregadas');

  const DeliveryFilter(this.label);
  final String label;

  bool matches(Sale s) => switch (this) {
        DeliveryFilter.all => true,
        DeliveryFilter.pending => s.delivery == DeliveryStatus.pending,
        DeliveryFilter.delivered => s.isDelivered,
      };

  int count(Iterable<Sale> sales) => sales.where(matches).length;
}

enum SalesSort {
  recent('Más recientes'),
  oldest('Más antiguas'),
  valueDesc('Mayor valor'),
  clientAz('Cliente A–Z');

  const SalesSort(this.label);
  final String label;
}

/// Todo lo que se puede filtrar en el buscador de ventas. Es inmutable: cada
/// cambio produce una copia, y [matches] decide si una venta pasa.
class SalesFilters {
  const SalesFilters({
    this.query = '',
    this.delivery = DeliveryFilter.all,
    this.states = const {},
    this.financial = const {},
    this.range,
    this.client,
    this.material,
    this.minAmount,
    this.maxAmount,
    this.sort = SalesSort.recent,
  });

  /// Texto libre: consecutivo, cliente, documento, teléfono, material,
  /// comisionista.
  final String query;
  final DeliveryFilter delivery;

  /// Estados del flujo de caja. Vacío = todos.
  final Set<SaleState> states;

  /// Estado de cobro. Vacío = todos. Solo se ofrece a caja y admin.
  final Set<SaleFinancialStatus> financial;
  final DateTimeRange? range;

  /// Nombre de un cliente (se compara normalizado).
  final String? client;
  final String? material;
  final num? minAmount;
  final num? maxAmount;
  final SalesSort sort;

  static const empty = SalesFilters();

  SalesFilters copyWith({
    String? query,
    DeliveryFilter? delivery,
    Set<SaleState>? states,
    Set<SaleFinancialStatus>? financial,
    DateTimeRange? range,
    bool clearRange = false,
    String? client,
    bool clearClient = false,
    String? material,
    bool clearMaterial = false,
    num? minAmount,
    bool clearMinAmount = false,
    num? maxAmount,
    bool clearMaxAmount = false,
    SalesSort? sort,
  }) =>
      SalesFilters(
        query: query ?? this.query,
        delivery: delivery ?? this.delivery,
        states: states ?? this.states,
        financial: financial ?? this.financial,
        range: clearRange ? null : (range ?? this.range),
        client: clearClient ? null : (client ?? this.client),
        material: clearMaterial ? null : (material ?? this.material),
        minAmount: clearMinAmount ? null : (minAmount ?? this.minAmount),
        maxAmount: clearMaxAmount ? null : (maxAmount ?? this.maxAmount),
        sort: sort ?? this.sort,
      );

  /// Cuántos filtros (sin contar el texto de búsqueda ni el orden) están
  /// activos.
  int get activeCount =>
      (delivery != DeliveryFilter.all ? 1 : 0) +
      (states.isNotEmpty ? 1 : 0) +
      (financial.isNotEmpty ? 1 : 0) +
      (range != null ? 1 : 0) +
      (client != null ? 1 : 0) +
      (material != null ? 1 : 0) +
      (minAmount != null || maxAmount != null ? 1 : 0);

  bool get isEmpty => activeCount == 0 && query.trim().isEmpty;

  bool matches(Sale s) {
    if (!delivery.matches(s)) return false;
    if (states.isNotEmpty && !states.contains(s.state)) return false;
    if (financial.isNotEmpty && !financial.contains(s.financialStatus)) {
      return false;
    }
    final r = range;
    if (r != null &&
        (s.date.isBefore(startOfDay(r.start)) ||
            s.date.isAfter(endOfDay(r.end)))) {
      return false;
    }
    if (client != null &&
        normalizeForMatch(s.providerName) != normalizeForMatch(client!)) {
      return false;
    }
    if (material != null &&
        !s.items.any((i) => i.material == material || i.displayLabel == material)) {
      return false;
    }
    if (minAmount != null && s.totalValue < minAmount!) return false;
    if (maxAmount != null && s.totalValue > maxAmount!) return false;
    final q = normalizeForMatch(query);
    if (q.isNotEmpty) {
      final hay = normalizeForMatch(
        '${s.consecutive} ${s.providerName} ${s.documentNumber} '
        '${s.clientPhone ?? ''} ${s.commissionAgent ?? ''} '
        '${s.items.map((i) => i.displayLabel).join(' ')}',
      );
      // Cada palabra debe aparecer (en cualquier orden): "norte lamina".
      if (!q.split(' ').every(hay.contains)) return false;
    }
    return true;
  }

  List<Sale> apply(Iterable<Sale> sales) {
    final out = sales.where(matches).toList();
    switch (sort) {
      case SalesSort.recent:
        out.sort((a, b) => b.date.compareTo(a.date));
      case SalesSort.oldest:
        out.sort((a, b) => a.date.compareTo(b.date));
      case SalesSort.valueDesc:
        out.sort((a, b) => b.totalValue.compareTo(a.totalValue));
      case SalesSort.clientAz:
        out.sort(
          (a, b) => normalizeForMatch(a.providerName)
              .compareTo(normalizeForMatch(b.providerName)),
        );
    }
    return out;
  }
}
