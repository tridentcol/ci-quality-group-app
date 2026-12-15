import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/roles.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/search_filter_header.dart';
import '../../../auth/data/auth_repository.dart';
import '../../domain/client_summary.dart';
import '../../domain/sale.dart';
import '../../domain/sales_filters.dart';
import 'client_summary_card.dart';
import 'delivery_filter_bar.dart';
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
  });

  final List<Sale> sales;
  final Future<void> Function() onRefresh;

  /// Cliente con el que se abre ya filtrado (desde "Ver historial").
  final String? initialClient;

  /// Ocultar cuando la pantalla ya tiene su propio selector de fechas.
  final bool showDateRange;

  /// Contenido fijo arriba del buscador (por ejemplo, un resumen).
  final Widget? header;

  @override
  ConsumerState<SalesSearchView> createState() => _SalesSearchViewState();
}

class _SalesSearchViewState extends ConsumerState<SalesSearchView> {
  late SalesFilters _filters = SalesFilters(client: widget.initialClient);

  Future<void> _openFilters(List<Sale> all, bool showFinancial) async {
    final result = await showSalesFilterSheet(
      context,
      initial: _filters,
      sales: all,
      showDateRange: widget.showDateRange,
      showFinancial: showFinancial,
    );
    if (result != null) setState(() => _filters = result);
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
      if (f.range != null)
        ActiveFilter(
          label: '${formatDate(f.range!.start)} – ${formatDate(f.range!.end)}',
          onRemove: () => set(f.copyWith(clearRange: true)),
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
    return '${results.length} venta${results.length == 1 ? '' : 's'} · '
        '${formatCop(total)}${qty.isEmpty ? '' : ' · $qty'}';
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.sales;
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final showFinancial =
        profile != null && (profile.isAdmin || profile.can(AppModule.cashier));

    // Los conteos de los chips rápidos parten de lo ya filtrado por el resto,
    // para que cuadren con lo que se verá al tocarlos.
    final withoutQuick = _filters
        .copyWith(delivery: DeliveryFilter.all, states: const {})
        .apply(all);
    final results = _filters.apply(all);
    final inCashCount = withoutQuick
        .where(
          (s) =>
              s.state == SaleState.generada || s.state == SaleState.enProceso,
        )
        .length;
    final cashQuick = _filters.states.length == 2 &&
        _filters.states.contains(SaleState.generada) &&
        _filters.states.contains(SaleState.enProceso);
    void toggleCash() => setState(
          () => _filters = _filters.copyWith(
            states: cashQuick
                ? const {}
                : {SaleState.generada, SaleState.enProceso},
          ),
        );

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
          SliverToBoxAdapter(
            child: SearchFilterHeader(
              hint: 'Buscar cliente, material, consecutivo…',
              query: _filters.query,
              onQueryChanged: (q) =>
                  setState(() => _filters = _filters.copyWith(query: q)),
              activeCount: _filters.activeCount,
              active: _activeChips(showFinancial),
              onOpenFilters: () => _openFilters(all, showFinancial),
              onClearAll: () =>
                  setState(() => _filters = SalesFilters(sort: _filters.sort)),
              summary: _summary(results),
              quick: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  DeliveryFilterBar(
                    sales: withoutQuick,
                    selected: _filters.delivery,
                    onChanged: (d) => setState(
                      () => _filters = _filters.copyWith(delivery: d),
                    ),
                  ),
                  if (inCashCount > 0 || cashQuick)
                    Semantics(
                      button: true,
                      selected: cashQuick,
                      label: 'Esperando caja, $inCashCount '
                          'venta${inCashCount == 1 ? '' : 's'}',
                      excludeSemantics: true,
                      onTap: toggleCash,
                      child: FilterChip(
                        avatar:
                            const Icon(Icons.point_of_sale_outlined, size: 18),
                        label: Text('Esperando caja ($inCashCount)'),
                        selected: cashQuick,
                        onSelected: (_) => toggleCash(),
                      ),
                    ),
                ],
              ),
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
              sliver: SliverList.separated(
                separatorBuilder: (_, __) => const SizedBox(height: 10),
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
