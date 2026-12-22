import 'package:flutter/material.dart';
import '../../../shared/widgets/adaptive_cards.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/photo_count_badge.dart';
import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/account_menu_button.dart';
import '../../auth/data/auth_repository.dart';
import '../../admin/presentation/admin_shell.dart';
import '../../sales/domain/sale.dart';
import '../data/cashier_repository.dart';
import 'cash_close_screen.dart';
import 'sale_payments_screen.dart';
import '../../../shared/widgets/module_bottom_bar.dart';

/// Home del rol cajero (y del admin actuando como caja). Tres tabs con
/// la misma fuente de datos pero filtros distintos:
///
///   1. Pendientes — workflow no terminal (generada / en_proceso).
///   2. Deudas — procesadas con saldo + canceladas con abonos + pérdidas.
///   3. Cerradas — procesadas pagadas + canceladas limpias.
///
/// Los filtros (búsqueda + rango) viven arriba y se aplican a los 3 tabs.
class CashierHomeScreen extends ConsumerStatefulWidget {
  const CashierHomeScreen({super.key, this.openClosingTab = false});

  /// Abre directamente la pestaña "Cierre" (la usa el acceso al cierre).
  final bool openClosingTab;

  @override
  ConsumerState<CashierHomeScreen> createState() => _CashierHomeScreenState();
}

