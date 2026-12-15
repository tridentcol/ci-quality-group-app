import 'package:flutter/material.dart';

import '../../domain/sale.dart';
import '../../domain/sales_filters.dart';

export '../../domain/sales_filters.dart' show DeliveryFilter;

/// Fila de chips con el conteo de cada estado. El texto lleva el estado y la
/// cantidad (no depende del color) y cada chip se anuncia completo a los
/// lectores de pantalla, incluido cuál está seleccionado.
class DeliveryFilterBar extends StatelessWidget {
  const DeliveryFilterBar({
    super.key,
    required this.sales,
    required this.selected,
    required this.onChanged,
  });

  /// Ventas sobre las que se cuentan los estados (antes de filtrar por
  /// entrega, pero ya con los demás filtros aplicados).
  final List<Sale> sales;
  final DeliveryFilter selected;
  final ValueChanged<DeliveryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Filtrar por estado de entrega',
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final f in DeliveryFilter.values)
            Semantics(
              button: true,
              selected: selected == f,
              label: '${f.label}, ${f.count(sales)} '
                  'venta${f.count(sales) == 1 ? '' : 's'}',
              excludeSemantics: true,
              onTap: () => onChanged(f),
              child: ChoiceChip(
                avatar: switch (f) {
                  DeliveryFilter.all => null,
                  DeliveryFilter.pending =>
                    const Icon(Icons.hourglass_top_outlined, size: 18),
                  DeliveryFilter.delivered =>
                    const Icon(Icons.local_shipping_outlined, size: 18),
                },
                label: Text('${f.label} (${f.count(sales)})'),
                selected: selected == f,
                onSelected: (_) => onChanged(f),
              ),
            ),
        ],
      ),
    );
  }
}
