import 'package:flutter/material.dart';
import '../../../../shared/widgets/adaptive_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/roles.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/pending_delivery_banner.dart';
import '../../../../shared/widgets/range_filter_bar.dart';
import '../../../../shared/widgets/search_filter_header.dart';
import '../../../auth/data/auth_repository.dart';
import '../../domain/client_summary.dart';
import '../../domain/sale.dart';
import '../../domain/sales_filters.dart';
import 'client_summary_card.dart';
import 'sale_card.dart';
import 'sales_filter_sheet.dart';

/// Buscador de ventas con filtros arriba y resultados debajo, de la más
/// reciente a la más antigua. Lo usan el inicio de ventas (todo el historial)
/// y la lista del admin (el rango elegido): escribir un cliente, un material
/// o un consecutivo, o afinar con los filtros (estado, entrega, cobro,
/// fechas, valor…). Si la búsqueda deja a un solo cliente, arriba aparece su
/// resumen con todo su historial.
class SalesSearchView extends ConsumerStatefulWidget {
  const SalesSearchView({
    super.key,
    required this.sales,
    required this.onRefresh,
    this.initialClient,
    this.showDateRange = true,
    this.header,
    this.range,
    this.onRangeChanged,
  });

  final List<Sale> sales;
  final Future<void> Function() onRefresh;

  /// Cliente con el que se abre ya filtrado (desde "Ver historial").
  final String? initialClient;

  /// Ocultar cuando la pantalla ya tiene su propio selector de fechas.
  final bool showDateRange;

  /// Contenido fijo arriba del buscador (por ejemplo, un resumen).
  final Widget? header;

  /// Si la pantalla trae las ventas ya recortadas a un rango (el admin las pide
  /// por rango), ese rango se cambia desde la hoja de filtros mediante
  /// [onRangeChanged]. Sin esto el rango se filtra aquí mismo.
  final DateTimeRange? range;
  final ValueChanged<DateTimeRange>? onRangeChanged;

  @override
  ConsumerState<SalesSearchView> createState() => _SalesSearchViewState();
}

class _SalesSearchViewState extends ConsumerState<SalesSearchView> {
  /// Arranca en hoy; con un cliente elegido ("Ver historial") se ve todo su
  /// historial.
  late SalesFilters _filters = _defaults();

  bool get _external => widget.onRangeChanged != null;

  SalesFilters _defaults({SalesSort sort = SalesSort.recent}) => SalesFilters(
        client: widget.initialClient,
        sort: sort,
        range: widget.initialClient == null && !_external
            ? todayRange()
            : null,
      );

  DateTimeRange? get _currentRange =>
      _external ? widget.range : _filters.range;

  bool get _rangeIsToday {
    final r = _currentRange;
    return r != null &&
        matchedRangePreset(r.start, r.end) == RangePreset.today;
  }

  void _resetRange() {
    if (_external) {
      widget.onRangeChanged!(todayRange());
    } else {
      setState(() => _filters = _filters.copyWith(range: todayRange()));
    }
  }

  Future<void> _openFilters(List<Sale> all, bool showFinancial) async {
    final initial = _external && widget.range != null
        ? _filters.copyWith(range: widget.range)
        : _filters;
    final result = await showSalesFilterSheet(
      context,
      initial: initial,
      sales: all,
      showDateRange: widget.showDateRange,
      showFinancial: showFinancial,
      allowAllDates: !_external,
    );
    if (result == null) return;
    if (_external) {
      final r = result.range;
      setState(() => _filters = result.copyWith(clearRange: true));
      if (r != null) widget.onRangeChanged!(r);
    } else {
      setState(() => _filters = result);
    }
  }

