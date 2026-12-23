import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/money.dart';
import '../../domain/material_entry.dart';

/// Card compacta de un movimiento: miniatura de la foto (con badge de
/// ingreso/salida), consecutivo + contraparte, material/cantidad,
/// fecha. La usan tanto `MaterialHomeScreen` (rol hours) como
/// `MaterialAdminScreen` (dashboard de gerencia) — mismo look en
/// ambos lados.
class MaterialEntryCard extends StatelessWidget {
  const MaterialEntryCard(
      {super.key, required this.entry, required this.onTap,});

  final MaterialEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: entry.materialPhotoUrl.isEmpty
                        ? Container(
                            width: 56,
                            height: 56,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: Icon(
                              entry.isPending
                                  ? Icons.hourglass_top_outlined
                                  : Icons.inventory_2_outlined,
                            ),
                          )
                        : Image.network(
                            entry.materialPhotoUrl,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 56,
                              height: 56,
                              color:
                                  theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.inventory_2_outlined),
                            ),
                          ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: entry.type == MaterialMovementType.ingreso
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFE6A100),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: theme.colorScheme.surface, width: 2,),
                      ),
                      child: Icon(
                        entry.type == MaterialMovementType.ingreso
                            ? Icons.call_received_outlined
                            : Icons.call_made_outlined,
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.consecutive} · ${entry.counterpartyName}',
                      style: theme.textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.displayLabel} · ${formatQuantity(entry.quantity)} ${entry.unit}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (entry.isPending) ...[
                      const PendingPill(text: 'Pendiente de entrega · en bodega'),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      entry.isPending
                          ? 'Registrada el ${formatDateTime(entry.date)}'
                          : formatDateTime(entry.date),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Etiqueta ámbar con ícono y texto: "Pendiente de entrega".
class PendingPill extends StatelessWidget {
  const PendingPill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = AppColors.warningInk(theme.brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_top_outlined, size: 14, color: ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
