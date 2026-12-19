import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hub_button.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';
import '../../../core/utils/dates.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../data/material_entries_repository.dart';
import '../domain/material_filters.dart';
import 'widgets/material_filter_sheet.dart';
import '../domain/material_entry.dart';
import 'widgets/material_entry_card.dart';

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
    final canHours = ref.watch(currentProfileProvider.select(
      (a) => a.valueOrNull?.can(AppModule.hours) ?? false,
    ),);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de material'),
        actions: [
          const HubButton(),
          if (canHours)
            IconButton(
              tooltip: 'Control de horas',
              icon: const Icon(Icons.schedule_outlined),
              onPressed: () => context.push('/hours'),
            ),
          const NotificationsBell(),
          const ThemeModeIconButton(),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_outlined),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openMaterialRegisterSheet(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Registrar movimiento'),
      ),
      body: const MaterialSearchView(),
    );
  }
}

/// Buscador con filtros de todos los movimientos de material (ingresos y
/// salidas), lo más reciente arriba. Lo usan la pantalla de material y la
/// pestaña "Movimientos" del admin.
class MaterialSearchView extends ConsumerStatefulWidget {
  const MaterialSearchView({super.key});

  @override
  ConsumerState<MaterialSearchView> createState() =>
      _MaterialSearchViewState();
}

class _MaterialSearchViewState extends ConsumerState<MaterialSearchView> {
  MaterialFilters _filters = const MaterialFilters();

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
      if (f.range != null)
        ActiveFilter(
          label: '${formatDate(f.range!.start)} – ${formatDate(f.range!.end)}',
          onRemove: () => set(f.copyWith(clearRange: true)),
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
          final withoutMovement =
              _filters.copyWith(movement: MovementFilter.all);
          final base = all.where(withoutMovement.matches).toList();
          final results = all.where(_filters.matches).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          final inQty = results
              .where((e) => e.type == MaterialMovementType.ingreso)
              .length;
          final outQty = results.length - inQty;
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(materialHistoryProvider),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: SearchFilterHeader(
                    hint: 'Buscar en material…',
                    query: _filters.query,
                    onQueryChanged: (q) => setState(
                      () => _filters = _filters.copyWith(query: q),
                    ),
                    activeCount: _filters.activeCount,
                    active: _activeChips(),
                    onOpenFilters: () async {
                      final r = await showMaterialFilterSheet(
                        context,
                        initial: _filters,
                        entries: all,
                      );
                      if (r != null) setState(() => _filters = r);
                    },
                    onClearAll: () =>
                        setState(() => _filters = const MaterialFilters()),
                    summary: '${results.length} movimiento'
                        '${results.length == 1 ? '' : 's'} · '
                        '$inQty ingreso${inQty == 1 ? '' : 's'}, '
                        '$outQty salida${outQty == 1 ? '' : 's'}',
                    quick: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final m in MovementFilter.values)
                          Semantics(
                            button: true,
                            selected: _filters.movement == m,
                            label: '${m.label}, ${m.count(base)} movimientos',
                            excludeSemantics: true,
                            onTap: () => setState(
                              () => _filters = _filters.copyWith(movement: m),
                            ),
                            child: ChoiceChip(
                              label: Text('${m.label} (${m.count(base)})'),
                              selected: _filters.movement == m,
                              onSelected: (_) => setState(
                                () =>
                                    _filters = _filters.copyWith(movement: m),
                              ),
                            ),
                          ),
                      ],
                    ),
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
                    sliver: SliverList.separated(
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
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