  List<ActiveFilter> _activeChips(bool showFinancial) {
    final f = _filters;
    void set(SalesFilters next) => setState(() => _filters = next);
    return [
      if (f.delivery != DeliveryFilter.all)
        ActiveFilter(
          label: 'Entrega: ${f.delivery.label}',
          onRemove: () => set(f.copyWith(delivery: DeliveryFilter.all)),
        ),
      for (final s in f.states)
        ActiveFilter(
          label: stateFilterLabel(s),
          onRemove: () => set(f.copyWith(states: {...f.states}..remove(s))),
        ),
      if (showFinancial)
        for (final s in f.financial)
          ActiveFilter(
            label: financialFilterLabel(s),
            onRemove: () =>
                set(f.copyWith(financial: {...f.financial}..remove(s))),
          ),
      if (f.client != null)
        ActiveFilter(
          label: 'Cliente: ${f.client}',
          onRemove: () => set(f.copyWith(clearClient: true)),
        ),
      if (f.material != null)
        ActiveFilter(
          label: 'Material: ${f.material}',
          onRemove: () => set(f.copyWith(clearMaterial: true)),
        ),
      if (!_rangeIsToday && widget.showDateRange)
        ActiveFilter(
          label: _currentRange == null
              ? 'Todas las fechas'
              : rangeLabel(_currentRange!.start, _currentRange!.end),
          onRemove: _resetRange,
        ),
      if (f.minAmount != null || f.maxAmount != null)
        ActiveFilter(
          label: 'Valor ${f.minAmount == null ? '' : 'desde ${formatCop(f.minAmount!)} '}'
              '${f.maxAmount == null ? '' : 'hasta ${formatCop(f.maxAmount!)}'}'
              .trim(),
          onRemove: () =>
              set(f.copyWith(clearMinAmount: true, clearMaxAmount: true)),
        ),
    ];
  }

  String _summary(List<Sale> results) {
    final active = results.where((s) => s.state != SaleState.cancelada);
    final total = active.fold<num>(0, (a, s) => a + s.totalValue);
    final byUnit = <String, num>{};
    for (final s in active) {
      for (final i in s.items) {
        byUnit[i.unit] = (byUnit[i.unit] ?? 0) + i.quantity;
      }
    }
    final qty = byUnit.entries
        .map((e) => '${formatQuantity(e.value)} ${e.key.toLowerCase()}')
        .join(' + ');
    final r = _currentRange;
    final when = r == null ? '' : '${rangeLabel(r.start, r.end)} · ';
    return '$when${results.length} venta${results.length == 1 ? '' : 's'} · '
        '${formatCop(total)}${qty.isEmpty ? '' : ' · $qty'}';
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.sales;
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final showFinancial =
        profile != null && (profile.isAdmin || profile.can(AppModule.cashier));

    final results = _filters.apply(all);
    final pendingDeliveries =
        all.where((s) => DeliveryFilter.pending.matches(s)).length;

    // Un solo cliente en los resultados → su resumen e historial.
    final clients =
        results.map((s) => s.providerName.trim().toLowerCase()).toSet();
    ClientSummary? clientCard;
    if (clients.length == 1 && !_filters.isEmpty) {
      clientCard = ClientSummary.fromSales(
        all.where((s) => s.providerName.trim().toLowerCase() == clients.first),
      ).firstOrNull;
    }

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (widget.header != null) SliverToBoxAdapter(child: widget.header),
          if (pendingDeliveries > 0 &&
              _filters.delivery != DeliveryFilter.pending)
            SliverToBoxAdapter(
              child: PendingDeliveryBanner(
                label: pendingDeliveries == 1
                    ? '1 venta con entrega pendiente'
                    : '$pendingDeliveries ventas con entrega pendiente',
                onTap: () => setState(
                  () => _filters = _filters.copyWith(
                    delivery: DeliveryFilter.pending,
                    clearRange: !_external,
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: SearchFilterHeader(
              hint: 'Buscar en ventas…',
              query: _filters.query,
              onQueryChanged: (q) =>
                  setState(() => _filters = _filters.copyWith(query: q)),
              activeCount: _filters.activeCount -
                  (widget.showDateRange && _filters.range != null && _rangeIsToday
                      ? 1
                      : 0),
              active: _activeChips(showFinancial),
              onOpenFilters: () => _openFilters(all, showFinancial),
              onClearAll: () {
                setState(() => _filters = _defaults(sort: _filters.sort));
                if (_external) widget.onRangeChanged!(todayRange());
              },
              summary: _summary(results),
            ),
          ),
          if (clientCard != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverToBoxAdapter(
                child: ClientSummaryCard(
                  client: clientCard,
                  showFinancial: showFinancial,
                ),
              ),
            ),
          if (results.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: all.isEmpty
                    ? Icons.receipt_long_outlined
                    : Icons.search_off_outlined,
                title: all.isEmpty
                    ? 'Sin ventas todavía'
                    : 'Ninguna venta coincide',
                message: all.isEmpty
                    ? 'Empieza con la primera venta del día.'
                    : 'Prueba con otra palabra o quita algún filtro.',
                actionLabel: all.isEmpty ? 'Registrar primera venta' : null,
                onAction:
                    all.isEmpty ? () => context.push('/sales/new') : null,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              sliver: SliverAdaptiveCards(
                itemCount: results.length,
                itemBuilder: (context, i) => SaleCard(
                  sale: results[i],
                  onTap: () => context.push('/sales/${results[i].id}'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
