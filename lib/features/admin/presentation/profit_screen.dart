import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/range_filter_bar.dart';
import '../../sales/data/sales_repository.dart';
import '../data/profit_provider.dart';
import '../domain/profit_report.dart';
import 'admin_shell.dart';

enum _View {
  material('Por material'),
  client('Por cliente'),
  sale('Por venta'),
  stock('Existencias');

  const _View(this.label);
  final String label;
}

String _pct(num? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(1)} %';

/// Utilidad del negocio, armada sola con lo que entra (ingresos de material
/// con su costo) y lo que sale (ventas procesadas), menos los gastos. Solo
/// admin: el costo de compra es información de gerencia.
class ProfitScreen extends ConsumerStatefulWidget {
  const ProfitScreen({super.key});

  @override
  ConsumerState<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends ConsumerState<ProfitScreen> {
  late DateTime _start;
  late DateTime _end;
  _View _view = _View.material;

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _start = startOfDay(now);
    _end = endOfDay(now);
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(
      profitReportProvider(SalesDateRange(start: _start, end: _end)),
    );
    return Scaffold(
      drawer: adminDrawerOrNull(context, '/admin/profit'),
      appBar: AppBar(
        title: const Text('Utilidad'),
        actions: [
          IconButton(
            tooltip: 'Costos de compra',
            icon: const Icon(Icons.price_check_outlined),
            onPressed: () => context.push('/admin/profit/costs'),
          ),
        ],
      ),
      body: Column(
        children: [
          RangeFilterBar(
            start: _start,
            end: _end,
            onChanged: (r) => setState(() {
              _start = r.start;
              _end = r.end;
            }),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => AppErrorView(error: e),
              data: _content,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(ProfitReport r) {
    final theme = Theme.of(context);
    final positive = r.netProfit >= 0;
    // Sin ningún costo cargado no hay utilidad que calcular: mostrar solo los
    // gastos como un negativo enorme confunde, así que se dice lo que falta.
    final noCosts = r.revenue > 0 && r.coverage == 0;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        HeroBanner(
          title: 'Utilidad neta del rango',
          primaryValue: noCosts ? 'Sin calcular' : formatCop(r.netProfit),
          secondary: noCosts
              ? 'Falta cargar el costo de compra de las ventas'
              : r.coverage < 1
                  ? 'Parcial: solo cuentan las ventas con costo cargado '
                      '(${_pct(r.coverage)})'
                  : 'Margen bruto ${_pct(r.grossMargin)}',
          icon: positive ? Icons.trending_up : Icons.trending_down,
        ),
        if (r.revenue > 0 && r.coverage < 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _CoverageBanner(
              report: r,
              onTap: () => context.push('/admin/profit/costs'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _Line('Ventas procesadas', r.revenue, bold: true),
                  if (r.uncoveredRevenue > 0) ...[
                    _Line('   Con costo cargado', r.coveredRevenue),
                    _Line(
                      '   Sin costo cargado',
                      r.uncoveredRevenue,
                      hint: 'Quedan aparte: no se puede saber su ganancia '
                          'hasta cargar el costo de compra.',
                      color: AppColors.warning,
                    ),
                  ],
                  _Line(
                    'Costo de lo vendido',
                    -r.cogs,
                    hint: 'Cantidad vendida × costo promedio de compra',
                  ),
                  const Divider(height: 20),
                  _Line(
                    'Utilidad bruta',
                    r.grossProfit,
                    bold: true,
                    valueText: noCosts ? 'Sin calcular' : null,
                  ),
                  _Line('Gastos de bodega', -r.expensesTotal),
                  _Line('Pagos', -r.paymentsTotal),
                  _Line('Pérdidas de cartera', -r.lossAmount),
                  const Divider(height: 20),
                  _Line(
                    'Utilidad neta',
                    r.netProfit,
                    bold: true,
                    valueText: noCosts ? 'Sin calcular' : null,
                    color:
                        positive ? AppColors.success : theme.colorScheme.error,
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Semantics(
            container: true,
            label: 'Ver utilidad por',
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in _View.values)
                  ChoiceChip(
                    label: Text(v.label),
                    selected: _view == v,
                    onSelected: (_) => setState(() => _view = v),
                  ),
              ],
            ),
          ),
        ),
        ..._section(r),
      ],
    );
  }

  List<Widget> _section(ProfitReport r) {
    switch (_view) {
      case _View.material:
        if (r.byMaterial.isEmpty) return [_empty('Sin ventas en el rango.')];
        return [
          for (final m in r.byMaterial)
            _RowCard(
              title: m.label,
              subtitle:
                  '${formatQuantity(m.quantity)} ${m.unit.toLowerCase()} vendidos · '
                  'ventas ${formatCop(m.revenue)}',
              trailingTop: m.hasCost ? formatCop(m.profit) : 'Sin costo',
              trailingBottom: m.hasCost ? 'Margen ${_pct(m.margin)}' : null,
              good: m.hasCost ? m.profit >= 0 : null,
            ),
        ];
      case _View.client:
        if (r.byClient.isEmpty) return [_empty('Sin ventas en el rango.')];
        return [
          for (final c in r.byClient)
            _RowCard(
              title: c.name,
              subtitle:
                  '${c.salesCount} venta${c.salesCount == 1 ? '' : 's'} · '
                  '${formatCop(c.revenue)}',
              trailingTop: formatCop(c.profit),
              trailingBottom: 'utilidad bruta',
              good: c.profit >= 0,
            ),
        ];
      case _View.sale:
        if (r.bySale.isEmpty) return [_empty('Sin ventas en el rango.')];
        return [
          for (final s in r.bySale)
            _RowCard(
              title: '${s.sale.consecutive} · ${s.sale.providerName}',
              subtitle: '${formatDate(s.sale.date)} · '
                  '${s.sale.materialsSummary} · ${formatCop(s.sale.totalValue)}',
              trailingTop:
                  s.coveredRevenue > 0 ? formatCop(s.profit) : 'Sin costo',
              trailingBottom: s.coveredRevenue > 0 && !s.fullyCosted
                  ? 'costo parcial'
                  : null,
              good: s.coveredRevenue > 0 ? s.profit >= 0 : null,
              onTap: () => context.push('/sales/${s.sale.id}'),
            ),
        ];
      case _View.stock:
        if (r.stock.isEmpty) return [_empty('Sin movimientos de material.')];
        return [
          for (final s in r.stock)
            _RowCard(
              title: s.label,
              subtitle: 'Entró ${formatQuantity(s.inQty)} · '
                  'Salió ${formatQuantity(s.outQty)} ${s.unit.toLowerCase()}',
              trailingTop:
                  '${formatQuantity(s.balance)} ${s.unit.toLowerCase()}',
              trailingBottom:
                  s.value == null ? 'sin costo' : '≈ ${formatCop(s.value!)}',
              good: s.balance >= 0 ? null : false,
            ),
        ];
    }
  }

  Widget _empty(String message) => Padding(
        padding: const EdgeInsets.all(24),
        child: EmptyState(icon: Icons.search_off_outlined, title: message),
      );
}

class _CoverageBanner extends StatelessWidget {
  const _CoverageBanner({required this.report, required this.onTap});

  final ProfitReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const amber = AppColors.warning;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: amber.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_outlined, color: amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Solo el ${(report.coverage * 100).toStringAsFixed(0)} % de las '
                'ventas tiene costo de compra cargado; la utilidad real puede '
                'cambiar. Toca para cargar los costos que faltan.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(
    this.label,
    this.value, {
    this.bold = false,
    this.hint,
    this.color,
    this.valueText,
  });

  final String label;
  final num value;

  /// Texto a mostrar en vez del monto (p. ej. "Sin calcular").
  final String? valueText;
  final bool bold;
  final String? hint;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium;
    final style = base?.copyWith(
      color: color,
      fontWeight: bold ? FontWeight.w700 : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: style),
                if (hint != null)
                  Text(
                    hint!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.72),
                    ),
                  ),
              ],
            ),
          ),
          Text(valueText ?? formatCop(value == 0 ? 0 : value), style: style),
        ],
      ),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.title,
    required this.subtitle,
    required this.trailingTop,
    this.trailingBottom,
    this.good,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String trailingTop;
  final String? trailingBottom;

  /// `true` verde, `false` rojo, `null` neutro.
  final bool? good;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = good == null
        ? null
        : good!
            ? AppColors.success
            : theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      trailingTop,
                      style: theme.textTheme.titleSmall?.copyWith(color: color),
                    ),
                    if (trailingBottom != null)
                      Text(trailingBottom!, style: theme.textTheme.bodySmall),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
