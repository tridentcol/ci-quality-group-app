import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/range_filter_bar.dart';
import '../../sales/data/sales_repository.dart';
import '../data/profit_provider.dart';
import '../domain/profit_report.dart';
import 'admin_shell.dart';

String _pct(num? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(1)} %';

/// Utilidad del negocio: lo que entra por ventas menos lo que sale (compras de
/// material, gastos, pagos y pérdidas). Son sumas generales, sin asociar un
/// costo a cada venta. Solo admin: el costo de compra es información de
/// gerencia.
class ProfitScreen extends ConsumerStatefulWidget {
  const ProfitScreen({super.key});

  @override
  ConsumerState<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends ConsumerState<ProfitScreen> {
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    // La utilidad se mira por mes: es la única pantalla que no abre en hoy.
    final month = RangePreset.month.range();
    _start = month.start;
    _end = month.end;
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
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        HeroBanner(
          title: 'Utilidad neta',
          primaryValue: formatCop(r.netProfit),
          secondary: r.margin == null
              ? 'Sin ventas en el rango'
              : 'Margen ${_pct(r.margin)} sobre las ventas',
          icon: positive ? Icons.trending_up : Icons.trending_down,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _Line(
                    'Ventas',
                    r.revenue,
                    bold: true,
                    hint: '${r.salesCount} '
                        '${r.salesCount == 1 ? 'venta procesada' : 'ventas procesadas'}',
                  ),
                  const Divider(height: 20),
                  _Line(
                    'Compras de material',
                    -r.purchasesTotal,
                    hint: r.purchasesWithoutValue > 0
                        ? '${r.purchasesWithoutValue} '
                            '${r.purchasesWithoutValue == 1 ? 'ingreso' : 'ingresos'} '
                            'todavía sin valor'
                        : null,
                  ),
                  _Line('Gastos de bodega', -r.expensesTotal),
                  _Line('Pagos', -r.paymentsTotal),
                  _Line('Pérdidas de cartera', -r.lossAmount),
                  const Divider(height: 20),
                  _Line('Total de costos', -r.costsTotal, bold: true),
                  const Divider(height: 20),
                  _Line(
                    'Utilidad neta',
                    r.netProfit,
                    bold: true,
                    color:
                        positive ? AppColors.success : theme.colorScheme.error,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
  });

  final String label;
  final num value;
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
          const SizedBox(width: 12),
          Text(formatCop(value == 0 ? 0 : value), style: style),
        ],
      ),
    );
  }
}