class _CashierHomeScreenState extends ConsumerState<CashierHomeScreen>
    with SingleTickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  late final TabController _tabs;

  /// La pestaña "Cierre" existe solo para quien tiene el módulo de cierre.
  late final bool _hasClosingTab;
  DateTimeRange? _range;
  bool _onlyOverdue = false;
  _DebtsSort _debtsSort = _DebtsSort.oldestFirst;

  @override
  void initState() {
    super.initState();
    _hasClosingTab = ref
            .read(currentProfileProvider)
            .valueOrNull
            ?.can(AppModule.cashClose) ??
        false;
    _tabs = TabController(
      length: _hasClosingTab ? 4 : 3,
      vsync: this,
      initialIndex: _hasClosingTab && widget.openClosingTab ? 3 : 0,
    )..addListener(() {
        if (!_tabs.indexIsChanging) setState(() {});
      });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _tabsScroll(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 520 ||
      // En pantalla ancha, pestañas compactas junto al contenido.
      MediaQuery.sizeOf(context).width >= 900 ||
      MediaQuery.textScalerOf(context).scale(14) > 16;

  /// En "Cierre" no aplican la búsqueda ni el rango de fechas de las ventas.
  bool get _onClosingTab => _hasClosingTab && _tabs.index == 3;

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      initialDateRange: _range,
      helpText: 'Filtrar por fecha de la solicitud',
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(
      currentProfileProvider.select(
        (a) => a.valueOrNull?.isAdmin ?? false,
      ),
    );
    final pending = ref.watch(salesByStatesProvider(pendingStatesQuery));
    final processed = ref.watch(salesByStatesProvider(processedStatesQuery));
    final canceled = ref.watch(salesByStatesProvider(canceledStatesQuery));

    final filter = _SalesFilter(
      query: _searchCtrl.text.trim().toLowerCase(),
      range: _range,
    );

    final pendingList = filter.apply(pending.valueOrNull ?? const [])
      ..sort((a, b) => a.date.compareTo(b.date));
    final processedList = filter.apply(processed.valueOrNull ?? const []);
    final canceledList = filter.apply(canceled.valueOrNull ?? const []);

    final debtsList = _buildDebtsList(processedList, canceledList);
    final closedList = _buildClosedList(processedList, canceledList);

    final pendingBadge = pendingList.length;
    final debtsBadge = _debtsBadgeCount(debtsList);

    return Scaffold(
      drawer: isAdmin ? adminDrawerOrNull(context, '/admin/cashier') : null,
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.cashier),
      appBar: AppBar(
        title: const Text('Caja'),
        actions: const [
          NotificationsBell(),
          AccountMenuButton(),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(_onClosingTab ? 48 : 108),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Column(
                children: [
                  if (!_onClosingTab)
                    _FilterBar(
                      searchCtrl: _searchCtrl,
                      range: _range,
                      onRangeTap: _pickRange,
                      onRangeClear: _range == null
                          ? null
                          : () => setState(() => _range = null),
                      onSearchChanged: (_) => setState(() {}),
                    ),
                  TabBar(
                    controller: _tabs,
                    // Con pantalla angosta o letra grande las 4 pestañas no caben:
                    // pasan a desplazarse en vez de montarse unas sobre otras.
                    isScrollable: _tabsScroll(context),
                    tabAlignment:
                        _tabsScroll(context) ? TabAlignment.start : null,
                    tabs: [
                      _TabLabel(label: 'Pendientes', badge: pendingBadge),
                      _TabLabel(label: 'Deudas', badge: debtsBadge),
                      const _TabLabel(label: 'Cerradas'),
                      if (_hasClosingTab) const _TabLabel(label: 'Cierre'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: CenteredContent(
        maxWidth: 1280,
        child: TabBarView(
          controller: _tabs,
          children: [
            _PendingTab(
              loading: pending.isLoading,
              error: pending.error,
              sales: pendingList,
            ),
            _DebtsTab(
              loading: processed.isLoading || canceled.isLoading,
              error: processed.error ?? canceled.error,
              sales: debtsList,
              onlyOverdue: _onlyOverdue,
              onOverdueToggled: (v) => setState(() => _onlyOverdue = v),
              sort: _debtsSort,
              onSortChanged: (v) => setState(() => _debtsSort = v),
            ),
            _ClosedTab(
              loading: processed.isLoading || canceled.isLoading,
              error: processed.error ?? canceled.error,
              sales: closedList,
            ),
            if (_hasClosingTab) const CashClosePanel(),
          ],
        ),
      ),
    );
  }

  /// Combina procesadas con saldo + canceladas con abonos + pérdidas.
  /// Las `lost` van al final para no taparse con las activas.
  List<Sale> _buildDebtsList(List<Sale> processed, List<Sale> canceled) {
    final receivables = processed.where(
      (s) =>
          s.financialStatus == SaleFinancialStatus.pending ||
          s.financialStatus == SaleFinancialStatus.partiallyPaid,
    );
    final canceledWithPayments = canceled.where((s) => s.paidAmount > 0);
    final losses = processed.where(
      (s) => s.financialStatus == SaleFinancialStatus.lost,
    );
    return [
      ...receivables,
      ...canceledWithPayments,
      ...losses,
    ];
  }

  /// Procesadas pagadas + canceladas limpias (sin abonos). Recortado a 50
  /// más recientes para no traer históricos enteros.
  List<Sale> _buildClosedList(List<Sale> processed, List<Sale> canceled) {
    final paid = processed.where(
      (s) => s.financialStatus == SaleFinancialStatus.paid,
    );
    final canceledClean = canceled.where((s) => s.paidAmount == 0);
    final merged = [...paid, ...canceledClean]
      ..sort((a, b) => b.date.compareTo(a.date));
    return merged.take(50).toList();
  }

  /// Vencidos (creditDueDate < hoy) + sin plazo y antiguos > 30 días.
  int _debtsBadgeCount(List<Sale> debts) {
    final now = AppClock.now();
    return debts.where((s) {
      if (s.outstandingBalance <= 0) return false;
      final due = s.creditDueDate;
      if (due != null) return due.isBefore(now);
      return now.difference(s.createdAt).inDays > 30;
    }).length;
  }
}

/// Estructura inmutable con el estado de filtrado actual. Vive en el
/// `build` y se descarta — no se persiste.
class _SalesFilter {
  const _SalesFilter({required this.query, required this.range});
  final String query;
  final DateTimeRange? range;

  List<Sale> apply(List<Sale> sales) {
    if (query.isEmpty && range == null) {
      return List<Sale>.from(sales);
    }
    final end = range == null
        ? null
        : DateTime(
            range!.end.year,
            range!.end.month,
            range!.end.day,
            23,
            59,
            59,
          );
    final start = range?.start;
    return sales.where((s) {
      if (query.isNotEmpty) {
        final blob = '${s.consecutive} ${s.providerName}'.toLowerCase();
        if (!blob.contains(query)) return false;
      }
      if (start != null && s.date.isBefore(start)) return false;
      if (end != null && s.date.isAfter(end)) return false;
      return true;
    }).toList();
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.searchCtrl,
    required this.range,
    required this.onRangeTap,
    required this.onRangeClear,
    required this.onSearchChanged,
  });

  final TextEditingController searchCtrl;
  final DateTimeRange? range;
  final VoidCallback onRangeTap;
  final VoidCallback? onRangeClear;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rangeLabel = range == null
        ? 'Rango de fecha'
        : '${formatDate(range!.start)} – ${formatDate(range!.end)}';
    final narrow = MediaQuery.sizeOf(context).width < 480;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: searchCtrl,
                  onChanged: onSearchChanged,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Consecutivo o cliente',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              searchCtrl.clear();
                              onSearchChanged('');
                            },
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 0,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // En celular el buscador necesita todo el ancho: el rango pasa a un
              // icono y, si hay uno elegido, su chip va debajo.
              if (narrow)
                IconButton.filledTonal(
                  tooltip: 'Rango de fecha',
                  onPressed: onRangeTap,
                  icon: const Icon(Icons.event_outlined),
                )
              else
                InputChip(
                  avatar: const Icon(Icons.event_outlined, size: 18),
                  label: Text(
                    rangeLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                  onPressed: onRangeTap,
                  onDeleted: onRangeClear,
                ),
            ],
          ),
          if (narrow && range != null)
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                avatar: const Icon(Icons.event_outlined, size: 18),
                label: Text(rangeLabel, style: theme.textTheme.bodySmall),
                onPressed: onRangeTap,
                onDeleted: onRangeClear,
              ),
            ),
        ],
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.label, this.badge});
  final String label;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (badge != null && badge! > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              constraints: const BoxConstraints(minWidth: 20),
              alignment: Alignment.center,
              child: Text(
                badge! > 99 ? '99+' : '$badge',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _DebtsSort { oldestFirst, highestAmountFirst }

class _PendingTab extends StatelessWidget {
  const _PendingTab({
    required this.loading,
    required this.error,
    required this.sales,
  });

  final bool loading;
  final Object? error;
  final List<Sale> sales;

  @override
  Widget build(BuildContext context) {
    if (loading && sales.isEmpty) return const SkeletonList();
    if (error != null) return AppErrorView(error: error!);
    if (sales.isEmpty) {
      return const EmptyState(
        icon: Icons.inbox_outlined,
        title: 'Sin solicitudes pendientes',
        message: 'Las solicitudes nuevas aparecen aquí.',
      );
    }
    return AdaptiveCardList(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
      itemCount: sales.length,
      itemBuilder: (context, i) => _CashierSaleCard(
        sale: sales[i],
        onTap: () => context.push('/cashier/${sales[i].id}'),
      ),
    );
  }
}

class _DebtsTab extends StatelessWidget {
  const _DebtsTab({
    required this.loading,
    required this.error,
    required this.sales,
    required this.onlyOverdue,
    required this.onOverdueToggled,
    required this.sort,
    required this.onSortChanged,
  });

  final bool loading;
  final Object? error;
  final List<Sale> sales;
  final bool onlyOverdue;
  final ValueChanged<bool> onOverdueToggled;
  final _DebtsSort sort;
  final ValueChanged<_DebtsSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    if (loading && sales.isEmpty) return const SkeletonList();
    if (error != null) return AppErrorView(error: error!);

    final now = AppClock.now();
    final overdueCount = sales
        .where(
          (s) =>
              s.outstandingBalance > 0 &&
              s.creditDueDate != null &&
              s.creditDueDate!.isBefore(now),
        )
        .length;

    var visible = sales;
    if (onlyOverdue) {
      visible = visible
          .where(
            (s) =>
                s.outstandingBalance > 0 &&
                s.creditDueDate != null &&
                s.creditDueDate!.isBefore(now),
          )
          .toList();
    }
    // Ordenamiento por antigüedad o por monto. Las pérdidas se mantienen
    // al final del bloque general (ya vienen así desde _buildDebtsList),
    // así que solo ordenamos dentro del bloque "activos".
    final activos = <Sale>[];
    final perdidas = <Sale>[];
    for (final s in visible) {
      if (s.financialStatus == SaleFinancialStatus.lost) {
        perdidas.add(s);
      } else {
        activos.add(s);
      }
    }
    activos.sort(
      (a, b) => switch (sort) {
        _DebtsSort.oldestFirst => a.date.compareTo(b.date),
        _DebtsSort.highestAmountFirst =>
          b.outstandingBalance.compareTo(a.outstandingBalance),
      },
    );
    visible = [...activos, ...perdidas];

    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.payments_outlined,
        title: onlyOverdue ? 'Sin deudas vencidas' : 'Sin deudas activas',
        message: onlyOverdue
            ? 'Ningún cliente con plazo vencido.'
            : 'Las ventas con saldo pendiente aparecen aquí.',
      );
    }

    bool isReceivable(Sale s) =>
        s.state == SaleState.procesada &&
        s.outstandingBalance > 0 &&
        s.financialStatus != SaleFinancialStatus.lost;
    final receivables = sales.where(isReceivable).toList();
    final overdueTotal = receivables
        .where(
          (s) => s.creditDueDate != null && s.creditDueDate!.isBefore(now),
        )
        .fold<num>(0, (a, s) => a + s.outstandingBalance);

    return AdaptiveCardList(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 80),
      header: Column(
        children: [
          _DebtsSummary(
            total: receivables.fold<num>(0, (a, s) => a + s.outstandingBalance),
            count: receivables.length,
            overdueTotal: overdueTotal,
            overdueCount: overdueCount,
          ),
          if (overdueCount > 0)
            _OverdueBanner(
              count: overdueCount,
              onlyOverdue: onlyOverdue,
              onToggle: onOverdueToggled,
            ),
          _DebtsToolbar(sort: sort, onChanged: onSortChanged),
        ],
      ),
      itemCount: visible.length,
      itemBuilder: (context, i) => _CashierSaleCard(
        sale: visible[i],
        onTap: () => context.push('/cashier/${visible[i].id}'),
      ),
    );
  }
}

