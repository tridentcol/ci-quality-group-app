import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/services/xlsx_export_service.dart';
import '../../auth/data/auth_repository.dart';
import '../data/cash_summary_service.dart';
import '../domain/cash_edit_window.dart';
import '../domain/cash_shift.dart';
import '../domain/day_summary.dart';
import 'cash_count_sheet.dart';

/// Detalle de un cierre: el resultado del día, lo vendido con pago, el dinero
/// de ventas de otros días (aparte), el cuadre, gastos, compras y material, y
/// la actividad completa con quién y a qué hora. Desde aquí se descarga el
/// informe en PDF.
class CashCloseDetailScreen extends ConsumerStatefulWidget {
  const CashCloseDetailScreen({super.key, required CashShift this.shift})
      : day = null;

  /// Informe de un día calendario, armado al abrir con lo registrado hasta
  /// ahora (o hasta el final de ese día, si ya pasó).
  const CashCloseDetailScreen.forDay(DateTime this.day, {super.key})
      : shift = null;

  final CashShift? shift;
  final DateTime? day;

  @override
  ConsumerState<CashCloseDetailScreen> createState() =>
      _CashCloseDetailScreenState();
}

class _CashCloseDetailScreenState extends ConsumerState<CashCloseDetailScreen> {
  late Future<DaySummary> _summary;
  CashShift? _shift;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final service = ref.read(cashSummaryServiceProvider);
    _summary = () async {
      final shift = widget.shift ?? await service.shiftForDay(widget.day!);
      _shift = shift;
      return service.build(shift);
    }();
  }

  Future<void> _count() async {
    final saved = await registerCashCount(context, ref, widget.day!);
    if (saved && mounted) {
      ref.invalidate(dayHistoryProvider);
      setState(_load);
    }
  }

  Future<void> _download() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final service = ref.read(cashSummaryServiceProvider);
      final shift =
          _shift ?? widget.shift ?? await service.shiftForDay(widget.day!);
      final bytes = await service.buildPdf(shift);
      if (!mounted) return;
      await XlsxExportService.deliverPdf(
        context: context,
        bytes: bytes,
        filename: CashSummaryService.filenameFor(shift),
        subject: 'Informe de caja ${shift.businessDate} — CI Quality Group',
        message: 'Informe de caja del ${shift.businessDate}.',
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo generar el informe: ${friendlyError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final day =
        widget.day ?? DateTime.tryParse(widget.shift?.businessDate ?? '');
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final canEditDay = (profile?.isAdmin ?? false) &&
        day != null &&
        CashEditWindow.isOpen(day, AppClock.now()) &&
        CashEditWindow.isLate(day, AppClock.now()) &&
        !(widget.shift != null && !widget.shift!.isDay);
    final canCount = widget.day != null &&
        ref.watch(
          currentProfileProvider.select(
            (p) =>
                p.valueOrNull?.can(AppModule.cashClose, Access.operate) ??
                false,
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.shift?.isDay ?? true ? 'Caja' : 'Cierre'} del '
          '${day == null ? widget.shift!.businessDate : formatDate(day)}',
        ),
        actions: [
          IconButton(
            tooltip: 'Descargar informe en PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _busy ? null : _download,
          ),
        ],
      ),
      body: FutureBuilder<DaySummary>(
        future: _summary,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo cargar el cierre: ${friendlyError(snap.error!)}',
                ),
              ),
            );
          }
          return _Body(
            summary: snap.data!,
            busy: _busy,
            onDownload: _download,
            onCount: canCount ? _count : null,
            onEditDay: canEditDay
                ? () => context.push(
                      '/cashier/dia/${CashShift.businessDateLabel(day)}',
                    )
                : null,
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.summary,
    required this.busy,
    required this.onDownload,
    this.onCount,
    this.onEditDay,
  });

  final DaySummary summary;
  final bool busy;
  final VoidCallback onDownload;
  final VoidCallback? onCount;
  final VoidCallback? onEditDay;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final overview = <Widget>[
      _Header(summary: s),
      if (onCount != null) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onCount,
          icon: const Icon(Icons.calculate_outlined),
          label: Text(
            s.shift.hasCount ? 'Volver a contar la caja' : 'Contar la caja',
          ),
        ),
      ],
      if (onEditDay != null) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onEditDay,
          icon: const Icon(Icons.edit_calendar_outlined),
          label: const Text('Corregir la caja de este día'),
        ),
      ],
      const SizedBox(height: 12),
      _ResultCard(summary: s),
      const SizedBox(height: 12),
      _MoneyCard(summary: s),
    ];
    final blocks = <Widget>[
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text('Toca una sección para ver el detalle.'),
      ),
      _SalesBlock(summary: s),
      const SizedBox(height: 10),
      _OtherPaymentsBlock(summary: s),
      const SizedBox(height: 10),
      _CashBlock(summary: s),
      const SizedBox(height: 10),
      _ExpensesBlock(summary: s),
      const SizedBox(height: 10),
      _ExpensesBlock(summary: s, payouts: true),
      const SizedBox(height: 10),
      _MaterialBlock(summary: s),
      const SizedBox(height: 10),
      _ActivityBlock(summary: s),
    ];
    final download = FilledButton.icon(
      onPressed: busy ? null : onDownload,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: const Text('Descargar informe en PDF'),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            // En pantalla ancha: el resumen fijo a un lado y el detalle al otro.
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 32),
                          children: [
                            ...overview,
                            const SizedBox(height: 16),
                            download,
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(8, 12, 16, 32),
                          children: blocks,
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      ...overview,
                      const SizedBox(height: 20),
                      ...blocks,
                      const SizedBox(height: 24),
                      download,
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Dinero que entró hoy, separado en lo de ventas de hoy y lo de otros días.
class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    Widget tile(String label, num value, {Color? color}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color ?? theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(
                  formatCop(value),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        );
    return Semantics(
      container: true,
      label: 'Dinero recibido ${formatCop(s.totalReceived)}: '
          '${formatCop(s.paidFromTodaySales)} de ventas de hoy y '
          '${formatCop(s.otherPaymentsTotal)} de ventas de otros días.',
      child: ExcludeSemantics(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Dinero recibido',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      formatCop(s.totalReceived),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    tile('De ventas de hoy', s.paidFromTodaySales),
                    const SizedBox(width: 10),
                    tile(
                      'De otros días',
                      s.otherPaymentsTotal,
                      color: AppColors.warning.withValues(alpha: 0.16),
                    ),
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

// ---------------------------------------------------------------------------
// Piezas
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shift = summary.shift;
    if (shift.isDay) return _DayHeader(summary: summary);
    final balances = shift.balances;
    final color = balances ? const Color(0xFF2E7D32) : theme.colorScheme.error;
    final closedAt = shift.closedAt;
    return Semantics(
      container: true,
      label: 'Caja abierta por ${shift.openedByName} a las '
          '${formatTime(shift.openedAt)}'
          '${closedAt == null ? '' : ', cerrada por ${shift.closedByName ?? 'sin dato'} a las ${formatTime(closedAt)}'}'
          ' · ${balances ? 'La caja cuadra' : 'La caja tiene diferencias'}.',
      child: ExcludeSemantics(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  balances ? Icons.check_circle_outline : Icons.error_outline,
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Abrió ${shift.openedByName} · ${formatTime(shift.openedAt)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      if (closedAt != null)
                        Text(
                          'Cerró ${shift.closedByName ?? '—'} · ${formatDateTime(closedAt)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                      Text(
                        balances
                            ? 'La caja cuadra'
                            : 'La caja tiene diferencias',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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

/// Encabezado del informe de un día: hasta cuándo llega lo registrado y si se
/// contó la caja.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shift = summary.shift;
    final until = shift.closedAt;
    final counted = shift.hasCount && shift.countedAt != null;
    final balances = shift.balances;
    final color = !counted
        ? theme.colorScheme.primary
        : balances
            ? const Color(0xFF2E7D32)
            : theme.colorScheme.error;
    final status = !counted
        ? 'Sin conteo de caja (es opcional)'
        : '${balances ? 'La caja cuadra' : 'La caja tiene diferencias'} · '
            'contó ${shift.countedByName ?? '—'} ${formatDateTime(shift.countedAt!)}';
    final upTo = until == null
        ? ''
        : 'Con lo registrado hasta ${formatDateTime(until)}';
    return Semantics(
      container: true,
      label: '$upTo. $status.',
      child: ExcludeSemantics(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  !counted
                      ? Icons.access_time
                      : balances
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (upTo.isNotEmpty)
                        Text(upTo, style: theme.textTheme.bodyMedium),
                      Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    final result = s.result;
    String v(String key, num value) =>
        s.unavailable.contains(key) ? 'No disponible' : formatCop(value);
    final negative = (result ?? 0) < 0;
    final label = result == null
        ? 'Resultado del día no disponible'
        : 'Resultado del día ${formatCop(result)}';
    return Semantics(
      container: true,
      label: '$label. Vendido ${v('sales', s.salesTotal)}, gastos '
          '${v('expenses', s.expensesTotal)}, pagos '
          '${v('expenses', s.payoutsTotal)}, compras de material '
          '${v('costs', s.purchasesTotal)}.',
      child: ExcludeSemantics(
        child: Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Resultado del día', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Text(
                  result == null ? 'No disponible' : formatCop(result),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: negative ? theme.colorScheme.error : null,
                  ),
                ),
                const SizedBox(height: 10),
                _Line('Vendido hoy (con pago)', v('sales', s.salesTotal)),
                _Line('− Gastos de bodega', v('expenses', s.expensesTotal)),
                _Line('− Pagos', v('expenses', s.payoutsTotal)),
                _Line('− Compras de material', v('costs', s.purchasesTotal)),
                if (s.purchasesWithoutCost > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${s.purchasesWithoutCost} ingreso(s) sin costo cargado: '
                      'la compra real puede ser mayor.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                if (s.unavailable.contains('costs'))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Los costos de compra solo los ve la gerencia.',
                      style: theme.textTheme.bodySmall,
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

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: strong ? FontWeight.w700 : null,
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Sección plegable: el título lleva su total, y al tocarla se ve el detalle.
class _Block extends StatelessWidget {
  const _Block({
    required this.title,
    required this.summary,
    required this.children,
    this.subtitle,
    this.tint,
    this.expanded = false,
  });

  final String title;

  /// Lo esencial de la sección, visible aun plegada.
  final String summary;
  final String? subtitle;
  final List<Widget> children;
  final Color? tint;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: tint,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: expanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.only(bottom: 4),
          title: Text(
            title,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(summary, style: theme.textTheme.bodyMedium),
          children: [
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Text(subtitle!, style: theme.textTheme.bodySmall),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Fila de un movimiento: un solo anuncio para lectores de pantalla.
class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.spoken,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                trailing,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _empty(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.all(14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );

List<Widget> _divided(List<Widget> rows) => [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const Divider(height: 1),
        rows[i],
      ],
    ];

class _SalesBlock extends StatelessWidget {
  const _SalesBlock({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    if (s.unavailable.contains('sales')) {
      return _Block(
        title: 'Ventas de hoy con pago',
        summary: 'No disponible',
        children: [_empty(context, 'No disponible.')],
      );
    }
    final notes = [
      if (s.unpaidCount > 0)
        '${s.unpaidCount} ${s.unpaidCount == 1 ? 'venta sin ningún pago no cuenta' : 'ventas sin ningún pago no cuentan'} '
            '(${formatCop(s.unpaidTotal)})',
      if (s.canceledCount > 0)
        '${s.canceledCount} ${s.canceledCount == 1 ? 'cancelada' : 'canceladas'}, fuera del total',
    ];
    return _Block(
      title: 'Ventas de hoy con pago',
      summary: '${s.salesToday.length} '
          '${s.salesToday.length == 1 ? 'venta' : 'ventas'} · '
          '${formatCop(s.salesTotal)}',
      expanded: true,
      subtitle: 'Solo cuentan las que tuvieron pago total o parcial.'
          '${notes.isEmpty ? '' : ' ${notes.join(' · ')}.'}',
      children: s.salesToday.isEmpty
          ? [_empty(context, 'Ninguna venta de hoy tuvo pago.')]
          : [
              ..._divided([
                for (final l in s.salesToday)
                  _Row(
                    title: '${l.consecutive} · ${l.client}',
                    subtitle: '${formatTime(l.createdAt)} · ${l.createdByName}'
                        ' · cobrado ${formatCop(l.paidInWindow)}'
                        '${l.outstanding > 0 ? ' · saldo ${formatCop(l.outstanding)}' : ''}',
                    trailing: formatCop(l.total),
                    spoken: 'Venta ${l.consecutive}, ${l.client}, registrada a '
                        'las ${formatTime(l.createdAt)} por ${l.createdByName}. '
                        'Total ${formatCop(l.total)}, cobrado hoy '
                        '${formatCop(l.paidInWindow)}'
                        '${l.outstanding > 0 ? ', saldo ${formatCop(l.outstanding)}' : ''}.',
                  ),
              ]),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: _Line(
                  'Total vendido',
                  formatCop(s.salesTotal),
                  strong: true,
                ),
              ),
            ],
    );
  }
}

class _OtherPaymentsBlock extends StatelessWidget {
  const _OtherPaymentsBlock({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final tint = AppColors.warning.withValues(alpha: 0.12);
    return _Block(
      title: 'Dinero de ventas de otros días',
      summary: s.otherPayments.isEmpty
          ? 'Nada de otros días'
          : '${s.otherPayments.length} '
              '${s.otherPayments.length == 1 ? 'abono' : 'abonos'} · '
              '${formatCop(s.otherPaymentsTotal)}',
      expanded: s.otherPayments.isNotEmpty,
      subtitle: 'Abonos y deudas que se pagaron hoy. No son ventas de hoy y '
          'no entran al resultado.',
      tint: tint,
      children: s.otherPayments.isEmpty
          ? [_empty(context, 'No entró dinero de ventas de otros días.')]
          : [
              ..._divided([
                for (final p in s.otherPayments)
                  _Row(
                    title: '${p.kind.label} · ${p.consecutive}',
                    subtitle: '${p.client}'
                        '${p.saleDate == null ? '' : ' · venta del ${formatDate(p.saleDate!)}'}'
                        ' · ${formatTime(p.at)} · recibió ${p.receivedBy}'
                        ' · ${p.method}',
                    trailing: formatCop(p.amount),
                    spoken: '${p.kind.label} de la venta ${p.consecutive}, '
                        '${p.client}, ${formatCop(p.amount)} en ${p.method}, '
                        'a las ${formatTime(p.at)}, recibió ${p.receivedBy}.',
                  ),
              ]),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: _Line(
                  'Total de otros días',
                  formatCop(s.otherPaymentsTotal),
                  strong: true,
                ),
              ),
            ],
    );
  }
}

class _CashBlock extends StatelessWidget {
  const _CashBlock({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final shift = s.shift;
    String diff(num? v) {
      final d = v ?? 0;
      if (d == 0) return 'Cuadra';
      return '${d > 0 ? 'Sobra' : 'Falta'} ${formatCop(d.abs())}';
    }

    final cashDiff = shift.cashDiscrepancy ?? 0;
    final trDiff = shift.transferDiscrepancy ?? 0;
    final counted = shift.hasCount;
    return _Block(
      title: counted ? 'Cuadre de caja' : 'Caja',
      summary: !counted
          ? 'Sin conteo'
          : cashDiff == 0 && trDiff == 0
              ? 'Todo cuadra'
              : [
                  if (cashDiff != 0) 'Efectivo ${diff(cashDiff).toLowerCase()}',
                  if (trDiff != 0)
                    'Transferencias ${diff(trDiff).toLowerCase()}',
                ].join(' · '),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Column(
            children: [
              _Line(
                'Recibido en total',
                formatCop(s.totalReceived),
                strong: true,
              ),
              _Line('  Efectivo', formatCop(s.cashReceived)),
              _Line('  Transferencias', formatCop(s.transferReceived)),
              _Line(
                '  De ventas de hoy',
                formatCop(s.paidFromTodaySales),
              ),
              _Line(
                '  De ventas de otros días',
                formatCop(s.otherPaymentsTotal),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        for (final r in s.byReceiver)
          _Row(
            title: 'Recibió ${r.name}',
            subtitle:
                'Efectivo ${formatCop(r.cash)} · Transf. ${formatCop(r.transfer)}',
            trailing: formatCop(r.total),
            spoken: 'Recibió ${r.name}: ${formatCop(r.total)}, efectivo '
                '${formatCop(r.cash)}, transferencias ${formatCop(r.transfer)}.',
          ),
        for (final b in s.byDestination)
          _Row(
            title: 'Transferencias a ${b.name}',
            subtitle: 'Banco o billetera',
            trailing: formatCop(b.transfer),
            spoken: 'Transferencias a ${b.name}: ${formatCop(b.transfer)}.',
          ),
        if (counted) ...[
          const Divider(height: 1),
          _Row(
            title: shift.isDay
                ? 'Efectivo'
                : 'Efectivo (base ${formatCop(shift.openingFloat)})',
            subtitle:
                'Esperado ${formatCop(shift.expectedCash ?? 0)} · contado '
                '${formatCop(shift.countedCash ?? 0)}',
            trailing: diff(shift.cashDiscrepancy),
            spoken: 'Efectivo: esperado ${formatCop(shift.expectedCash ?? 0)}, '
                'contado ${formatCop(shift.countedCash ?? 0)}, '
                '${diff(shift.cashDiscrepancy)}.',
          ),
          _Row(
            title: 'Transferencias',
            subtitle: 'Esperado ${formatCop(shift.expectedTransfer ?? 0)} · '
                'confirmado ${formatCop(shift.confirmedTransfer ?? 0)}',
            trailing: diff(shift.transferDiscrepancy),
            spoken: 'Transferencias: esperado '
                '${formatCop(shift.expectedTransfer ?? 0)}, confirmado '
                '${formatCop(shift.confirmedTransfer ?? 0)}, '
                '${diff(shift.transferDiscrepancy)}.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Text(
              'Retiro ${formatCop(shift.withdrawalAmount ?? 0)} · quedó en caja '
              '${formatCop(shift.remainingCash ?? 0)}'
              '${(shift.cashDiscrepancyReason ?? '').trim().isEmpty ? '' : '\nEfectivo: ${shift.cashDiscrepancyReason!.trim()}'}'
              '${(shift.transferDiscrepancyReason ?? '').trim().isEmpty ? '' : '\nTransferencias: ${shift.transferDiscrepancyReason!.trim()}'}'
              '${(shift.note ?? '').trim().isEmpty ? '' : '\nNota: ${shift.note!.trim()}'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

class _ExpensesBlock extends StatelessWidget {
  const _ExpensesBlock({required this.summary, this.payouts = false});
  final DaySummary summary;
  final bool payouts;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final title = payouts ? 'Pagos' : 'Gastos de bodega';
    final one = payouts ? 'pago' : 'gasto';
    final many = payouts ? 'pagos' : 'gastos';
    final lines = payouts ? s.topPayouts : s.topExpenses;
    final count = payouts ? s.payoutsCount : s.expensesCount;
    final total = payouts ? s.payoutsTotal : s.expensesTotal;
    if (s.unavailable.contains('expenses')) {
      return _Block(
        title: title,
        summary: 'No disponible',
        children: [_empty(context, 'No disponible.')],
      );
    }
    return _Block(
      title: title,
      summary: lines.isEmpty
          ? 'Sin $many'
          : '$count ${count == 1 ? one : many} · ${formatCop(total)}',
      children: lines.isEmpty
          ? [_empty(context, 'No hubo $many.')]
          : [
              ..._divided([
                for (final e in lines)
                  _Row(
                    title: e.description,
                    subtitle: [
                      'Lo hizo ${e.paidBy}',
                      if (e.fundingSource != null)
                        'Sale de ${e.fundingSource}',
                      if (e.category != null) e.category!,
                      if (e.registeredBy != null)
                        'Registró ${e.registeredBy}'
                            '${e.at == null ? '' : ' ${formatTime(e.at!)}'}',
                    ].join(' · '),
                    trailing: formatCop(e.amount),
                    spoken: '$one ${e.description}, lo hizo ${e.paidBy}, '
                        '${e.fundingSource == null ? '' : 'sale de ${e.fundingSource}, '}'
                        '${formatCop(e.amount)}.',
                  ),
              ]),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: _Line('Total $many', formatCop(total), strong: true),
              ),
            ],
    );
  }
}

class _MaterialBlock extends StatelessWidget {
  const _MaterialBlock({required this.summary});
  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    if (s.unavailable.contains('material')) {
      return _Block(
        title: 'Material',
        summary: 'No disponible',
        children: [_empty(context, 'No disponible.')],
      );
    }
    String qty(Map<String, num> byUnit) => byUnit.isEmpty
        ? '—'
        : byUnit.entries
            .map((e) => '${formatQuantity(e.value)} ${e.key.toLowerCase()}')
            .join(' · ');
    final costsHidden = s.unavailable.contains('costs');
    return _Block(
      title: 'Material: compras y salidas',
      summary: costsHidden
          ? '${s.purchases.length} compras'
          : '${s.purchases.length} '
              '${s.purchases.length == 1 ? 'compra' : 'compras'} · '
              '${formatCop(s.purchasesTotal)}',
      children: [
        _Row(
          title: 'Ingresó',
          subtitle: '${s.materialIn.count} movimientos',
          trailing: qty(s.materialIn.quantityByUnit),
          spoken: 'Ingresó material: ${s.materialIn.count} movimientos, '
              '${qty(s.materialIn.quantityByUnit)}.',
        ),
        _Row(
          title: 'Salió',
          subtitle: '${s.materialOut.count} movimientos',
          trailing: qty(s.materialOut.quantityByUnit),
          spoken: 'Salió material: ${s.materialOut.count} movimientos, '
              '${qty(s.materialOut.quantityByUnit)}.',
        ),
        if (s.purchases.isNotEmpty) ...[
          const Divider(height: 1),
          for (final p in s.purchases)
            _Row(
              title: '${p.consecutive} · ${p.material}',
              subtitle: '${p.supplier} · ${p.quantity}',
              trailing: costsHidden
                  ? 'No disponible'
                  : (p.cost == null ? 'Sin costo' : formatCop(p.cost!)),
              spoken: 'Compra ${p.consecutive}, ${p.material}, ${p.supplier}, '
                  '${p.quantity}, '
                  '${costsHidden ? 'costo no disponible' : (p.cost == null ? 'sin costo cargado' : formatCop(p.cost!))}.',
            ),
          if (!costsHidden)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: _Line(
                'Total compras',
                formatCop(s.purchasesTotal),
                strong: true,
              ),
            ),
        ],
      ],
    );
  }
}

class _ActivityBlock extends StatelessWidget {
  const _ActivityBlock({required this.summary});
  final DaySummary summary;

  static IconData _icon(ActivityKind k) => switch (k) {
        ActivityKind.cash => Icons.point_of_sale_outlined,
        ActivityKind.sale => Icons.receipt_long_outlined,
        ActivityKind.payment => Icons.payments_outlined,
        ActivityKind.delivery => Icons.local_shipping_outlined,
        ActivityKind.expense => Icons.shopping_bag_outlined,
        ActivityKind.material => Icons.inventory_2_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final events = summary.activity;
    return _Block(
      title: 'Actividad del día',
      summary: '${events.length} movimientos · quién y a qué hora',
      children: _divided([
        for (final e in events)
          Semantics(
            container: true,
            label:
                '${formatTime(e.at)}, ${e.title}, ${e.detail}, por ${e.actor}.',
            child: ExcludeSemantics(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 68,
                      child: Text(
                        formatTime(e.at),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(
                      _icon(e.kind),
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.title, style: theme.textTheme.bodyMedium),
                          Text(
                            '${e.detail} · ${e.actor}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
