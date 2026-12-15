import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/clock.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/text_match.dart';
import '../../../../shared/widgets/search_filter_header.dart';
import '../../domain/sale.dart';
import '../../domain/sales_filters.dart';

const _stateLabels = {
  SaleState.generada: 'Generada',
  SaleState.enProceso: 'En proceso',
  SaleState.procesada: 'Procesada',
  SaleState.cancelada: 'Cancelada',
};

const _financialLabels = {
  SaleFinancialStatus.paid: 'Pagada',
  SaleFinancialStatus.partiallyPaid: 'Pago parcial',
  SaleFinancialStatus.pending: 'Sin pagar',
  SaleFinancialStatus.lost: 'Pérdida',
};

String stateFilterLabel(SaleState s) => _stateLabels[s]!;
String financialFilterLabel(SaleFinancialStatus s) => _financialLabels[s]!;

/// Abre la hoja con todos los filtros de ventas. Devuelve los filtros nuevos
/// o `null` si se cerró sin aplicar.
///
/// - [showDateRange]: ocultar cuando la pantalla ya tiene su propio selector
///   de rango.
/// - [showFinancial]: el estado de cobro solo se ofrece a caja y admin.
Future<SalesFilters?> showSalesFilterSheet(
  BuildContext context, {
  required SalesFilters initial,
  required List<Sale> sales,
  required bool showDateRange,
  required bool showFinancial,
}) {
  return showModalBottomSheet<SalesFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SalesFilterSheet(
      initial: initial,
      sales: sales,
      showDateRange: showDateRange,
      showFinancial: showFinancial,
    ),
  );
}

class _SalesFilterSheet extends StatefulWidget {
  const _SalesFilterSheet({
    required this.initial,
    required this.sales,
    required this.showDateRange,
    required this.showFinancial,
  });

  final SalesFilters initial;
  final List<Sale> sales;
  final bool showDateRange;
  final bool showFinancial;

  @override
  State<_SalesFilterSheet> createState() => _SalesFilterSheetState();
}

class _SalesFilterSheetState extends State<_SalesFilterSheet> {
  late SalesFilters _f = widget.initial;
  late final _minCtrl = TextEditingController(
    text: widget.initial.minAmount == null ? '' : '${widget.initial.minAmount}',
  );
  late final _maxCtrl = TextEditingController(
    text: widget.initial.maxAmount == null ? '' : '${widget.initial.maxAmount}',
  );

  late final List<String> _clients = _distinct(
    widget.sales.map((s) => s.providerName.trim()),
    (a, b) => normalizeForMatch(a).compareTo(normalizeForMatch(b)),
  );
  late final List<String> _materials = _distinct(
    widget.sales.expand((s) => s.items.map((i) => i.material)),
    (a, b) => a.compareTo(b),
  );

  static List<String> _distinct(
    Iterable<String> values,
    int Function(String, String) compare,
  ) {
    final list = values.where((v) => v.isNotEmpty).toSet().toList();
    list.sort(compare);
    return list;
  }

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  void _apply() {
    final min = num.tryParse(_minCtrl.text.trim());
    final max = num.tryParse(_maxCtrl.text.trim());
    Navigator.of(context).pop(
      _f.copyWith(
        minAmount: min,
        clearMinAmount: min == null,
        maxAmount: max,
        clearMaxAmount: max == null,
      ),
    );
  }

