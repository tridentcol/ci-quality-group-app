import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/view_switcher.dart';
import '../../auth/data/auth_repository.dart';
import '../../expenses/data/expenses_repository.dart';
import '../../expenses/domain/expense.dart';
import '../../material/data/material_entries_repository.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/data/sales_history_provider.dart';
import '../../sales/data/sales_repository.dart';
import '../../sales/domain/sale.dart';
import '../data/cashier_repository.dart';
import '../domain/cash_edit_window.dart';
import '../domain/cash_shift.dart';
import 'sale_payments_screen.dart';

enum _Tab { sales, payments, expenses, material }

/// Corregir la caja de un día ya pasado (solo admin, hasta 3 días después).
/// Reúne lo del día —ventas, abonos, gastos y pagos, material— para abrirlo,
/// editarlo o borrarlo con sus mismas pantallas, y para agregar lo que se
/// quedó sin registrar (servicios tardíos) con los mismos formularios, ya
/// fechados en ese día. Las fotos obligatorias pasan a opcionales en cargas
/// tardías.
class CashDayEditScreen extends ConsumerStatefulWidget {
  const CashDayEditScreen({super.key, required this.day});

  final DateTime day;

  @override
  ConsumerState<CashDayEditScreen> createState() => _CashDayEditScreenState();
}

class _CashDayEditScreenState extends ConsumerState<CashDayEditScreen> {
  _Tab _tab = _Tab.sales;

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(
      currentProfileProvider.select((p) => p.valueOrNull?.isAdmin ?? false),
    );
    final now = AppClock.now();
    final open = CashEditWindow.isOpen(widget.day, now);
    final theme = Theme.of(context);
    return Scaffold(
      appBar:
          AppBar(title: Text('Corregir caja del ${formatDate(widget.day)}')),
      body: !isAdmin
          ? const EmptyState(
              icon: Icons.lock_outline,
              title: 'Solo para administración',
              message: 'Corregir la caja de otro día lo hace un administrador.',
            )
          : !open
              ? const EmptyState(
                  icon: Icons.lock_clock_outlined,
                  title: 'Esta caja ya está cerrada',
                  message: 'Un día se puede corregir hasta '
                      '${CashEditWindow.days} días después. Pasado ese plazo '
                      'ya no se modifica.',
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            CashEditWindow.daysLeft(widget.day, now) == 0
                                ? 'Hoy es el último día para corregir esta caja.'
                                : CashEditWindow.daysLeft(widget.day, now) == 1
                                    ? 'Queda 1 día para corregir esta caja.'
                                    : 'Quedan '
                                        '${CashEditWindow.daysLeft(widget.day, now)} '
                                        'días para corregir esta caja.',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Lo que agregues queda con la fecha de este día. '
                            'Las fotos son opcionales.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          ViewSwitcher<_Tab>(
                            segments: const [
                              ButtonSegment(
                                value: _Tab.sales,
                                label: Text('Ventas'),
                              ),
                              ButtonSegment(
                                value: _Tab.payments,
                                label: Text('Abonos'),
                              ),
                              ButtonSegment(
                                value: _Tab.expenses,
                                label: Text('Gastos'),
                              ),
                              ButtonSegment(
                                value: _Tab.material,
                                label: Text('Material'),
                              ),
                            ],
                            selected: {_tab},
                            onSelectionChanged: (v) =>
                                setState(() => _tab = v.first),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: switch (_tab) {
                        _Tab.sales => _SalesTab(day: widget.day),
                        _Tab.payments => _PaymentsTab(day: widget.day),
                        _Tab.expenses => _ExpensesTab(day: widget.day),
                        _Tab.material => _MaterialTab(day: widget.day),
                      },
                    ),
                  ],
                ),
    );
  }
}

String _dateOf(DateTime d) => CashShift.businessDateLabel(d);

class _TabList extends StatelessWidget {
  const _TabList({
    required this.addLabel,
    required this.onAdd,
    required this.children,
    required this.empty,
  });

  final String addLabel;
  final VoidCallback onAdd;
  final List<Widget> children;
  final String empty;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add),
          label: Text(addLabel),
        ),
        const SizedBox(height: 12),
        if (children.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(empty, textAlign: TextAlign.center),
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  children[i],
                ],
              ],
            ),
          ),
      ],
    );
  }
}

Widget _loading() => const Center(child: CircularProgressIndicator());

Widget _error(Object e) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text('No se pudo cargar: ${friendlyError(e)}'),
      ),
    );

