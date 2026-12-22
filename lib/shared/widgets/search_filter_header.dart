import 'package:flutter/material.dart';

/// Un filtro activo, mostrado como chip que se puede quitar con un toque.
class ActiveFilter {
  const ActiveFilter({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;
}

/// Encabezado de búsqueda común a todas las listas de la app: un campo de
/// texto que filtra mientras se escribe, un botón de filtros con el número de
/// filtros activos, los filtros activos como chips quitables, un espacio para
/// filtros rápidos y una línea de resumen del resultado.
///
/// La idea es que cualquier consulta se resuelva en la misma pantalla de la
/// lista, sin ir a secciones aparte: se escribe, se afina con filtros y el
/// resumen dice cuántos resultados hay y cuánto suman.
class SearchFilterHeader extends StatefulWidget {
  const SearchFilterHeader({
    super.key,
    required this.hint,
    required this.query,
    required this.onQueryChanged,
    required this.onOpenFilters,
    this.activeCount = 0,
    this.active = const [],
    this.quick,
    this.summary,
    this.onClearAll,
  });

  final String hint;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onOpenFilters;

  /// Cuántos filtros hay aplicados (se muestra en la insignia del botón).
  final int activeCount;
  final List<ActiveFilter> active;

  /// Filtros rápidos siempre visibles (por ejemplo, estado de entrega).
  final Widget? quick;

  /// Resultado en una línea: "12 ventas · 4.200.000 $".
  final String? summary;

  /// Si se da, aparece "Quitar filtros" cuando hay alguno activo.
  final VoidCallback? onClearAll;

  @override
  State<SearchFilterHeader> createState() => _SearchFilterHeaderState();
}

class _SearchFilterHeaderState extends State<SearchFilterHeader> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(SearchFilterHeader old) {
    super.didUpdateWidget(old);
    // Si el padre limpió o cambió la búsqueda (p. ej. "Quitar filtros").
    if (widget.query != _ctrl.text) {
      _ctrl.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAny = widget.active.isNotEmpty || widget.query.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: widget.query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.close),
                            onPressed: () => widget.onQueryChanged(''),
                          ),
                  ),
                  onChanged: widget.onQueryChanged,
                ),
              ),
              const SizedBox(width: 4),
              Badge(
                isLabelVisible: widget.activeCount > 0,
                label: Text('${widget.activeCount}'),
                child: IconButton(
                  tooltip: widget.activeCount == 0
                      ? 'Filtros'
                      : 'Filtros, ${widget.activeCount} activos',
                  icon: const Icon(Icons.tune),
                  onPressed: widget.onOpenFilters,
                ),
              ),
            ],
          ),
        ),
        if (widget.active.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 0,
              children: [
                for (final f in widget.active)
                  InputChip(
                    label: Text(f.label),
                    onDeleted: f.onRemove,
                    deleteButtonTooltipMessage: 'Quitar filtro ${f.label}',
                  ),
              ],
            ),
          ),
        if (widget.quick != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: widget.quick,
          ),
        if (widget.summary != null || (hasAny && widget.onClearAll != null))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
            child: Row(
              children: [
                if (widget.summary != null)
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        widget.summary!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (hasAny && widget.onClearAll != null)
                  TextButton(
                    onPressed: widget.onClearAll,
                    child: const Text('Quitar filtros'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Hoja inferior estándar para los filtros de una lista: título, contenido
/// desplazable con los controles, y botones "Limpiar" y "Aplicar" siempre a
/// la vista (fuera del área desplazable, alcanzables con el teclado abierto).
class FilterSheetScaffold extends StatelessWidget {
  const FilterSheetScaffold({
    super.key,
    required this.title,
    required this.children,
    required this.onClear,
    required this.onApply,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onClear;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onClear,
                      child: const Text('Limpiar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: onApply,
                      child: const Text('Aplicar'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Título de sección dentro de una hoja de filtros (anunciado como
/// encabezado a los lectores de pantalla).
class FilterSectionTitle extends StatelessWidget {
  const FilterSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      ),
    );
  }
}
