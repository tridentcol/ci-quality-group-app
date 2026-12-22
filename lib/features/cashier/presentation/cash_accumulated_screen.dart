import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/text_match.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../../auth/data/auth_repository.dart';
import '../../sales/domain/sale.dart';
import '../data/cash_shift_repository.dart';
import '../data/cashier_repository.dart';
import '../domain/cash_register.dart';

/// Lo acumulado: lo que se debe y lo que hay en caja sumando todo, aparte de
/// "lo de hoy". Vive en su propia pantalla para que esas cifras grandes no
/// alarmen al cerrar el día.
class CashAccumulatedScreen extends ConsumerStatefulWidget {
  const CashAccumulatedScreen({super.key});

  @override
  ConsumerState<CashAccumulatedScreen> createState() =>
      _CashAccumulatedScreenState();
}

class _CashAccumulatedScreenState extends ConsumerState<CashAccumulatedScreen> {
  String _query = '';
  bool _oldestFirst = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final processed = ref.watch(salesByStatesProvider(processedStatesQuery));
    final register = ref.watch(cashRegisterProvider).valueOrNull;
    final canOpenSale = ref.watch(
      currentProfileProvider
          .select((p) => p.valueOrNull?.can(AppModule.cashier) ?? false),
    );

    final sales = processed.valueOrNull ?? const <Sale>[];
    final receivables = sales
        .where(
          (s) =>
              s.outstandingBalance > 0 &&
              (s.financialStatus == SaleFinancialStatus.pending ||
                  s.financialStatus == SaleFinancialStatus.partiallyPaid),
        )
        .toList();
    final lost = sales
        .where((s) => s.financialStatus == SaleFinancialStatus.lost)
        .toList();
    num sum(Iterable<Sale> l) =>
        l.fold<num>(0, (a, s) => a + s.outstandingBalance);

    final q = normalizeForMatch(_query);
    final list = receivables
        .where(
          (s) =>
              q.isEmpty ||
              normalizeForMatch('${s.consecutive} ${s.providerName}')
                  .contains(q),
        )
        .toList()
      ..sort(
        (a, b) => _oldestFirst
            ? a.date.compareTo(b.date)
            : b.outstandingBalance.compareTo(a.outstandingBalance),
      );
    final today = AppClock.now();
    final overdue = receivables
        .where(
          (s) => s.creditDueDate != null && s.creditDueDate!.isBefore(today),
        )
        .length;

    final summaryWidgets = <Widget>[
      Card(
        color: theme.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Por cobrar', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(
                formatCop(sum(receivables)),
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                '${receivables.length} '
                '${receivables.length == 1 ? 'venta con saldo' : 'ventas con saldo'}'
                '${overdue > 0 ? ' · $overdue vencidas' : ''}',
                style: theme.textTheme.bodyMedium,
              ),
              if (lost.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Aparte, pérdidas de cartera: ${formatCop(sum(lost))} '
                  '(${lost.length}). No se cuentan como por cobrar.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      if (register != null && register.isOpen) ...[
        const SizedBox(height: 12),
        _TotalInBox(register: register),
      ],
    ];
    final debtWidgets = <Widget>[
      Text(
        'Deudas',
        style:
            theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      SearchFilterHeader(
        hint: 'Consecutivo o cliente…',
        query: _query,
        onQueryChanged: (v) => setState(() => _query = v),
        onOpenFilters: () => setState(() => _oldestFirst = !_oldestFirst),
        activeCount: _oldestFirst ? 1 : 0,
        active: [
          if (_oldestFirst)
            ActiveFilter(
              label: 'Orden: más antiguas primero',
              onRemove: () => setState(() => _oldestFirst = false),
            ),
        ],
        onClearAll: () => setState(() {
          _query = '';
          _oldestFirst = false;
        }),
        summary: '${list.length} de ${receivables.length} · '
            '${formatCop(sum(list))}',
      ),
      if (list.isEmpty)
        const EmptyState(
          icon: Icons.check_circle_outline,
          title: 'Sin deudas',
          message: 'No hay ventas con saldo pendiente.',
        )
      else
        for (final s in list)
          Card(
            child: ListTile(
              minVerticalPadding: 12,
              title: Text('${s.consecutive} · ${s.providerName}'),
              subtitle: Text(
                'Venta del ${formatDate(s.date)}'
                '${s.creditDueDate == null ? '' : ' · plazo ${formatDate(s.creditDueDate!)}'}',
              ),
              trailing: Text(
                formatCop(s.outstandingBalance),
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              onTap:
                  canOpenSale ? () => context.push('/cashier/${s.id}') : null,
            ),
          ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(title: const Text('Acumulado y deudas')),
      body: CenteredContent(
        maxWidth: 1200,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              'Aquí se ve todo lo que se debe y lo que hay en la caja sumando '
              'días anteriores. Lo de hoy está en la pestaña Cierre.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 12),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: summaryWidgets,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: debtWidgets,
                    ),
                  ),
                ],
              )
            else ...[
              ...summaryWidgets,
              const SizedBox(height: 16),
              ...debtWidgets,
            ],
          ],
        ),
      ),
    );
  }
}

/// Con la caja abierta: de qué se compone lo que debe haber, separando lo de
/// hoy de los abonos de deudas y días anteriores.
class _TotalInBox extends ConsumerWidget {
  const _TotalInBox({required this.register});
  final CashRegister register;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.watch(cashShiftRepositoryProvider);
    return FutureBuilder<CashShiftExpectation>(
      future: repo.liveExpectation(register),
      builder: (context, snap) {
        final e = snap.data;
        Widget row(String label, num v, {bool strong = false}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(label)),
                  Text(
                    formatCop(v),
                    style: TextStyle(
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: e == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lo que debe haber en la caja',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text('Efectivo', style: theme.textTheme.labelLarge),
                      row('Base de apertura', e.openingFloat),
                      row(
                        'Cobrado hoy',
                        e.expectedCash - e.openingFloat - e.otherCash,
                      ),
                      row('Abonos de deudas y días anteriores', e.otherCash),
                      const Divider(height: 12),
                      row('Total efectivo', e.expectedCash, strong: true),
                      const SizedBox(height: 10),
                      Text('Transferencias', style: theme.textTheme.labelLarge),
                      row('Cobrado hoy', e.expectedTransfer - e.otherTransfer),
                      row(
                        'Abonos de deudas y días anteriores',
                        e.otherTransfer,
                      ),
                      const Divider(height: 12),
                      row(
                        'Total transferencias',
                        e.expectedTransfer,
                        strong: true,
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
