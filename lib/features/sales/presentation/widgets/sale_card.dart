import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/photo_count_badge.dart';
import '../../../../shared/widgets/state_pill.dart';
import '../../domain/sale.dart';

/// Tarjeta compacta para listar una venta.
class SaleCard extends StatelessWidget {
  const SaleCard({super.key, required this.sale, this.onTap});

  final Sale sale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final material = sale.hasMultipleItems
        ? '${sale.items.length} materiales · ${sale.items.first.displayLabel}'
            ' + ${sale.items.length - 1} más'
        : sale.items.first.displayLabel;
    final stateLabel = switch (sale.state) {
      SaleState.generada => 'generada, esperando caja',
      SaleState.enProceso => 'en proceso en caja',
      SaleState.procesada => 'procesada',
      SaleState.cancelada => 'cancelada',
    };
    final deliveryLabel = sale.delivery == null
        ? ''
        : sale.isDelivered
            ? ', entregada'
            : ', entrega pendiente';
    // Un solo anuncio para lectores de pantalla en vez de recorrer cada
    // pieza de la tarjeta por separado.
    return Semantics(
      button: onTap != null,
      label:
          'Venta ${sale.consecutive}, ${formatDate(sale.date)} ${formatTime(sale.createdAt)}, cliente ${sale.providerName}, '
          '$material, total ${formatCop(sale.totalValue)}, $stateLabel'
          '$deliveryLabel',
      onTap: onTap,
      excludeSemantics: true,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              sale.consecutive,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatePill(state: sale.state, compact: true),
                          if (sale.createdWithDelegationPayment)
                            const _DelegationBadge(),
                          if (sale.photoUrls.isNotEmpty)
                            PhotoCountBadge(count: sale.photoUrls.length),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatDate(sale.date),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.7),
                          ),
                        ),
                        Text(
                          formatTime(sale.createdAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  sale.providerName,
                  style: theme.textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  material,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 12),
                // Wrap: con letra grande o pantalla angosta los datos bajan de
                // renglón en vez de partir "60.000 $" en dos líneas.
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Cantidad',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.72),
                          ),
                        ),
                        Text(
                          _quantityLabel(sale),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Total',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.72),
                          ),
                        ),
                        Text(
                          formatCop(sale.totalValue),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    if (sale.paymentMethod.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          sale.paymentMethod,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
                if (sale.delivery != null) ...[
                  const SizedBox(height: 10),
                  _DeliveryLine(sale: sale),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado de entrega con texto e ícono (no solo color): "Entregada · fecha"
/// o "Entrega pendiente".
class _DeliveryLine extends StatelessWidget {
  const _DeliveryLine({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delivered = sale.isDelivered;
    final color = delivered
        ? AppColors.success
        : AppColors.warningInk(theme.brightness);
    final text = delivered
        ? 'Entregada${sale.deliveredAt == null ? '' : ' · ${formatDateTime(sale.deliveredAt!)}'}'
        : 'Entrega pendiente · en bodega';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            delivered
                ? Icons.local_shipping_outlined
                : Icons.hourglass_top_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Badge naranja en la card cuando la venta nació con pago de
/// delegación caja. Le da al sales una pista visual de qué ventas
/// suyas ya están cobradas vs cuáles dependen del flujo normal de
/// cajero.
class _DelegationBadge extends StatelessWidget {
  const _DelegationBadge();

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFE6A100);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.payments_outlined, size: 10, color: accent),
          SizedBox(width: 3),
          Text(
            'Con abono',
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

String _unitShort(String unit) => switch (unit.toLowerCase()) {
      'kilogramos' => 'kg',
      _ => unit,
    };

/// Etiqueta de cantidad para la card. Con un solo material muestra
/// "100 kg"; con varios suma por unidad → "100 kg + 5 un".
String _quantityLabel(Sale sale) {
  if (!sale.hasMultipleItems) {
    return '${sale.quantity} ${_unitShort(sale.unit)}';
  }
  final byUnit = <String, num>{};
  for (final i in sale.items) {
    byUnit.update(i.unit, (v) => v + i.quantity, ifAbsent: () => i.quantity);
  }
  return byUnit.entries
      .map((e) => '${e.value} ${_unitShort(e.key)}')
      .join(' + ');
}