/// Total por cobrar y cuánto de eso ya venció, siempre a la vista arriba de la
/// lista (respeta la búsqueda y el rango de fechas activos).
class _DebtsSummary extends StatelessWidget {
  const _DebtsSummary({
    required this.total,
    required this.count,
    required this.overdueTotal,
    required this.overdueCount,
  });

  final num total;
  final int count;
  final num overdueTotal;
  final int overdueCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget block(String label, num value, String detail, {bool alert = false}) {
      return Expanded(
        child: Semantics(
          container: true,
          label: '$label ${formatCop(value)}, $detail',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatCop(value),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: alert ? theme.colorScheme.error : null,
                    ),
                  ),
                ),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              block(
                'Por cobrar',
                total,
                '$count ${count == 1 ? 'venta' : 'ventas'}',
              ),
              const SizedBox(width: 12),
              block(
                'Vencido',
                overdueTotal,
                overdueCount == 0
                    ? 'Nada vencido'
                    : '$overdueCount ${overdueCount == 1 ? 'venta' : 'ventas'}',
                alert: overdueCount > 0,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClosedTab extends StatelessWidget {
  const _ClosedTab({
    required this.loading,
    required this.error,
    required this.sales,
  });

  final bool loading;
  final Object? error;
  final List<Sale> sales;

  @override
  Widget build(BuildContext context) {
    if (loading && sales.isEmpty) return const SkeletonList();
    if (error != null) return AppErrorView(error: error!);
    if (sales.isEmpty) {
      return const EmptyState(
        icon: Icons.task_alt_outlined,
        title: 'Sin solicitudes cerradas',
        message: 'Las ventas pagadas o canceladas aparecen aquí.',
      );
    }
    return AdaptiveCardList(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
      itemCount: sales.length,
      itemBuilder: (context, i) => _CashierSaleCard(
        sale: sales[i],
        onTap: () => context.push('/cashier/${sales[i].id}'),
      ),
    );
  }
}

class _OverdueBanner extends StatelessWidget {
  const _OverdueBanner({
    required this.count,
    required this.onlyOverdue,
    required this.onToggle,
  });

  final int count;
  final bool onlyOverdue;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amber = theme.brightness == Brightness.dark
        ? const Color(0xFFFFC857)
        : const Color(0xFFE6A100);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_outlined, color: amber, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$count deuda${count == 1 ? '' : 's'} con plazo vencido.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          FilterChip(
            label: const Text('Solo vencidas'),
            selected: onlyOverdue,
            onSelected: onToggle,
          ),
        ],
      ),
    );
  }
}

