import 'package:flutter/material.dart';

import '../../../core/utils/dates.dart';
import '../../../core/utils/text_match.dart';
import 'material_entry.dart';

enum MovementFilter {
  all('Todos'),
  ingreso('Ingresos'),
  salida('Salidas'),
  pending('Pendientes de entrega');

  const MovementFilter(this.label);
  final String label;

  bool matches(MaterialEntry e) => switch (this) {
        MovementFilter.all => true,
        MovementFilter.ingreso => e.type == MaterialMovementType.ingreso,
        MovementFilter.salida => e.type == MaterialMovementType.salida,
        MovementFilter.pending => e.isPending,
      };

  int count(Iterable<MaterialEntry> entries) => entries.where(matches).length;
}

/// De dónde viene un movimiento: registrado a mano o generado por la entrega
/// de una venta.
enum OriginFilter {
  all('Todos'),
  manual('Manual'),
  sale('De una venta');

  const OriginFilter(this.label);
  final String label;

  bool matches(MaterialEntry e) => switch (this) {
        OriginFilter.all => true,
        OriginFilter.manual => !e.isFromSale,
        OriginFilter.sale => e.isFromSale,
      };
}

/// Filtros del buscador de movimientos de material. Inmutable.
class MaterialFilters {
  const MaterialFilters({
    this.query = '',
    this.movement = MovementFilter.all,
    this.origin = OriginFilter.all,
    this.material,
    this.counterparty,
    this.range,
  });

  final String query;
  final MovementFilter movement;
  final OriginFilter origin;
  final String? material;
  final String? counterparty;
  final DateTimeRange? range;

  MaterialFilters copyWith({
    String? query,
    MovementFilter? movement,
    OriginFilter? origin,
    String? material,
    bool clearMaterial = false,
    String? counterparty,
    bool clearCounterparty = false,
    DateTimeRange? range,
    bool clearRange = false,
  }) =>
      MaterialFilters(
        query: query ?? this.query,
        movement: movement ?? this.movement,
        origin: origin ?? this.origin,
        material: clearMaterial ? null : (material ?? this.material),
        counterparty:
            clearCounterparty ? null : (counterparty ?? this.counterparty),
        range: clearRange ? null : (range ?? this.range),
      );

  int get activeCount =>
      (movement != MovementFilter.all ? 1 : 0) +
      (origin != OriginFilter.all ? 1 : 0) +
      (material != null ? 1 : 0) +
      (counterparty != null ? 1 : 0) +
      (range != null ? 1 : 0);

  bool get isEmpty => activeCount == 0 && query.trim().isEmpty;

  bool matches(MaterialEntry e) {
    if (!movement.matches(e) || !origin.matches(e)) return false;
    if (material != null && e.material != material) return false;
    if (counterparty != null && e.counterpartyName != counterparty) {
      return false;
    }
    final r = range;
    if (r != null &&
        (e.date.isBefore(startOfDay(r.start)) ||
            e.date.isAfter(endOfDay(r.end)))) {
      return false;
    }
    final q = normalizeForMatch(query);
    if (q.isNotEmpty) {
      final hay = normalizeForMatch(
        '${e.consecutive} ${e.displayLabel} ${e.counterpartyName} '
        '${e.vehicleRef ?? ''} ${e.originDescription ?? ''} '
        '${e.notes ?? ''} ${e.saleConsecutive ?? ''}',
      );
      if (!q.split(' ').every(hay.contains)) return false;
    }
    return true;
  }
}
