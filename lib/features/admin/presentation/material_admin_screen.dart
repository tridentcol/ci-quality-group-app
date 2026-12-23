import 'package:flutter/material.dart';
import '../../../shared/widgets/view_switcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/pending_delivery_banner.dart';
import '../../../shared/widgets/range_filter_bar.dart';
import '../../material/data/material_entries_repository.dart';
import '../../material/data/material_metrics.dart';
import '../../material/domain/material_entry.dart';
import '../../material/presentation/material_home_screen.dart';
import 'admin_shell.dart';

enum _MaterialView { ingresos, salidas }

/// Dashboard de gerencia del control de material: totales del rango,
/// desglosados en ingreso y salida por separado (ambos independientes
/// de `sales`). Arriba siempre se ve el comparativo "entró vs. salió"
/// (lo que pidió Carlos: "de un vistazo"). Dos vistas, para no apilar el
/// resumen con la lista: "Resumen" (totales y desglose por empresa y por
/// material) y "Movimientos" (buscador con filtros de ingresos y salidas).
class MaterialAdminScreen extends ConsumerStatefulWidget {
  const MaterialAdminScreen({super.key});

  @override
  ConsumerState<MaterialAdminScreen> createState() =>
      _MaterialAdminScreenState();
}

class _MaterialAdminScreenState extends ConsumerState<MaterialAdminScreen> {
  late DateTime _start;
  late DateTime _end;
  _MaterialView _view = _MaterialView.ingresos;
  bool _movements = false;
  bool _openPending = false;

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _start = startOfDay(now);
    _end = endOfDay(now);
  }

  @override
  Widget build(BuildContext context) {
    final range = MaterialDateRange(start: _start, end: _end);
    final entriesAsync = ref.watch(materialEntriesByRangeProvider(range));
    final pendingCount = (ref.watch(materialHistoryProvider).valueOrNull ??
            const <MaterialEntry>[])
        .where((e) => e.isPending)
        .length;

    return Scaffold(
      drawer: adminDrawerOrNull(context, '/admin/material'),
      appBar: AppBar(title: const Text('Control de material')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openMaterialRegisterSheet(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Registrar movimiento'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: ViewSwitcher<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.bar_chart_outlined),
                    label: Text('Resumen'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.list_alt_outlined),
                    label: Text('Movimientos'),
                  ),
                ],
                selected: {_movements},
                onSelectionChanged: (v) => setState(() {
                  _movements = v.first;
                  _openPending = false;
                }),
              ),
            ),
          ),
          if (_movements)
            Expanded(
              child: MaterialSearchView(
                key: ValueKey('mov-$_openPending'),
                initialPending: _openPending,
              ),
            )
          else ...[
            if (pendingCount > 0)
              PendingDeliveryBanner(
                label: pendingCount == 1
                    ? '1 salida pendiente de entrega'
                    : '$pendingCount salidas pendientes de entrega',
                onTap: () => setState(() {
                  _openPending = true;
                  _movements = true;
                }),
              ),
            RangeFilterBar(
              start: _start,
              end: _end,
              onChanged: (r) => setState(() {
                _start = r.start;
                _end = r.end;
              }),
            ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => AppErrorView(error: e),
                data: (entries) {
                  final ingresoEntries = entries
                      .where((e) => e.type == MaterialMovementType.ingreso)
                      .toList();
                  final salidaEntries = entries
                      .where((e) => e.type == MaterialMovementType.salida)
                      .toList();
                  final ingresoMetrics =
                      MaterialMetrics.compute(ingresoEntries);
                  final salidaMetrics = MaterialMetrics.compute(salidaEntries);
                  const ingresoColor = Color(0xFF2E7D32);
                  const salidaColor = AppColors.warning;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      // Las dos tarjetas son el selector: la elegida se resalta y
                      // abajo se ve su detalle. Sin segundo interruptor.
                      LayoutBuilder(
                        builder: (context, c) {
                          final entro = _FlowCard(
                            label: 'Entró',
                            icon: Icons.call_received_outlined,
                            color: ingresoColor,
                            metrics: ingresoMetrics,
                            selected: _view == _MaterialView.ingresos,
                            onTap: () => setState(
                              () => _view = _MaterialView.ingresos,
                            ),
                          );
                          final salio = _FlowCard(
                            label: 'Salió',
                            icon: Icons.call_made_outlined,
                            color: salidaColor,
                            metrics: salidaMetrics,
                            selected: _view == _MaterialView.salidas,
                            onTap: () => setState(
                              () => _view = _MaterialView.salidas,
                            ),
                          );
                          if (c.maxWidth >= 600) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: entro),
                                const SizedBox(width: 12),
                                Expanded(child: salio),
                              ],
                            );
                          }
                          return Column(
                            children: [entro, const SizedBox(height: 10), salio],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_view == _MaterialView.ingresos)
                        _MaterialSection(
                          title: 'Ingresos',
                          counterpartyLabel: 'Proveedor',
                          metrics: ingresoMetrics,
                          accent: ingresoColor,
                        )
                      else
                        _MaterialSection(
                          title: 'Salidas',
                          counterpartyLabel: 'Cliente',
                          metrics: salidaMetrics,
                          accent: salidaColor,
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Total de un sentido del flujo (entró / salió). Cada unidad va en su propia
/// línea con letra normal: nada de encoger el texto para que quepan varias.
class _FlowCard extends StatelessWidget {
  const _FlowCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.metrics,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final MaterialMetrics metrics;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final units = metrics.quantityByUnit.keys.toList()..sort();
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, ${_formatByUnit(metrics.quantityByUnit)}, '
          '${metrics.entryCount} registros',
      excludeSemantics: true,
      onTap: onTap,
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? color : theme.colorScheme.outline,
            width: selected ? 2 : 1,
          ),
        ),
        color: selected ? color.withValues(alpha: 0.08) : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${metrics.entryCount} '
                      '${metrics.entryCount == 1 ? 'registro' : 'registros'}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.check_circle, size: 20, color: color),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                if (units.isEmpty)
                  Text('Sin movimientos', style: theme.textTheme.bodyMedium)
                else
                  for (final u in units)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: formatQuantity(metrics.quantityByUnit[u]!),
                              style: theme.textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                              text: ' ${u.toLowerCase()}',
                              style: theme.textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MaterialSection extends StatelessWidget {
  const _MaterialSection({
    required this.title,
    required this.counterpartyLabel,
    required this.metrics,
    required this.accent,
  });

  final String title;
  final String counterpartyLabel;
  final MaterialMetrics metrics;

  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (metrics.entryCount == 0)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Sin ${title.toLowerCase()} en el rango.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final byCompany = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionLabel('Por $counterpartyLabel'),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final c in metrics.topCompanies)
                          ListTile(
                            title: Text(c.name),
                            subtitle: Text(
                              '${c.count} registro${c.count == 1 ? '' : 's'}',
                            ),
                            trailing: Text(
                              _formatByUnit(c.quantityByUnit),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
              final byMaterial = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionLabel('Por material'),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final entry in metrics.byMaterial.entries)
                          ListTile(
                            title: Text(entry.key),
                            trailing: Text(
                              _formatByUnit(entry.value),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
              // En pantalla ancha, las dos listas lado a lado.
              if (constraints.maxWidth >= 900) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: byCompany),
                    const SizedBox(width: 16),
                    Expanded(child: byMaterial),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [byCompany, const SizedBox(height: 16), byMaterial],
              );
            },
          ),
        ],
      ],
    );
  }
}

/// Muestra la cantidad con su(s) unidad(es). Si el rango mezcla
/// unidades distintas (hoy no pasa — la única lista maestra de
/// unidades tiene "Kilogramos" — pero si el admin agrega otra, cada
/// una se suma y se muestra por separado, nunca mezcladas en un solo
/// número que mentiría sobre lo que en realidad se pesó/contó.
String _formatByUnit(Map<String, num> quantityByUnit) {
  if (quantityByUnit.isEmpty) return formatQuantity(0);
  final units = quantityByUnit.keys.toList()..sort();
  return units
      .map((u) => '${formatQuantity(quantityByUnit[u]!)} $u')
      .join(' + ');
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 1.2,
          ),
    );
  }
}
