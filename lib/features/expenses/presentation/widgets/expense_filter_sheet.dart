import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/widgets/search_filter_header.dart';
import '../../domain/expense.dart';
import '../../domain/expense_filters.dart';

/// Hoja con todos los filtros de gastos. Devuelve los filtros nuevos o null.
Future<ExpenseFilters?> showExpenseFilterSheet(
  BuildContext context, {
  required ExpenseFilters initial,
  required List<Expense> expenses,
}) {
  return showModalBottomSheet<ExpenseFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ExpenseFilterSheet(initial: initial, expenses: expenses),
  );
}

class _ExpenseFilterSheet extends StatefulWidget {
  const _ExpenseFilterSheet({required this.initial, required this.expenses});

  final ExpenseFilters initial;
  final List<Expense> expenses;

  @override
  State<_ExpenseFilterSheet> createState() => _ExpenseFilterSheetState();
}

class _ExpenseFilterSheetState extends State<_ExpenseFilterSheet> {
  late ExpenseFilters _f = widget.initial;
  late final _minCtrl = TextEditingController(
    text: widget.initial.minAmount == null ? '' : '${widget.initial.minAmount}',
  );
  late final _maxCtrl = TextEditingController(
    text: widget.initial.maxAmount == null ? '' : '${widget.initial.maxAmount}',
  );

  List<String> _distinct(Iterable<String?> values) {
    final list = values.whereType<String>().where((v) => v.isNotEmpty).toSet().toList();
    list.sort();
    return list;
  }

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = _distinct(widget.expenses.map((e) => e.category));
    final payers = _distinct(widget.expenses.map((e) => e.paidBy));
    return FilterSheetScaffold(
      title: 'Filtros de gastos',
      onClear: () {
        _minCtrl.clear();
        _maxCtrl.clear();
        setState(() => _f = ExpenseFilters(query: _f.query));
      },
      onApply: () {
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
      },
      children: [
        const FilterSectionTitle('Foto del soporte'),
        SegmentedButton<PhotoFilter>(
          showSelectedIcon: false,
          segments: [
            for (final p in PhotoFilter.values)
              ButtonSegment(value: p, label: Text(p.label)),
          ],
          selected: {_f.photo},
          onSelectionChanged: (v) =>
              setState(() => _f = _f.copyWith(photo: v.first)),
        ),
        const FilterSectionTitle('Categoría'),
        DropdownButtonFormField<String?>(
          initialValue: _f.category,
          isExpanded: true,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Todas las categorías'),
            ),
            for (final c in categories)
              DropdownMenuItem<String?>(value: c, child: Text(c)),
          ],
          onChanged: (v) => setState(
            () => _f = v == null
                ? _f.copyWith(clearCategory: true)
                : _f.copyWith(category: v),
          ),
        ),
        const FilterSectionTitle('Quién pagó'),
        DropdownButtonFormField<String?>(
          initialValue: _f.paidBy,
          isExpanded: true,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Todos'),
            ),
            for (final p in payers)
              DropdownMenuItem<String?>(value: p, child: Text(p)),
          ],
          onChanged: (v) => setState(
            () => _f = v == null
                ? _f.copyWith(clearPaidBy: true)
                : _f.copyWith(paidBy: v),
          ),
        ),
        const FilterSectionTitle('Valor del gasto'),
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
        const SizedBox(height: 8),
      ],
    );
  }
}