  void _clear() {
    _minCtrl.clear();
    _maxCtrl.clear();
    setState(() => _f = SalesFilters(query: _f.query, sort: _f.sort));
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      initialDateRange: _f.range,
      helpText: 'Fechas de la venta',
      saveText: 'Aplicar',
    );
    if (picked != null) setState(() => _f = _f.copyWith(range: picked));
  }

  void _preset(DateTimeRange r) => setState(() => _f = _f.copyWith(range: r));

  Future<void> _pickClient() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _ClientPicker(clients: _clients, selected: _f.client),
    );
    if (picked != null) {
      setState(
        () => _f = picked.isEmpty
            ? _f.copyWith(clearClient: true)
            : _f.copyWith(client: picked),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = AppClock.now();
    return FilterSheetScaffold(
      title: 'Filtros de ventas',
      onClear: _clear,
      onApply: _apply,
      children: [
        const FilterSectionTitle('Entrega'),
        SegmentedButton<DeliveryFilter>(
          showSelectedIcon: false,
          segments: [
            for (final d in DeliveryFilter.values)
              ButtonSegment(value: d, label: Text(d.label)),
          ],
          selected: {_f.delivery},
          onSelectionChanged: (v) =>
              setState(() => _f = _f.copyWith(delivery: v.first)),
        ),
        const FilterSectionTitle('Estado de la venta'),
        Wrap(
          spacing: 8,
          children: [
            for (final s in SaleState.values)
              FilterChip(
                label: Text(_stateLabels[s]!),
                selected: _f.states.contains(s),
                onSelected: (on) => setState(() {
                  final next = {..._f.states};
                  on ? next.add(s) : next.remove(s);
                  _f = _f.copyWith(states: next);
                }),
              ),
          ],
        ),
        if (widget.showFinancial) ...[
          const FilterSectionTitle('Cobro'),
          Wrap(
            spacing: 8,
            children: [
              for (final s in SaleFinancialStatus.values)
                FilterChip(
                  label: Text(_financialLabels[s]!),
                  selected: _f.financial.contains(s),
                  onSelected: (on) => setState(() {
                    final next = {..._f.financial};
                    on ? next.add(s) : next.remove(s);
                    _f = _f.copyWith(financial: next);
                  }),
                ),
            ],
          ),
        ],
        const FilterSectionTitle('Cliente'),
        OutlinedButton.icon(
          onPressed: _pickClient,
          icon: const Icon(Icons.person_search_outlined),
          label: Text(_f.client ?? 'Elegir un cliente'),
        ),
        const FilterSectionTitle('Material'),
        DropdownButtonFormField<String?>(
          initialValue: _f.material,
          isExpanded: true,
          decoration: const InputDecoration(hintText: 'Todos los materiales'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Todos los materiales'),
            ),
            for (final m in _materials)
              DropdownMenuItem<String?>(value: m, child: Text(m)),
          ],
          onChanged: (v) => setState(
            () => _f = v == null
                ? _f.copyWith(clearMaterial: true)
                : _f.copyWith(material: v),
          ),
        ),
        if (widget.showDateRange) ...[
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
              ActionChip(
                label: const Text('Últimos 30 días'),
                onPressed: () => _preset(
                  DateTimeRange(
                    start: startOfDay(now.subtract(const Duration(days: 29))),
                    end: endOfDay(now),
                  ),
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
        ],
        const FilterSectionTitle('Valor de la venta'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _minCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Desde',
                  prefixText: r'$ ',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _maxCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Hasta',
                  prefixText: r'$ ',
                ),
              ),
            ),
          ],
        ),
        const FilterSectionTitle('Ordenar por'),
        DropdownButtonFormField<SalesSort>(
          initialValue: _f.sort,
          isExpanded: true,
          items: [
            for (final s in SalesSort.values)
              DropdownMenuItem(value: s, child: Text(s.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _f = _f.copyWith(sort: v));
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Diálogo con buscador para elegir un cliente entre los de las ventas.
/// Devuelve su nombre, '' para quitar el filtro, o null si se cancela.
class _ClientPicker extends StatefulWidget {
  const _ClientPicker({required this.clients, required this.selected});

  final List<String> clients;
  final String? selected;

  @override
  State<_ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends State<_ClientPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = normalizeForMatch(_q);
    final list = widget.clients
        .where((c) => q.isEmpty || normalizeForMatch(c).contains(q))
        .toList();
    return AlertDialog(
      title: const Text('Cliente'),
      content: SizedBox(
        width: 360,
        height: 380,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Buscar cliente',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('Sin coincidencias'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(list[i]),
                        selected: list[i] == widget.selected,
                        onTap: () => Navigator.pop(context, list[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.selected != null)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Quitar'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
