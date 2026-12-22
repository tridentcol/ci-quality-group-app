import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../expenses/data/expenses_repository.dart';
import '../../material/data/material_costs_repository.dart';
import '../../material/data/material_entries_repository.dart';
import '../../sales/data/sales_repository.dart';
import '../domain/profit_report.dart';

/// Utilidad del rango: ventas contra compras de material, gastos, pagos y
/// pérdidas del mismo rango. Solo admin puede leer los costos, así que solo él
/// la ve.
final profitReportProvider = Provider.family
    .autoDispose<AsyncValue<ProfitReport>, SalesDateRange>((ref, range) {
  final sales = ref.watch(salesByRangeProvider(range));
  final expenses = ref.watch(
    expensesByRangeProvider(
      ExpensesDateRange(start: range.start, end: range.end),
    ),
  );
  final entries = ref.watch(
    materialEntriesByRangeProvider(
      MaterialDateRange(start: range.start, end: range.end),
    ),
  );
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
      entries: entries.value ?? const [],
      costs: costs.value ?? const {},
    ),
  );
});
