import 'package:flutter/material.dart';

/// Ícono de cámara con la cantidad de fotos. No ocupa espacio si no hay
/// ninguna. Se usa en las tarjetas de lista, donde cargar una miniatura por
/// fila sería costoso.
class PhotoCountBadge extends StatelessWidget {
  const PhotoCountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface.withValues(alpha: 0.72);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.photo_camera_outlined, size: 14, color: color),
        const SizedBox(width: 3),
        Text('$count', style: theme.textTheme.labelSmall?.copyWith(color: color)),
      ],
    );
  }
}
