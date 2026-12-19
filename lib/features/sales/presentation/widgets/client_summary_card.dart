import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/money.dart';
import '../../domain/client_summary.dart';

/// Resumen de un cliente que aparece arriba de los resultados cuando la
/// búsqueda lo reduce a uno solo: contacto, cuánto ha comprado, de qué y qué
/// le falta por entregar. Así el historial de un cliente sale de la misma
/// búsqueda, sin ir a otra pantalla.
class ClientSummaryCard extends StatelessWidget {
  const ClientSummaryCard({
    super.key,
    required this.client,
    this.showFinancial = false,
  });

  final ClientSummary client;

  /// El saldo por cobrar es información de caja: ventas no lo ve.
  final bool showFinancial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.72);
    final materials = client.materials.take(4).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(client.name, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 4),
            Text(
              [
                client.documentNumber == null
                    ? 'Sin documento'
                    : '${client.documentType ?? ''} ${client.documentNumber}',
                client.phone ?? 'Sin teléfono',
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            if (client.phone != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: client.phone!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Teléfono copiado.')),
                    );
                  },
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Copiar teléfono'),
                ),
              ),
            const Divider(height: 20),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _Stat('Ventas', '${client.salesCount}'),
                _Stat('Total comprado', formatCop(client.totalValue)),
                _Stat(
                  'Ticket promedio',
                  formatCop(client.averageTicket.round()),
                ),
                if (client.firstSaleDate != null)
                  _Stat('Primera compra', formatDate(client.firstSaleDate!)),
                if (client.lastSaleDate != null)
                  _Stat('Última compra', formatDate(client.lastSaleDate!)),
                _Stat(
                  'Entregas pendientes',
                  '${client.pendingDeliveries}',
                  color: client.pendingDeliveries > 0
                      ? AppColors.warning
                      : null,
                ),
                if (showFinancial)
                  _Stat(
                    'Saldo por cobrar',
                    formatCop(client.outstandingBalance),
                    color: client.outstandingBalance > 0
                        ? theme.colorScheme.error
                        : null,
                  ),
              ],
            ),
            if (materials.isNotEmpty) ...[
              const Divider(height: 20),
              Text('Lo que ha comprado', style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              for (final m in materials)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(m.label)),
                      Text(
                        '${formatQuantity(m.quantity)} ${m.unit.toLowerCase()}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatCop(m.value),
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
