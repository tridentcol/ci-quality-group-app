import 'package:flutter/material.dart';

/// Selector de vista de una pantalla (Hoy | Historial, Gastos | Pagos, …).
/// Ocupa todo el ancho en el celular y en pantalla ancha se queda a la
/// izquierda con un ancho cómodo, en vez de estirarse un metro.
class ViewSwitcher<T extends Object> extends StatelessWidget {
  const ViewSwitcher({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.showSelectedIcon = false,
  });

  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>> onSelectionChanged;
  final bool showSelectedIcon;

  @override
  Widget build(BuildContext context) {
    // Con letra grande los botones unidos parten las palabras a la mitad
    // ("Efecti-vo"): se muestran como fichas que bajan de renglón.
    if (MediaQuery.textScalerOf(context).scale(14) > 18) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in segments)
              ChoiceChip(
                avatar: s.icon,
                label: s.label ?? const SizedBox.shrink(),
                selected: selected.contains(s.value),
                onSelected: (_) => onSelectionChanged({s.value}),
              ),
          ],
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<T>(
            showSelectedIcon: showSelectedIcon,
            segments: segments,
            selected: selected,
            onSelectionChanged: onSelectionChanged,
          ),
        ),
      ),
    );
  }
}
