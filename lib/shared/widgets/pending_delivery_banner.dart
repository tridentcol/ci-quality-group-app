import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Aviso fijo arriba de una lista: hay mercancía que sigue en la bodega sin
/// entregar. Un toque las muestra todas, sin importar la fecha.
class PendingDeliveryBanner extends StatelessWidget {
  const PendingDeliveryBanner({
    super.key,
    required this.label,
    required this.onTap,
  });

  /// Ej. "3 ventas con entrega pendiente".
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = AppColors.warningInk(theme.brightness);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Semantics(
        button: true,
        label: '$label. Toca para verlas.',
        excludeSemantics: true,
        child: Card(
          color: AppColors.warning.withValues(alpha: 0.14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(Icons.hourglass_top_outlined, color: ink),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'Ver',
                      style: theme.textTheme.labelLarge?.copyWith(color: ink),
                    ),
                    Icon(Icons.chevron_right, color: ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