class _SalesTab extends ConsumerWidget {
  const _SalesTab({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = SalesDateRange(start: startOfDay(day), end: endOfDay(day));
    return ref.watch(salesByRangeProvider(range)).when(
          loading: _loading,
          error: (e, _) => _error(e),
          data: (sales) => _TabList(
            addLabel: 'Agregar una venta',
            onAdd: () => context.push('/sales/new?date=${_dateOf(day)}'),
            empty: 'No hay ventas de este día.',
            children: [
              for (final s in sales)
                ListTile(
                  minVerticalPadding: 12,
                  title: Text('${s.consecutive} · ${s.providerName}'),
                  subtitle: Text(
                    '${s.materialsSummary} · ${s.state.name}',
                  ),
                  trailing: Text(
                    formatCop(s.totalValue),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => context.push('/sales/${s.id}'),
                ),
            ],
          ),
        );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ExpensesDateRange(start: startOfDay(day), end: endOfDay(day));
    return ref.watch(expensesByRangeProvider(range)).when(
          loading: _loading,
          error: (e, _) => _error(e),
          data: (list) => _TabList(
            addLabel: 'Agregar un gasto o pago',
            onAdd: () async {
              final kind = await showModalBottomSheet<ExpenseKind>(
                context: context,
                showDragHandle: true,
                builder: (_) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final k in ExpenseKind.values)
                        ListTile(
                          title: Text('Agregar ${k.singular.toLowerCase()}'),
                          onTap: () => Navigator.of(context).pop(k),
                        ),
                    ],
                  ),
                ),
              );
              if (kind == null || !context.mounted) return;
              context.push(
                '/expenses/new?kind=${kind.value}&date=${_dateOf(day)}',
              );
            },
            empty: 'No hay gastos ni pagos de este día.',
            children: [
              for (final e in list)
                ListTile(
                  minVerticalPadding: 12,
                  title: Text(e.description),
                  subtitle: Text(
                    '${e.kind.singular} · lo hizo ${e.paidBy}'
                    '${(e.fundingSource ?? '').isEmpty ? '' : ' · sale de ${e.fundingSource}'}',
                  ),
                  trailing: Text(
                    formatCop(e.amount),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => context.push('/expenses/${e.id}'),
                ),
            ],
          ),
        );
  }
}

class _MaterialTab extends ConsumerWidget {
  const _MaterialTab({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = MaterialDateRange(start: startOfDay(day), end: endOfDay(day));
    return ref.watch(materialEntriesByRangeProvider(range)).when(
          loading: _loading,
          error: (e, _) => _error(e),
          data: (list) => _TabList(
            addLabel: 'Agregar un movimiento de material',
            onAdd: () async {
              final type = await showModalBottomSheet<MaterialMovementType>(
                context: context,
                showDragHandle: true,
                builder: (_) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        title: const Text('Agregar un ingreso'),
                        onTap: () => Navigator.of(context)
                            .pop(MaterialMovementType.ingreso),
                      ),
                      ListTile(
                        title: const Text('Agregar una salida'),
                        onTap: () => Navigator.of(context)
                            .pop(MaterialMovementType.salida),
                      ),
                    ],
                  ),
                ),
              );
              if (type == null || !context.mounted) return;
              context.push('/material/new?date=${_dateOf(day)}', extra: type);
            },
            empty: 'No hay movimientos de material de este día.',
            children: [
              for (final m in list)
                ListTile(
                  minVerticalPadding: 12,
                  title: Text('${m.consecutive} · ${m.material}'),
                  subtitle: Text('${m.quantity} ${m.unit}'),
                  onTap: () => context.push('/material/${m.id}'),
                ),
            ],
          ),
        );
  }
}

class _PaymentsTab extends ConsumerWidget {
  const _PaymentsTab({required this.day});
  final DateTime day;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final actor = ref.read(currentProfileProvider).valueOrNull;
    if (actor == null) return;
    final sale = await showModalBottomSheet<Sale>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _PickSaleSheet(),
    );
    if (sale == null || !context.mounted) return;
    await showRegisterPaymentSheet(
      context,
      ref,
      sale,
      actor,
      registeredAt: startOfDay(day).add(const Duration(hours: 12)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = SalesDateRange(start: startOfDay(day), end: endOfDay(day));
    return ref.watch(paymentsByRangeProvider(range)).when(
          loading: _loading,
          error: (e, _) => _error(e),
          data: (list) => _TabList(
            addLabel: 'Registrar un abono',
            onAdd: () => _add(context, ref),
            empty: 'No hay abonos de este día.',
            children: [
              for (final p in list)
                ListTile(
                  minVerticalPadding: 12,
                  title: Text(formatCop(p.payment.amount)),
                  subtitle: Text(
                    '${p.payment.paymentMethod} · '
                    '${p.payment.registeredByName} · '
                    '${formatTime(p.payment.registeredAt)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/cashier/${p.saleId}'),
                ),
            ],
          ),
        );
  }
}

/// Elegir la venta a la que se le va a registrar un abono tardío.
class _PickSaleSheet extends ConsumerStatefulWidget {
  const _PickSaleSheet();

  @override
  ConsumerState<_PickSaleSheet> createState() => _PickSaleSheetState();
}

class _PickSaleSheetState extends ConsumerState<_PickSaleSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final sales = ref.watch(salesHistoryProvider).valueOrNull ?? const <Sale>[];
    final q = _query.trim().toLowerCase();
    final list = sales
        .where(
          (s) =>
              s.state != SaleState.cancelada &&
              s.outstandingBalance > 0 &&
              (q.isEmpty ||
                  '${s.consecutive} ${s.providerName}'
                      .toLowerCase()
                      .contains(q)),
        )
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar venta por número o cliente…',
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('No hay ventas con saldo.'))
                  : ListView(
                      children: [
                        for (final s in list)
                          ListTile(
                            title: Text('${s.consecutive} · ${s.providerName}'),
                            subtitle: Text(
                              'Saldo ${formatCop(s.outstandingBalance)}',
                            ),
                            onTap: () => Navigator.of(context).pop(s),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
