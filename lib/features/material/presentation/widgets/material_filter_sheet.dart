import 'package:flutter/material.dart';

import '../../../../core/utils/clock.dart';
import '../../../../core/utils/dates.dart';
import '../../../../shared/widgets/search_filter_header.dart';
import '../../domain/material_entry.dart';
import '../../domain/material_filters.dart';

/// Hoja con todos los filtros de movimientos de material.
Future<MaterialFilters?> showMaterialFilterSheet(
  BuildContext context, {
  required MaterialFilters initial,
  required List<MaterialEntry> entries,
}) {
  return showModalBottomSheet<MaterialFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MaterialFilterSheet(initial: initial, entries: entries),
  );
}

class _MaterialFilterSheet extends StatefulWidget {
  const _MaterialFilterSheet({required this.initial, required this.entries});

  final MaterialFilters initial;
  final List<MaterialEntry> entries;

  @override
  State<_MaterialFilterSheet> createState() => _MaterialFilterSheetState();
}

class _MaterialFilterSheetState extends State<_MaterialFilterSheet> {
  late MaterialFilters _f = widget.initial;

  List<String> _distinct(Iterable<String> values) {
    final list = values.where((v) => v.isNotEmpty).toSet().toList();
    list.sort();
    return list;
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      initialDateRange: _f.range,
      helpText: 'Fechas del movimiento',
      saveText: 'Aplicar',
    );
    if (picked != null) setState(() => _f = _f.copyWith(range: picked));
  }

  void _preset(DateTimeRange r) => setState(() => _f = _f.copyWith(range: r));

  @override
  Widget build(BuildContext context) {
    final now = AppClock.now();
    final materials = _distinct(widget.entries.map((e) => e.material));
    final parties = _distinct(widget.entries.map((e) => e.counterpartyName));
    return FilterSheetScaffold(
      title: 'Filtros de material',
      onClear: () => setState(() => _f = MaterialFilters(query: _f.query)),
      onApply: () => Navigator.of(context).pop(_f),
      children: [
        const FilterSectionTitle('Movimiento'),
        SegmentedButton<MovementFilter>(
          showSelectedIcon: false,
          segments: [
            for (final m in MovementFilter.values)
              ButtonSegment(value: m, label: Text(m.label)),
          ],
          selected: {_f.movement},
          onSelectionChanged: (v) =>
              setState(() => _f = _f.copyWith(movement: v.first)),
        ),
        const FilterSectionTitle('Origen'),
        SegmentedButton<OriginFilter>(
          showSelectedIcon: false,
          segments: [
            for (final o in OriginFilter.values)
              ButtonSegment(value: o, label: Text(o.label)),
          ],
          selected: {_f.origin},
          onSelectionChanged: (v) =>
              setState(() => _f = _f.copyWith(origin: v.first)),
        ),
        const FilterSectionTitle('Material'),
        DropdownButtonFormField<String?>(
          initialValue: _f.material,
          isExpanded: true,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Todos los materiales'),
            ),
            for (final m in materials)
              DropdownMenuItem<String?>(value: m, child: Text(m)),
          ],
          onChanged: (v) => setState(
            () => _f = v == null
                ? _f.copyWith(clearMaterial: true)
                : _f.copyWith(material: v),
          ),
        ),
        const FilterSectionTitle('Proveedor o cliente'),
        DropdownButtonFormField<String?>(
          initialValue: _f.counterparty,
          isExpanded: true,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Todos'),
            ),
            for (final p in parties)
              DropdownMenuItem<String?>(value: p, child: Text(p)),
          ],
          onChanged: (v) => setState(
            () => _f = v == null
                ? _f.copyWith(clearCounterparty: true)
                : _f.copyWith(counterparty: v),
          ),
        ),
        const FilterSectionTitle('Fechas'),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('Hoy'),
              onPressed: () => _preset(
                DateTimeRange(start: startOfDay(now), end: endOfDay(now)),
              ),
            ),
            ActionChip(
              label: const Text('Esta semana'),
              onPressed: () => _preset(
                DateTimeRange(
                  start: startOfDay(
                    now.subtract(Duration(days: now.weekday - 1)),
                  ),
                  end: endOfDay(now),
                ),
              ),
            ),
            ActionChip(
              label: const Text('Este mes'),
              onPressed: () => _preset(
                DateTimeRange(start: startOfMonth(now), end: endOfMonth(now)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pickRange,
          icon: const Icon(Icons.date_range_outlined),
          label: Text(
            _f.range == null
                ? 'Elegir fechas'
                : '${formatDate(_f.range!.start)} – ${formatDate(_f.range!.end)}',
          ),
        ),
        if (_f.range != null)
          TextButton(
            onPressed: () => setState(() => _f = _f.copyWith(clearRange: true)),
            child: const Text('Quitar fechas'),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
