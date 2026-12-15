import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../expenses/data/expenses_repository.dart';
import '../../material/data/material_costs_repository.dart';
import '../../material/data/material_entries_repository.dart';
import '../../sales/data/sales_repository.dart';
import '../domain/profit_report.dart';

/// Todos los movimientos de material de la historia: el costo promedio y las
/// existencias se calculan sobre lo acumulado, no solo sobre el rango.
final _allEntriesProvider = Provider.autoDispose((ref) {
  return ref.watch(
    materialEntriesByRangeProvider(
      MaterialDateRange(
        start: DateTime(2020),
        end: DateTime.now().add(const Duration(days: 1)),
      ),
    ),
  );
});

/// Utilidad del rango: ventas y gastos del rango, contra el costo de todo lo
/// que ha entrado. Solo admin puede leer los costos, así que solo él la ve.
final profitReportProvider = Provider.family
    .autoDispose<AsyncValue<ProfitReport>, SalesDateRange>((ref, range) {
  final sales = ref.watch(salesByRangeProvider(range));
  final expenses = ref.watch(
    expensesByRangeProvider(
      ExpensesDateRange(start: range.start, end: range.end),
    ),
  );
  final entries = ref.watch(_allEntriesProvider);
  final costs = ref.watch(materialCostsByEntryProvider);

  for (final a in [sales, expenses, entries, costs]) {
    if (a.hasError) return AsyncValue.error(a.error!, a.stackTrace!);
  }
  if (sales.isLoading ||
      expenses.isLoading ||
      entries.isLoading ||
      costs.isLoading) {
    return const AsyncValue.loading();
  }
  return AsyncValue.data(
    ProfitReport.compute(
      sales: sales.value ?? const [],
      expenses: expenses.value ?? const [],
      allEntries: entries.value ?? const [],
      costs: costs.value ?? const {},
    ),
  );
});
