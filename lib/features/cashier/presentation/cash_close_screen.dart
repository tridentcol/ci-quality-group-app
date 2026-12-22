import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/services/xlsx_export_service.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/hub_button.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../../../shared/widgets/view_switcher.dart';
import '../../auth/data/auth_repository.dart';
import '../../expenses/data/expenses_repository.dart';
import '../../expenses/domain/expense.dart';
import '../data/cash_shift_repository.dart';
import '../data/cash_summary_service.dart';
import '../domain/cash_day_count.dart';
import '../domain/cash_shift.dart';
import '../domain/day_history.dart';
import 'cash_close_detail_screen.dart';
import 'cash_count_sheet.dart';

const _weekdays = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

String _dayLabel(DateTime d) => '${_weekdays[d.weekday - 1]} ${formatDate(d)}';

/// Cierre de caja como pantalla propia. Solo la usa quien tiene el módulo de
/// cierre pero no el de caja; quien tiene caja lo ve como la pestaña "Cierre"
/// de su pantalla (ver `CashierHomeScreen`).
class CashCloseScreen extends StatelessWidget {
  const CashCloseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('Cierre de caja'),
        actions: const [HubButton()],
      ),
      body: const CashClosePanel(),
    );
  }
}

/// Cierre de caja automático: cada día es un informe que se arma solo, con lo
/// cobrado, gastado y pagado ese día (hora de Colombia). No hay que abrir ni
/// cerrar la caja: "Hoy" siempre muestra el día en curso hasta este momento y
/// se va actualizando con cada venta, gasto o pago; al pasar la medianoche
/// arranca otro día en cero. Contar el efectivo es opcional.
///
/// Dos vistas, para no apilar lo de hoy con el historial: "Hoy" abre con lo
/// esencial y "Historial" lista los días anteriores.
class CashClosePanel extends ConsumerStatefulWidget {
  const CashClosePanel({super.key});

  @override
  ConsumerState<CashClosePanel> createState() => _CashClosePanelState();
}

class _CashClosePanelState extends ConsumerState<CashClosePanel> {
  bool _showHistory = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: ViewSwitcher<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.today_outlined),
                label: Text('Hoy'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.history),
                label: Text('Historial'),
              ),
            ],
            selected: {_showHistory},
            onSelectionChanged: (v) => setState(() => _showHistory = v.first),
          ),
        ),
        Expanded(
          child: _showHistory ? const _HistoryView() : const _TodayView(),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Hoy
// ---------------------------------------------------------------------------

class _TodayView extends ConsumerStatefulWidget {
  const _TodayView();

  @override
  ConsumerState<_TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends ConsumerState<_TodayView> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Vuelve a leer lo de hoy cada 30 s y pasa solo al día siguiente.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _openReport(DateTime day) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CashCloseDetailScreen.forDay(day),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = AppClock.now();
    final label = CashShift.businessDateLabel(today);
    final count = ref.watch(cashDayCountProvider(label)).valueOrNull;
    final canCount = ref.watch(
      currentProfileProvider.select(
        (p) => p.valueOrNull?.can(AppModule.cashClose, Access.operate) ?? false,
      ),
    );

    final header = _TodayHeader(day: today, count: count);
    final actions = Column(
      children: [
        FilledButton.icon(
          onPressed: () => _openReport(today),
          icon: const Icon(Icons.assignment_outlined),
          label: const Text('Ver el informe de hoy'),
        ),
        if (canCount) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final saved = await registerCashCount(context, ref, today);
              if (saved) ref.invalidate(dayHistoryProvider);
            },
            icon: const Icon(Icons.calculate_outlined),
            label: Text(
              count == null ? 'Contar la caja (opcional)' : 'Volver a contar',
            ),
          ),
        ],
      ],
    );
    final live = _LiveCard(day: today);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: wide
              ? [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            header,
                            const SizedBox(height: 16),
                            actions,
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: live),
                    ],
                  ),
                ]
              : [
                  header,
                  const SizedBox(height: 16),
                  live,
                  const SizedBox(height: 16),
                  actions,
                ],
        );
      },
    );
  }
}

/// Encabezado de "Hoy": qué día es, hasta qué hora llega el informe y si ya
/// se contó la caja.
class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.day, required this.count});
  final DateTime day;
  final CashDayCount? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final counted = count != null;
    final accent = counted
        ? (count!.balances ? const Color(0xFF2E7D32) : scheme.error)
        : scheme.primary;
    final status = counted
        ? '${count!.balances ? 'Caja contada: cuadra' : 'Caja contada con diferencias'} '
            '· ${count!.countedByName} ${formatTime(count!.countedAt)}'
        : 'Sin conteo de caja (es opcional)';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.today_outlined, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Hoy, ${_dayLabel(day)}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: accent, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Con lo registrado hasta las ${formatTime(day)} · se actualiza '
            'sola y a la medianoche empieza un día nuevo',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            status,
            style: theme.textTheme.bodySmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lo cobrado, gastado y pagado hoy, en vivo.
