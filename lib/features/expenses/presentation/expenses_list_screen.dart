import 'package:flutter/material.dart';
import '../../../shared/widgets/view_switcher.dart';
import '../../../shared/widgets/adaptive_cards.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../admin/presentation/admin_shell.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/services/xlsx_export_service.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/range_filter_bar.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../auth/data/auth_repository.dart';
import '../data/expenses_repository.dart';
import '../domain/expense_filters.dart';
import '../domain/expense.dart';
import 'widgets/expense_card.dart';
import 'widgets/expense_filter_sheet.dart';
import '../../../shared/widgets/module_bottom_bar.dart';
import '../../../core/constants/roles.dart';

/// Gastos de bodega del rango seleccionado (por defecto el mes natural).
/// La ven admin, cajero y hours.
class ExpensesListScreen extends ConsumerStatefulWidget {
  const ExpensesListScreen({super.key});

  @override
  ConsumerState<ExpensesListScreen> createState() => _ExpensesListScreenState();
}

class _ExpensesListScreenState extends ConsumerState<ExpensesListScreen> {
  late DateTime _start;
  late DateTime _end;
  bool _exporting = false;
  ExpenseFilters _filters = const ExpenseFilters();
  ExpenseKind _kind = ExpenseKind.expense;

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _start = startOfMonth(now);
    _end = endOfMonth(now);
  }

  Future<void> _export(List<Expense> expenses) async {
    if (expenses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No hay ${_kind.plural.toLowerCase()} en el rango.'),
        ),
      );
      return;
    }
    setState(() => _exporting = true);
    try {
      await XlsxExportService.exportExpenses(
        context: context,
        expenses: expenses,
        rangeStart: _start,
        rangeEnd: _end,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar: ${friendlyError(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(
      currentProfileProvider.select((p) => p.valueOrNull?.isAdmin ?? false),
    );
    final range = ExpensesDateRange(start: _start, end: _end);
    final expensesAsync = ref.watch(expensesByRangeProvider(range));
    final all = (expensesAsync.valueOrNull ?? const <Expense>[])
        .where((e) => e.kind == _kind)
        .toList();
    final noun = _kind.singular.toLowerCase();
    final nouns = _kind.plural.toLowerCase();
    final expenses = all.where(_filters.matches).toList();
    final total = expenses.fold<num>(0, (sum, e) => sum + e.amount);
    final withoutPhoto = all.where((e) => !e.hasPhoto).length;

    return Scaffold(
      drawer: isAdmin ? adminDrawerOrNull(context, '/admin/expenses') : null,
      appBar: AppBar(
        title:
            Text(_kind == ExpenseKind.payment ? 'Pagos' : 'Gastos de bodega'),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Exportar a Excel (lo que se ve)',
              onPressed: _exporting ? null : () => _export(expenses),
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
            ),
        ],
      ),
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.expenses),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(
          _kind == ExpenseKind.payment
              ? '/expenses/new?kind=payment'
              : '/expenses/new',
        ),
        icon: const Icon(Icons.add),
        label: Text('Nuevo $noun'),
      ),
      body: CenteredContent(
        maxWidth: 1280,
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(expensesByRangeProvider(range)),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: SizedBox(
                        width: double.infinity,
                        child: ViewSwitcher<ExpenseKind>(
                          showSelectedIcon: false,
                          segments: [
                            for (final k in ExpenseKind.values)
                              ButtonSegment(value: k, label: Text(k.plural)),
                          ],
                          selected: {_kind},
                          onSelectionChanged: (v) => setState(() {
                            _kind = v.first;
                            _filters = const ExpenseFilters();
                          }),
                        ),
                      ),
                    ),
                    HeroBanner(
                      title: 'Total del rango',
                      primaryValue: formatCop(total),
                      secondary:
                          '${expenses.length} ${expenses.length == 1 ? noun : nouns}',
                      icon: Icons.receipt_long_outlined,
                    ),
                    RangeFilterBar(
                      start: _start,
                      end: _end,
                      onChanged: (r) => setState(() {
                        _start = r.start;
                        _end = r.end;
                      }),
                    ),
                    SearchFilterHeader(
                      hint: 'Buscar en $nouns…',
                      query: _filters.query,
                      onQueryChanged: (q) => setState(
                          () => _filters = _filters.copyWith(query: q),),
                      activeCount: _filters.activeCount,
                      active: [
                        if (_filters.category != null)
                          ActiveFilter(
                            label: 'Categoría: ${_filters.category}',
                            onRemove: () => setState(
                              () => _filters =
                                  _filters.copyWith(clearCategory: true),
                            ),
                          ),
                        if (_filters.paidBy != null)
                          ActiveFilter(
                            label: 'Pagó: ${_filters.paidBy}',
                            onRemove: () => setState(
                              () => _filters =
                                  _filters.copyWith(clearPaidBy: true),
                            ),
                          ),
                        if (_filters.photo != PhotoFilter.all)
                          ActiveFilter(
                            label: _filters.photo.label,
                            onRemove: () => setState(
                              () => _filters =
                                  _filters.copyWith(photo: PhotoFilter.all),
                            ),
                          ),
                        if (_filters.minAmount != null ||
                            _filters.maxAmount != null)
                          ActiveFilter(
                            label: 'Valor ${_filters.minAmount == null ? '' : 'desde ${formatCop(_filters.minAmount!)} '}'
                                    '${_filters.maxAmount == null ? '' : 'hasta ${formatCop(_filters.maxAmount!)}'}'
                                .trim(),
                            onRemove: () => setState(
                              () => _filters = _filters.copyWith(
                                clearMinAmount: true,
                                clearMaxAmount: true,
                              ),
                            ),
                          ),
                      ],
                      onOpenFilters: () async {
                        final r = await showExpenseFilterSheet(
                          context,
                          initial: _filters,
                          expenses: all,
                        );
                        if (r != null) setState(() => _filters = r);
                      },
                      onClearAll: () =>
                          setState(() => _filters = const ExpenseFilters()),
                      summary: '${expenses.length} '
                          '${expenses.length == 1 ? noun : nouns} · ${formatCop(total)}',
                      quick: withoutPhoto == 0 &&
                              _filters.photo == PhotoFilter.all
                          ? null
                          : Semantics(
                              button: true,
                              selected:
                                  _filters.photo == PhotoFilter.withoutPhoto,
                              label: 'Sin foto del soporte, $withoutPhoto '
                                  '${withoutPhoto == 1 ? noun : nouns}',
                              excludeSemantics: true,
                              onTap: () => setState(
                                () => _filters = _filters.copyWith(
                                  photo:
                                      _filters.photo == PhotoFilter.withoutPhoto
                                          ? PhotoFilter.all
                                          : PhotoFilter.withoutPhoto,
                                ),
                              ),
                              child: FilterChip(
                                avatar: const Icon(
                                    Icons.no_photography_outlined,
                                    size: 18,),
                                label: Text('Sin foto ($withoutPhoto)'),
                                selected:
                                    _filters.photo == PhotoFilter.withoutPhoto,
                                onSelected: (on) => setState(
                                  () => _filters = _filters.copyWith(
                                    photo: on
                                        ? PhotoFilter.withoutPhoto
                                        : PhotoFilter.all,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              ...expensesAsync.when(
                loading: () => [
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: SkeletonList(),
                  ),
                ],
                error: (e, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppErrorView(
                      error: e,
                      onRetry: () =>
                          ref.invalidate(expensesByRangeProvider(range)),
                    ),
                  ),
                ],
                data: (data) {
                  final byKind = data.where((e) => e.kind == _kind).toList();
                  final list = byKind.where(_filters.matches).toList();
                  if (list.isEmpty) {
                    return [
                      SliverToBoxAdapter(
                        child: EmptyState(
                          icon: byKind.isEmpty
                              ? Icons.receipt_long_outlined
                              : Icons.search_off_outlined,
                          title: byKind.isEmpty
                              ? 'Sin $nouns en este rango'
                              : 'Ningún $noun coincide',
                          message: byKind.isEmpty
                              ? 'Toca "Nuevo $noun" para registrar el primero.'
                              : 'Prueba con otra palabra o quita algún filtro.',
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      sliver: SliverAdaptiveCards(
                        itemCount: list.length,
                        itemBuilder: (context, i) => ExpenseCard(
                          expense: list[i],
                          onTap: () => context.push('/expenses/${list[i].id}'),
                        ),
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
