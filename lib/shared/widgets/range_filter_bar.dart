import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/utils/dates.dart';

enum RangePreset {
  today('Hoy'),
  week('Esta semana'),
  month('Este mes'),
  last30('Últimos 30 días');

  const RangePreset(this.label);
  final String label;

  DateTimeRange range([DateTime? at]) {
    final now = at ?? AppClock.now();
    return switch (this) {
      RangePreset.today =>
        DateTimeRange(start: startOfDay(now), end: endOfDay(now)),
      RangePreset.week => DateTimeRange(
          start: startOfDay(now.subtract(Duration(days: now.weekday - 1))),
          end: endOfDay(now),
        ),
      // El mes natural completo, del día 1 al último: los exports semanales
      // incluyen las parciales de inicio y fin de mes.
      RangePreset.month =>
        DateTimeRange(start: startOfMonth(now), end: endOfMonth(now)),
      RangePreset.last30 => DateTimeRange(
          start: startOfDay(now.subtract(const Duration(days: 29))),
          end: endOfDay(now),
        ),
    };
  }
}

/// El rango de hoy: lo que muestra toda pantalla al abrirse.
DateTimeRange todayRange() => RangePreset.today.range();

RangePreset? matchedRangePreset(DateTime start, DateTime end) {
  bool same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  for (final p in RangePreset.values) {
    final r = p.range();
    if (same(start, r.start) && same(end, r.end)) return p;
  }
  return null;
}

/// Texto corto del rango: "Hoy", "Este mes" o "01/12/2026 – 31/12/2026".
String rangeLabel(DateTime start, DateTime end) {
  final p = matchedRangePreset(start, end);
  if (p != null) return p.label;
  return '${formatDate(start)} – ${formatDate(end)}';
}

/// Hoja para elegir el rango: atajos y fechas a mano. Devuelve el rango
/// elegido o `null` si se cerró sin elegir.
Future<DateTimeRange?> showRangeSheet(
  BuildContext context, {
  required DateTime start,
  required DateTime end,
}) {
  return showModalBottomSheet<DateTimeRange>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _RangeSheet(start: start, end: end),
  );
}

class _RangeSheet extends StatelessWidget {
  const _RangeSheet({required this.start, required this.end});
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = matchedRangePreset(start, end);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Rango de fechas',
                        style: theme.textTheme.titleMedium,
                      ),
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
            for (final p in RangePreset.values)
              ListTile(
                minTileHeight: 52,
                title: Text(p.label),
                trailing: active == p
                    ? Icon(Icons.check, color: theme.colorScheme.primary)
                    : null,
                selected: active == p,
                onTap: () => Navigator.of(context).pop(p.range()),
              ),
            ListTile(
              minTileHeight: 52,
              leading: const Icon(Icons.date_range_outlined),
              title: const Text('Elegir fechas…'),
              subtitle: active == null
                  ? Text('${formatDate(start)} – ${formatDate(end)}')
                  : null,
              selected: active == null,
              onTap: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: AppClock.now().add(const Duration(days: 1)),
                  initialDateRange: DateTimeRange(start: start, end: end),
                );
                if (picked != null && context.mounted) {
                  Navigator.of(context).pop(
                    DateTimeRange(
                      start: startOfDay(picked.start),
                      end: endOfDay(picked.end),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Selector de fechas de una sola fila: muestra el rango actual ("Hoy" por
/// defecto) y abre la hoja con los atajos. Ocupa lo mínimo para que la lista
/// o las cifras queden a la vista.
class RangeFilterBar extends StatelessWidget {
  const RangeFilterBar({
    super.key,
    required this.start,
    required this.end,
    required this.onChanged,
    this.trailing,
  });

  final DateTime start;
  final DateTime end;
  final ValueChanged<DateTimeRange> onChanged;

  /// Algo a la derecha de la misma fila (un total, un botón…).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = rangeLabel(start, end);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
      child: Row(
        children: [
          Flexible(
            child: TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () async {
                final r = await showRangeSheet(
                  context,
                  start: start,
                  end: end,
                );
                if (r != null) onChanged(r);
              },
              icon: const Icon(Icons.calendar_month_outlined, size: 20),
              label: Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ),
          ),
          if (trailing != null) ...[
            const Spacer(),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Sección "Fechas" para dentro de una hoja de filtros: los mismos atajos que
/// el selector de rango y la opción de elegir fechas a mano.
class RangeSection extends StatelessWidget {
  const RangeSection({
    super.key,
    required this.range,
    required this.onChanged,
    this.onAll,
  });

  /// `null` = sin límite de fechas (solo si se ofrece [onAll]).
  final DateTimeRange? range;
  final ValueChanged<DateTimeRange> onChanged;

  /// Si se pasa, aparece la ficha "Todas" que quita el límite de fechas.
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final r = range;
    final active =
        r == null ? null : matchedRangePreset(r.start, r.end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Semantics(
            header: true,
            child: Text(
              'Fechas',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            if (onAll != null)
              ChoiceChip(
                label: const Text('Todas'),
                selected: r == null,
                onSelected: (_) => onAll!(),
              ),
            for (final p in RangePreset.values)
              ChoiceChip(
                label: Text(p.label),
                selected: active == p,
                onSelected: (_) => onChanged(p.range()),
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: AppClock.now().add(const Duration(days: 1)),
              initialDateRange: r,
            );
            if (picked != null) {
              onChanged(
                DateTimeRange(
                  start: startOfDay(picked.start),
                  end: endOfDay(picked.end),
                ),
              );
            }
          },
          icon: const Icon(Icons.date_range_outlined),
          label: Text(
            r != null && active == null
                ? '${formatDate(r.start)} – ${formatDate(r.end)}'
                : 'Elegir fechas',
          ),
        ),
      ],
    );
  }
}
