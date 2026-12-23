import 'package:flutter/material.dart';
import '../../../shared/widgets/adaptive_cards.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/pending_delivery_banner.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/account_menu_button.dart';
import '../../../shared/widgets/range_filter_bar.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../data/material_entries_repository.dart';
import '../domain/material_filters.dart';
import 'widgets/material_filter_sheet.dart';
import '../domain/material_entry.dart';
import 'widgets/material_entry_card.dart';
import '../../../shared/widgets/module_bottom_bar.dart';

/// Hoja para elegir qué movimiento registrar (ingreso o salida).
Future<void> openMaterialRegisterSheet(BuildContext context) async {
  final type = await showModalBottomSheet<MaterialMovementType>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.call_received_outlined),
            title: const Text('Registrar ingreso'),
            subtitle: const Text('Material que llega de un proveedor'),
            onTap: () => Navigator.pop(ctx, MaterialMovementType.ingreso),
          ),
          ListTile(
            leading: const Icon(Icons.call_made_outlined),
            title: const Text('Registrar salida'),
            subtitle: const Text('Material que sale hacia un cliente'),
            onTap: () => Navigator.pop(ctx, MaterialMovementType.salida),
          ),
        ],
      ),
    ),
  );
  if (type != null && context.mounted) {
    context.push('/material/new', extra: type);
  }
}

/// Pantalla operativa del control de material: lista de movimientos
/// recientes (ingreso Y salida) + registrar uno nuevo. Mismo rol que ve
/// `/hours` (más admin) — ver `docs/data-model.md` → tabla de roles.
class MaterialHomeScreen extends ConsumerWidget {
  const MaterialHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de material'),
        actions: const [
          NotificationsBell(),
          AccountMenuButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openMaterialRegisterSheet(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Registrar movimiento'),
      ),
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.material),
      body: const CenteredContent(
        maxWidth: 1280,
        child: MaterialSearchView(),
      ),
    );
  }
}

/// Buscador con filtros de todos los movimientos de material (ingresos y
/// salidas), lo más reciente arriba. Lo usan la pantalla de material y la
/// pestaña "Movimientos" del admin.
class MaterialSearchView extends ConsumerStatefulWidget {
  const MaterialSearchView({super.key, this.initialPending = false});

  /// Abre ya filtrada en las salidas pendientes de entrega, de cualquier fecha.
  final bool initialPending;

  @override
  ConsumerState<MaterialSearchView> createState() => _MaterialSearchViewState();
}

class _MaterialSearchViewState extends ConsumerState<MaterialSearchView> {
  /// Arranca en hoy; el resto de fechas se elige desde los filtros.
  late MaterialFilters _filters = widget.initialPending
      ? const MaterialFilters(movement: MovementFilter.pending)
      : MaterialFilters(range: todayRange());

  bool get _rangeIsToday =>
      _filters.range != null &&
      matchedRangePreset(_filters.range!.start, _filters.range!.end) ==
          RangePreset.today;

  List<ActiveFilter> _activeChips() {
    final f = _filters;
    void set(MaterialFilters n) => setState(() => _filters = n);
    return [
      if (f.movement != MovementFilter.all)
        ActiveFilter(
          label: f.movement.label,
          onRemove: () => set(f.copyWith(movement: MovementFilter.all)),
        ),
      if (f.origin != OriginFilter.all)
        ActiveFilter(
          label: 'Origen: ${f.origin.label}',
          onRemove: () => set(f.copyWith(origin: OriginFilter.all)),
        ),
      if (f.material != null)
        ActiveFilter(
          label: 'Material: ${f.material}',
          onRemove: () => set(f.copyWith(clearMaterial: true)),
        ),
      if (f.counterparty != null)
        ActiveFilter(
          label: f.counterparty!,
          onRemove: () => set(f.copyWith(clearCounterparty: true)),
        ),
      if (!_rangeIsToday)
        ActiveFilter(
          label: f.range == null
              ? 'Todas las fechas'
              : rangeLabel(f.range!.start, f.range!.end),
          onRemove: () => set(f.copyWith(range: todayRange())),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(materialHistoryProvider);

    return entriesAsync.when(
      loading: () => const SkeletonList(),
      error: (e, _) => AppErrorView(
        error: e,
        onRetry: () => ref.invalidate(materialHistoryProvider),
      ),
      data: (all) {
        final results = all.where(_filters.matches).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final pendingCount = all.where((e) => e.isPending).length;
        final inQty =
            results.where((e) => e.type == MaterialMovementType.ingreso).length;
        final outQty = results.length - inQty;
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(materialHistoryProvider),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (pendingCount > 0 &&
                  _filters.movement != MovementFilter.pending)
                SliverToBoxAdapter(
                  child: PendingDeliveryBanner(
                    label: pendingCount == 1
                        ? '1 salida pendiente de entrega'
                        : '$pendingCount salidas pendientes de entrega',
                    onTap: () => setState(
                      () => _filters = const MaterialFilters(
                        movement: MovementFilter.pending,
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: SearchFilterHeader(
                  hint: 'Buscar en material…',
                  query: _filters.query,
                  onQueryChanged: (q) => setState(
                    () => _filters = _filters.copyWith(query: q),
                  ),
                  activeCount: _filters.activeCount - (_rangeIsToday ? 1 : 0),
                  active: _activeChips(),
                  onOpenFilters: () async {
                    final r = await showMaterialFilterSheet(
                      context,
                      initial: _filters,
                      entries: all,
                    );
                    if (r != null) setState(() => _filters = r);
                  },
                  onClearAll: () => setState(
                    () => _filters = MaterialFilters(range: todayRange()),
                  ),
                  summary:
                      '${_filters.range == null ? '' : '${rangeLabel(_filters.range!.start, _filters.range!.end)} · '}'
                      '${results.length} movimiento'
                      '${results.length == 1 ? '' : 's'} · '
                      '$inQty ingreso${inQty == 1 ? '' : 's'}, '
                      '$outQty salida${outQty == 1 ? '' : 's'}',
                ),
              ),
              if (results.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: all.isEmpty
                        ? Icons.inventory_2_outlined
                        : Icons.search_off_outlined,
                    title: all.isEmpty
                        ? 'Sin movimientos registrados'
                        : 'Ningún movimiento coincide',
                    message: all.isEmpty
                        ? 'Toca "Registrar movimiento" para cargar el primero.'
                        : 'Prueba con otra palabra o quita algún filtro.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  sliver: SliverAdaptiveCards(
                    itemCount: results.length,
                    itemBuilder: (context, i) => MaterialEntryCard(
                      entry: results[i],
                      onTap: () => context.push('/material/${results[i].id}'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