class _LiveCard extends ConsumerWidget {
  const _LiveCard({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.watch(cashShiftRepositoryProvider);
    return FutureBuilder<CashShiftExpectation>(
      future: repo.expectationForDay(day),
      builder: (context, snap) {
        final exp = snap.data;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.trending_up_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Lo de hoy',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (exp == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else ...[
                  _amountRow(
                    theme,
                    'Efectivo cobrado hoy',
                    exp.todayCash,
                    'De las ventas de hoy.',
                  ),
                  const SizedBox(height: 8),
                  _amountRow(
                    theme,
                    'Transferencias de hoy',
                    exp.todayTransfer,
                    'De las ventas de hoy.',
                  ),
                  _TodayOutflows(day: day),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => context.push('/cashier/acumulado'),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Ver acumulado y deudas'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _amountRow(ThemeData theme, String label, num value, String help) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: theme.textTheme.bodyMedium),
            ),
            Text(
              formatCop(value),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        Text(
          help,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}

/// Gastos y pagos del día, cada uno por separado.
class _TodayOutflows extends ConsumerWidget {
  const _TodayOutflows({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ExpensesDateRange(start: startOfDay(day), end: endOfDay(day));
    final list = ref.watch(expensesByRangeProvider(range)).valueOrNull;
    if (list == null) return const SizedBox.shrink();
    num total(ExpenseKind k) =>
        list.where((e) => e.kind == k).fold<num>(0, (a, e) => a + e.amount);
    final theme = Theme.of(context);
    Widget row(String label, num v) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
              Text(
                formatCop(v),
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );
    return Column(
      children: [
        row('Gastos de hoy', total(ExpenseKind.expense)),
        row('Pagos de hoy', total(ExpenseKind.payment)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Historial
// ---------------------------------------------------------------------------

class _HistoryView extends ConsumerWidget {
  const _HistoryView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dayHistoryProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(dayHistoryProvider.future),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: async.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
            ),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No se pudo cargar el historial: ${friendlyError(e)}',
                  ),
                ),
              ],
            ),
            data: (entries) => entries.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.point_of_sale_outlined,
                        title: 'Todavía no hay días anteriores',
                        message:
                            'Cada día aparece aquí con lo cobrado y gastado, '
                            'y su informe para descargar.',
                      ),
                    ],
                  )
                : _DayHistory(entries: entries),
          ),
        ),
      ),
    );
  }
}

enum _StatusFilter { all, pending, differences, balanced }

/// Historial de días con el mismo buscador y filtros que el resto de listas:
/// se busca por fecha o nota; se filtra por estado del conteo y por rango de
/// fechas. Lo más reciente va arriba.
class _DayHistory extends StatefulWidget {
  const _DayHistory({required this.entries});
  final List<DayHistoryEntry> entries;

  @override
  State<_DayHistory> createState() => _DayHistoryState();
}

class _DayHistoryState extends State<_DayHistory> {
  String _query = '';
  _StatusFilter _status = _StatusFilter.all;
  DateTimeRange? _range;

  bool _matches(DayHistoryEntry e) {
    switch (_status) {
      case _StatusFilter.pending:
        if (!e.pendingCount) return false;
      case _StatusFilter.differences:
        if (!e.counted || e.balances) return false;
      case _StatusFilter.balanced:
        if (!e.counted || !e.balances) return false;
      case _StatusFilter.all:
        break;
    }
    final range = _range;
    if (range != null &&
        (e.day.isBefore(startOfDay(range.start)) ||
            e.day.isAfter(endOfDay(range.end)))) {
      return false;
    }
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final haystack = [
      e.businessDate,
      formatDate(e.day),
      _weekdays[e.day.weekday - 1],
      e.count?.note ?? '',
      e.legacy?.note ?? '',
      e.count?.countedByName ?? '',
      e.legacy?.closedByName ?? '',
    ].join(' ').toLowerCase();
    return q.split(RegExp(r'\s+')).every(haystack.contains);
  }