class _DebtsToolbar extends StatelessWidget {
  const _DebtsToolbar({required this.sort, required this.onChanged});

  final _DebtsSort sort;
  final ValueChanged<_DebtsSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          const Icon(Icons.sort, size: 18),
          const SizedBox(width: 8),
          DropdownButton<_DebtsSort>(
            value: sort,
            underline: const SizedBox.shrink(),
            isDense: true,
            items: const [
              DropdownMenuItem(
                value: _DebtsSort.oldestFirst,
                child: Text('Más antiguas primero'),
              ),
              DropdownMenuItem(
                value: _DebtsSort.highestAmountFirst,
                child: Text('Mayor saldo primero'),
              ),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

/// Tarjeta especializada para los listados de caja. Muestra el estado
/// del workflow + el estado financiero en pills compactas para que el
/// cajero pueda escanear rápido sin abrir el detalle.
class _CashierSaleCard extends ConsumerWidget {
  const _CashierSaleCard({required this.sale, required this.onTap});
  final Sale sale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canCollect = sale.outstandingBalance > 0 &&
        sale.state != SaleState.cancelada &&
        sale.financialStatus != SaleFinancialStatus.lost;
    final material = sale.materialVariant != null
        ? '${sale.material} · ${sale.materialVariant}'
        : sale.material;
    final isOverdue = sale.outstandingBalance > 0 &&
        sale.creditDueDate != null &&
        sale.creditDueDate!.isBefore(AppClock.now());
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            sale.consecutive,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _StatePillMini(state: sale.state),
                        // Antes de procesarse no hay nada cobrado: el estado
                        // de pago ("Pendiente") repetiría lo que ya dice la
                        // pestaña, así que solo se muestra desde procesada.
                        if (sale.state == SaleState.procesada ||
                            sale.state == SaleState.cancelada)
                          _FinancialPillMini(status: sale.financialStatus),
                        if (sale.photoUrls.isNotEmpty)
                          PhotoCountBadge(count: sale.photoUrls.length),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatDate(sale.date),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                      Text(
                        formatTime(sale.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (sale.isDelegationPrepaid) ...[
                const SizedBox(height: 8),
                _DelegationPrepaidChip(sale: sale),
              ],
              const SizedBox(height: 10),
              Text(
                sale.providerName,
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                material,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _Metric(
                      label: 'Saldo',
                      value: formatCop(sale.outstandingBalance),
                      emphasized: sale.outstandingBalance > 0,
                      large: true,
                    ),
                  ),
                  if (canCollect) ...[
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                      ),
                      onPressed: () {
                        final actor =
                            ref.read(currentProfileProvider).valueOrNull;
                        if (actor == null) return;
                        showRegisterPaymentSheet(context, ref, sale, actor);
                      },
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Cobrar'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Total ${formatCop(sale.totalValue)} · '
                'Pagado ${formatCop(sale.paidAmount)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              if (isOverdue || sale.creditDueDate != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.event_busy_outlined,
                      size: 14,
                      color: isOverdue
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurface.withValues(alpha: 0.72),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isOverdue
                          ? 'Vencida el ${formatDate(sale.creditDueDate!)}'
                          : 'Plazo: ${formatDate(sale.creditDueDate!)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isOverdue
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.emphasized = false,
    this.large = false,
  });
  final String label;
  final String value;
  final bool emphasized;

  /// El dato principal de la tarjeta (el saldo): más grande que el resto.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: (large
                    ? theme.textTheme.titleLarge
                    : theme.textTheme.bodyMedium)
                ?.copyWith(
              fontWeight:
                  emphasized || large ? FontWeight.w700 : FontWeight.w500,
              color: emphasized ? theme.colorScheme.error : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatePillMini extends StatelessWidget {
  const _StatePillMini({required this.state});
  final SaleState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, label) = switch (state) {
      SaleState.generada => (const Color(0xFFE6A100), 'Generada'),
      SaleState.enProceso => (theme.colorScheme.primary, 'En proceso'),
      SaleState.procesada => (const Color(0xFF2E7D32), 'Procesada'),
      SaleState.cancelada => (
          theme.colorScheme.onSurface.withValues(alpha: 0.72),
          'Cancelada',
        ),
    };
    return _Pill(color: color, label: label);
  }
}

class _FinancialPillMini extends StatelessWidget {
  const _FinancialPillMini({required this.status});
  final SaleFinancialStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, label) = switch (status) {
      SaleFinancialStatus.pending => (
          theme.colorScheme.onSurface.withValues(alpha: 0.72),
          'Pendiente',
        ),
      SaleFinancialStatus.partiallyPaid => (
          const Color(0xFFE6A100),
          'Parcial',
        ),
      SaleFinancialStatus.paid => (const Color(0xFF2E7D32), 'Pagada'),
      SaleFinancialStatus.lost => (theme.colorScheme.error, 'Pérdida'),
    };
    return _Pill(color: color, label: label);
  }
}

/// Chip naranja para señalar que la venta llegó pre-cobrada por sales
/// vía el modo delegación caja. Le dice al cajero "esto no lo cargás,
/// solo verificás". La etiqueta detalla si fue pago total o parcial.
class _DelegationPrepaidChip extends StatelessWidget {
  const _DelegationPrepaidChip({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFE6A100);
    final isPartial = sale.outstandingBalance > 0;
    final label = isPartial
        ? 'Bajo delegación · Pagado parcial'
        : 'Bajo delegación · Pagado';
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.payments_outlined, size: 12, color: accent),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    // En modo oscuro el color base queda muy opaco sobre el fondo: se aclara.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textColor = dark ? Color.lerp(color, Colors.white, 0.55)! : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