  Future<void> _pickRange() async {
    final now = AppClock.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: endOfDay(now),
      initialDateRange: _range,
      helpText: 'Rango de fechas',
      saveText: 'Aplicar',
    );
    if (picked != null) setState(() => _range = picked);
  }

  void _clear() => setState(() {
        _query = '';
        _status = _StatusFilter.all;
        _range = null;
      });

  @override
  Widget build(BuildContext context) {
    final filtered = widget.entries.where(_matches).toList();
    final pending = widget.entries.where((e) => e.pendingCount).length;
    final range = _range;
    final active = [
      if (range != null)
        ActiveFilter(
          label: '${formatDate(range.start)} – ${formatDate(range.end)}',
          onRemove: () => setState(() => _range = null),
        ),
    ];
    final hasFilters =
        active.isNotEmpty || _status != _StatusFilter.all || _query.isNotEmpty;
    Widget chip(String label, _StatusFilter value) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: _status == value,
            onSelected: (_) => setState(() => _status = value),
          ),
        );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        SearchFilterHeader(
          hint: 'Buscar por fecha o nota…',
          query: _query,
          onQueryChanged: (v) => setState(() => _query = v),
          onOpenFilters: _pickRange,
          activeCount: active.length,
          active: active,
          onClearAll: hasFilters ? _clear : null,
          quick: Wrap(
            children: [
              chip('Todos', _StatusFilter.all),
              chip(
                pending > 0 ? 'Sin conteo ($pending)' : 'Sin conteo',
                _StatusFilter.pending,
              ),
              chip('Con diferencias', _StatusFilter.differences),
              chip('Cuadran', _StatusFilter.balanced),
            ],
          ),
          summary: '${filtered.length} '
              '${filtered.length == 1 ? 'día' : 'días'}'
              '${pending > 0 ? ' · $pending sin conteo' : ''}',
        ),
        const SizedBox(height: 8),
        if (filtered.isEmpty)
          const EmptyState(
            icon: Icons.search_off_outlined,
            title: 'Ningún día coincide',
            message: 'Prueba con otra búsqueda o quita los filtros.',
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: Column(
                children: [
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _DayTile(entry: filtered[i]),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _DayTile extends ConsumerWidget {
  const _DayTile({required this.entry});
  final DayHistoryEntry entry;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Generando el informe…')),
    );
    try {
      final service = ref.read(cashSummaryServiceProvider);
      final shift = entry.legacy ?? await service.shiftForDay(entry.day);
      final bytes = await service.buildPdf(shift);
      if (!context.mounted) return;
      messenger.hideCurrentSnackBar();
      await XlsxExportService.deliverPdf(
        context: context,
        bytes: bytes,
        filename: CashSummaryService.filenameFor(shift),
        subject: 'Informe de caja ${shift.businessDate} — CI Quality Group',
        message: 'Informe de caja del ${shift.businessDate}.',
      );
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('No se pudo generar el informe: ${friendlyError(e)}'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final e = entry;
    final (IconData icon, Color accent, String status) = !e.counted
        ? e.pendingCount
            ? (Icons.schedule, const Color(0xFFB26A00), 'Sin conteo de caja')
            : (Icons.remove_circle_outline, scheme.onSurface, 'Sin cobros')
        : e.balances
            ? (Icons.check_circle_outline, const Color(0xFF2E7D32), 'Cuadra')
            : (Icons.error_outline, scheme.error, _discrepancy(e));
    return ListTile(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => e.legacy != null
              ? CashCloseDetailScreen(shift: e.legacy!)
              : CashCloseDetailScreen.forDay(e.day),
        ),
      ),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: accent.withValues(alpha: 0.15),
        child: Icon(icon, color: accent, size: 18),
      ),
      title: Text(
        _dayLabel(e.day),
        style:
            theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cobrado ${formatCop(e.received)} · '
              'Salidas ${formatCop(e.outflows)}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              status,
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      isThreeLine: true,
      trailing: IconButton(
        tooltip: 'Descargar informe PDF',
        icon: const Icon(Icons.picture_as_pdf_outlined),
        onPressed: () => _download(context, ref),
      ),
    );
  }

  String _discrepancy(DayHistoryEntry e) {
    final cash = e.count?.cashDiscrepancy ?? e.legacy?.cashDiscrepancy ?? 0;
    final transfer =
        e.count?.transferDiscrepancy ?? e.legacy?.transferDiscrepancy ?? 0;
    final parts = <String>[];
    if (cash != 0) {
      parts.add(
        'Efectivo ${cash > 0 ? "sobra" : "falta"} ${formatCop(cash.abs())}',
      );
    }
    if (transfer != 0) {
      parts.add(
        'Transfer. ${transfer > 0 ? "sobra" : "falta"} '
        '${formatCop(transfer.abs())}',
      );
    }
    return parts.isEmpty ? 'Con diferencias' : parts.join(' · ');
  }
}
