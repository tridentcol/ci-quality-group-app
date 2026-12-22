import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../domain/day_summary.dart';

/// Arma el informe en PDF del cierre del día, con su detalle completo:
/// resultado, ventas con pago, dinero de ventas de otros días (aparte),
/// cuadre, gastos, compras y movimientos de material y la actividad del día
/// con quién y a qué hora. Crece en páginas según lo que haya.
class DaySummaryPdf {
  DaySummaryPdf._();

  static const _green = PdfColor.fromInt(0xFF1F5128);
  static const _ink = PdfColor.fromInt(0xFF1A1A1A);
  static const _muted = PdfColor.fromInt(0xFF666666);
  static const _line = PdfColor.fromInt(0xFFD9D9D9);
  static const _soft = PdfColor.fromInt(0xFFF1F5F1);
  static const _bad = PdfColor.fromInt(0xFFB3261E);
  static const _amberSoft = PdfColor.fromInt(0xFFFFF4DC);

  static const _maxReceivers = 30;
  static const _maxDestinations = 30;
  static const _maxExpenses = 80;
  static const _maxMaterials = 15;

  static Future<Uint8List> build(
    DaySummary summary, {
    required DateTime generatedAt,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
    final doc = pw.Document(
      title: 'Cierre de caja ${summary.shift.businessDate}',
      author: 'CI Quality Group',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    doc.addPage(
      pw.MultiPage(
        maxPages: 200,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 28),
        build: (_) => _content(summary),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Generado el ${formatDateTime(generatedAt)} · CI Quality Group',
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
            pw.Text(
              'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  // ---------------------------------------------------------------------
  // Página
  // ---------------------------------------------------------------------

  static List<pw.Widget> _content(DaySummary s) {
    pw.Widget gap([double h = 12]) => pw.SizedBox(height: h);
    return [
      _header(s),
      gap(),
      _kpis(s),
      gap(14),
      _resultSection(s),
      gap(),
      ..._salesSection(s),
      gap(),
      ..._otherPaymentsSection(s),
      gap(),
      _receivedSection(s),
      gap(),
      _cashSection(s),
      // Página 1: resumen y cuadre. Página 2 en adelante: el detalle. Cortar
      // en un punto fijo evita que un título quede solo al final de la hoja.
      pw.NewPage(),
      ..._expensesSection(s),
      gap(),
      ..._payoutsSection(s),
      gap(),
      ..._purchasesSection(s),
      gap(),
      _materialSection(s),
      gap(),
      ..._activitySection(s),
    ];
  }

  static pw.Widget _header(DaySummary s) {
    final shift = s.shift;
    final day = DateTime.tryParse(shift.businessDate);
    final closedAt = shift.closedAt;
    final by = shift.closedByName;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CI Quality Group',
                    style: pw.TextStyle(
                      fontSize: 11,
                      color: _green,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    shift.isDay ? 'Informe de caja' : 'Cierre de caja',
                    style: pw.TextStyle(
                      fontSize: 20,
                      color: _ink,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  day == null ? shift.businessDate : formatDate(day),
                  style: pw.TextStyle(
                    fontSize: 16,
                    color: _green,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (closedAt != null)
                  pw.Text(
                    shift.isDay
                        ? 'Con lo registrado hasta ${formatDateTime(closedAt)}'
                        : 'Caja cerrada ${formatDateTime(closedAt)}'
                            '${by == null ? '' : ' por $by'}',
                    style: const pw.TextStyle(fontSize: 8.5, color: _muted),
                  ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Container(height: 2, color: _green),
      ],
    );
  }

  static pw.Widget _kpis(DaySummary s) {
    final result = s.result;
    final n = s.salesToday.length;
    return pw.Row(
      children: [
        _kpi(
          'Vendido hoy (con pago)',
          s.unavailable.contains('sales') ? null : formatCop(s.salesTotal),
          s.unavailable.contains('sales')
              ? ''
              : '$n ${n == 1 ? 'venta' : 'ventas'}',
        ),
        pw.SizedBox(width: 8),
        _kpi(
          'Dinero recibido',
          formatCop(s.totalReceived),
          '${s.paymentsCount} ${s.paymentsCount == 1 ? 'abono' : 'abonos'}'
              '${s.otherPayments.isEmpty ? '' : ' · ${formatCop(s.otherPaymentsTotal)} de otros días'}',
        ),
        pw.SizedBox(width: 8),
        _kpi(
          'Resultado del día',
          result == null ? null : formatCop(result),
          'Vendido − gastos − pagos − compras',
          subtitleColor: (result ?? 0) < 0 ? _bad : _muted,
        ),
        pw.SizedBox(width: 8),
        if (s.shift.hasCount)
          _kpi(
            'Efectivo contado',
            formatCop(s.shift.countedCash ?? 0),
            s.shift.balances ? 'La caja cuadra' : 'Con diferencias',
            subtitleColor: s.shift.balances ? _muted : _bad,
          )
        else
          _kpi(
            'Efectivo cobrado',
            formatCop(s.cashReceived),
            'Sin conteo de caja',
          ),
      ],
    );
  }

  static pw.Widget _kpi(
    String label,
    String? value,
    String subtitle, {
    PdfColor subtitleColor = _muted,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.fromLTRB(9, 8, 9, 8),
        decoration: pw.BoxDecoration(
          color: _soft,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value ?? 'No disponible',
              style: pw.TextStyle(
                fontSize: value == null ? 10 : 13,
                color: value == null ? _muted : _green,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              subtitle,
              style: pw.TextStyle(fontSize: 7.5, color: subtitleColor),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Secciones
  // ---------------------------------------------------------------------

  static pw.Widget _title(String title) => pw.Text(
        title.toUpperCase(),
        style: pw.TextStyle(
          fontSize: 8.5,
          color: _green,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.8,
        ),
      );

  /// Sección con una tabla posiblemente larga. Una tabla dentro de una
  /// columna no se puede partir entre páginas con esta librería (falla con
  /// días grandes), así que: si es corta (hasta [max] filas) se mantiene
  /// junta con su título en un solo bloque; si es larga, título y contenido
  /// van sueltos en la lista de la página y la tabla fluye sola.
  static List<pw.Widget> _flow(
    String title,
    List<pw.Widget> body,
    int rows, {
    int max = 14,
  }) {
    if (rows <= max) {
      return [
        pw.Inseparable(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [_title(title), pw.SizedBox(height: 4), ...body],
          ),
        ),
      ];
    }
    return [_title(title), pw.SizedBox(height: 4), ...body];
  }

  static pw.Widget _section(String title, pw.Widget child) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [_title(title), pw.SizedBox(height: 4), child],
    );
  }

  static pw.Widget _receivedSection(DaySummary s) {
    final receivers = s.byReceiver.take(_maxReceivers).toList();
    final hiddenReceivers = s.byReceiver.length - receivers.length;
    final banks = s.byDestination.take(_maxDestinations).toList();
    final hiddenBanks = s.byDestination.length - banks.length;

    return _section(
      'A quién se le entregó el dinero',
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 6,
            child: s.byReceiver.isEmpty
                ? _empty('Sin abonos en este cierre.')
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _table(
                        headers: const [
                          'Recibió',
                          'Efectivo',
                          'Transf.',
                          'Total',
                        ],
                        rows: [
                          for (final r in receivers)
                            [
                              r.name,
                              formatCop(r.cash),
                              formatCop(r.transfer),
                              formatCop(r.total),
                            ],
                        ],
                        widths: const [3, 2, 2, 2],
                        total: [
                          'Total',
                          formatCop(s.cashReceived),
                          formatCop(s.transferReceived),
                          formatCop(s.totalReceived),
                        ],
                      ),
                      if (hiddenReceivers > 0) _more(hiddenReceivers),
                    ],
                  ),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            flex: 4,
            child: banks.isEmpty
                ? _empty('Sin transferencias.')
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _table(
                        headers: const ['Transferencias a', 'Monto'],
                        rows: [
                          for (final b in banks)
                            [b.name, formatCop(b.transfer)],
                        ],
                        widths: const [3, 2],
                      ),
                      if (hiddenBanks > 0) _more(hiddenBanks),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _cashSection(DaySummary s) {
    final shift = s.shift;
    if (!shift.hasCount) {
      // Día sin conteo: solo lo que dice el sistema.
      return _section(
        'Caja',
        _table(
          headers: const ['', 'Según el sistema'],
          rows: [
            ['Efectivo cobrado', formatCop(s.cashReceived)],
            ['Transferencias recibidas', formatCop(s.transferReceived)],
          ],
          widths: const [4, 3],
          total: ['Total cobrado', formatCop(s.totalReceived)],
        ),
      );
    }
    final cashDiff = shift.cashDiscrepancy ?? 0;
    final transferDiff = shift.transferDiscrepancy ?? 0;
    final reasons = <String>[
      if ((shift.cashDiscrepancyReason ?? '').trim().isNotEmpty)
        'Efectivo: ${shift.cashDiscrepancyReason!.trim()}',
      if ((shift.transferDiscrepancyReason ?? '').trim().isNotEmpty)
        'Transferencias: ${shift.transferDiscrepancyReason!.trim()}',
      if ((shift.note ?? '').trim().isNotEmpty) 'Nota: ${shift.note!.trim()}',
    ];
    return _section(
      'Cuadre de caja',
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _table(
            headers: const ['', 'Esperado', 'Contado', 'Diferencia'],
            rows: [
              [
                'Efectivo (con base ${formatCop(shift.openingFloat)})',
                formatCop(shift.expectedCash ?? 0),
                formatCop(shift.countedCash ?? 0),
                _diff(cashDiff),
              ],
              [
                'Transferencias',
                formatCop(shift.expectedTransfer ?? 0),
                formatCop(shift.confirmedTransfer ?? 0),
                _diff(transferDiff),
              ],
            ],
            widths: const [4, 2, 2, 2],
            badLastColumnRows: {
              if (cashDiff != 0) 0,
              if (transferDiff != 0) 1,
            },
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Retiro: ${formatCop(shift.withdrawalAmount ?? 0)}   ·   '
            'Quedó en caja: ${formatCop(shift.remainingCash ?? 0)}',
            style: const pw.TextStyle(fontSize: 8.5, color: _ink),
          ),
          for (final reason in reasons)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                reason,
                style: const pw.TextStyle(fontSize: 8, color: _muted),
                maxLines: 2,
              ),
            ),
        ],
      ),
    );
  }

  static List<pw.Widget> _expensesSection(DaySummary s) => _outflowSection(
        s,
        title: 'Gastos del día',
        empty: 'Sin gastos registrados.',
        count: s.expensesCount,
        lines: s.topExpenses,
        payers: s.expensesByPayer,
        total: s.expensesTotal,
      );

  static List<pw.Widget> _payoutsSection(DaySummary s) => _outflowSection(
        s,
        title: 'Pagos del día',
        empty: 'Sin pagos registrados.',
        count: s.payoutsCount,
        lines: s.topPayouts,
        payers: s.payoutsByPayer,
        total: s.payoutsTotal,
      );

  static List<pw.Widget> _outflowSection(
    DaySummary s, {
    required String title,
    required String empty,
    required int count,
    required List<ExpenseLine> lines,
    required List<({String name, num amount})> payers,
    required num total,
  }) {
    if (s.unavailable.contains('expenses')) {
      return _flow(title, [_empty('No disponible.')], 0);
    }
    if (count == 0) {
      return _flow(title, [_empty(empty)], 0);
    }
    final top = lines.take(_maxExpenses).toList();
    final hidden = lines.length - top.length;
    final who = payers
        .take(4)
        .map((p) => '${p.name} ${formatCop(p.amount)}')
        .join('   ·   ');
    return _flow(
      title,
      [
        _table(
          headers: const ['Motivo', 'Lo hizo', 'De dónde sale', 'Monto'],
          rows: [
            for (final e in top)
              [
                _clip(
                  e.category == null
                      ? e.description
                      : '${e.description} (${e.category})',
                  60,
                ),
                _clip(
                  e.registeredBy == null || e.registeredBy == e.paidBy
                      ? e.paidBy
                      : '${e.paidBy} · reg. ${e.registeredBy}',
                  30,
                ),
                _clip(e.fundingSource ?? '—', 28),
                formatCop(e.amount),
              ],
          ],
          widths: const [6, 3, 3, 2],
          total: ['Total', '', '', formatCop(total)],
        ),
        if (hidden > 0) _more(hidden),
        if (who.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(
              'Quién lo hizo: $who',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
      ],
      top.length,
    );
  }

  static pw.Widget _materialSection(DaySummary s) {
    if (s.unavailable.contains('material')) {
      return _section('Material del día', _empty('No disponible.'));
    }
    return _section(
      'Material del día',
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: _materialBox('Ingresos', s.materialIn)),
          pw.SizedBox(width: 10),
          pw.Expanded(child: _materialBox('Salidas', s.materialOut)),
        ],
      ),
    );
  }

  static pw.Widget _materialBox(String title, MaterialSummary m) {
    final top = m.topMaterials.take(_maxMaterials).toList();
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line, width: 0.6),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    color: _ink,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Text(
                m.count == 0
                    ? 'Sin movimientos'
                    : '${m.count} ${m.count == 1 ? 'movimiento' : 'movimientos'}',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ),
          if (m.count > 0) ...[
            pw.SizedBox(height: 3),
            pw.Text(
              _quantity(m.quantityByUnit),
              style: pw.TextStyle(
                fontSize: 12,
                color: _green,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 3),
            for (final t in top)
              pw.Row(
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      _clip(t.label, 26),
                      style: const pw.TextStyle(fontSize: 8, color: _ink),
                    ),
                  ),
                  pw.Text(
                    _quantity(t.quantityByUnit),
                    style: const pw.TextStyle(fontSize: 8, color: _muted),
                  ),
                ],
              ),
            if (m.topMaterials.length > top.length)
              pw.Text(
                'y ${m.topMaterials.length - top.length} más',
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Piezas
  // ---------------------------------------------------------------------

  static pw.Widget _resultSection(DaySummary s) {
    final result = s.result;
    String v(String key, num value) =>
        s.unavailable.contains(key) ? 'No disponible' : formatCop(value);
    return _section(
      'Resultado del día',
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _table(
            headers: const ['Concepto', 'Valor'],
            rows: [
              ['Vendido hoy (ventas con pago)', v('sales', s.salesTotal)],
              ['− Gastos de bodega', v('expenses', s.expensesTotal)],
              ['− Pagos', v('expenses', s.payoutsTotal)],
              [
                '− Compras de material',
                v('costs', s.purchasesTotal),
              ],
            ],
            widths: const [6, 3],
            total: [
              'Resultado',
              result == null ? 'No disponible' : formatCop(result),
            ],
          ),
          if (s.purchasesWithoutCost > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 3),
              child: pw.Text(
                '${s.purchasesWithoutCost} ingreso(s) de material sin costo '
                'cargado: la compra real puede ser mayor.',
                style: const pw.TextStyle(fontSize: 8, color: _bad),
              ),
            ),
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(
              'El dinero de ventas de otros días no entra al resultado: esa '
              'venta ya se contó el día en que se hizo.',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _salesSection(DaySummary s) {
    if (s.unavailable.contains('sales')) {
      return _flow('Ventas de hoy con pago', [_empty('No disponible.')], 0);
    }
    final notes = <String>[
      if (s.unpaidCount > 0)
        '${s.unpaidCount} ${s.unpaidCount == 1 ? 'venta sin ningún pago no cuenta' : 'ventas sin ningún pago no cuentan'} '
            '(${formatCop(s.unpaidTotal)}).',
      if (s.canceledCount > 0)
        '${s.canceledCount} ${s.canceledCount == 1 ? 'venta cancelada' : 'ventas canceladas'}, fuera del total.',
    ];
    return _flow(
      'Ventas de hoy con pago (total o parcial)',
      [
        if (s.salesToday.isEmpty)
          _empty('Ninguna venta de hoy tuvo pago.')
        else
          _table(
            headers: const [
              'Venta',
              'Hora',
              'Cliente',
              'Registró',
              'Total',
              'Cobrado hoy',
              'Saldo',
            ],
            rows: [
              for (final l in s.salesToday)
                [
                  l.consecutive,
                  formatTime(l.createdAt),
                  _clip(l.client, 22),
                  _clip(l.createdByName, 14),
                  formatCop(l.total),
                  formatCop(l.paidInWindow),
                  formatCop(l.outstanding),
                ],
            ],
            widths: const [2, 3, 4, 3, 3, 3, 3],
            leftCols: const {0, 1, 2, 3},
            total: [
              'Total',
              '',
              '',
              '',
              formatCop(s.salesTotal),
              formatCop(s.paidFromTodaySales),
              '',
            ],
          ),
        for (final n in notes)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(
              n,
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
      ],
      s.salesToday.length,
    );
  }

  static List<pw.Widget> _otherPaymentsSection(DaySummary s) {
    const title = 'Dinero de ventas de otros días (no es venta de hoy)';
    if (s.otherPayments.isEmpty) {
      return _flow(
        title,
        [_empty('No entró dinero de ventas de otros días.')],
        0,
      );
    }
    final table = _table(
      headers: const ['Tipo', 'Venta', 'Cliente', 'Hora', 'Recibió', 'Monto'],
      rows: [
        for (final p in s.otherPayments)
          [
            p.kind.label,
            '${p.consecutive}${p.saleDate == null ? '' : ' (${formatDate(p.saleDate!)})'}',
            _clip(p.client, 20),
            formatTime(p.at),
            _clip(p.receivedBy, 14),
            formatCop(p.amount),
          ],
      ],
      widths: const [4, 5, 4, 3, 3, 3],
      leftCols: const {0, 1, 2, 3, 4},
      total: [
        'Total de otros días',
        '',
        '',
        '',
        '',
        formatCop(s.otherPaymentsTotal),
      ],
    );
    final many = s.otherPayments.length > 14;
    return _flow(
      title,
      [
        // El fondo ámbar los distingue de lo vendido hoy; en listas largas se
        // omite porque un contenedor no se puede partir entre páginas.
        many
            ? table
            : pw.Container(
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(
                  color: _amberSoft,
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: table,
              ),
      ],
      s.otherPayments.length,
    );
  }

  static List<pw.Widget> _purchasesSection(DaySummary s) {
    if (s.unavailable.contains('material')) {
      return _flow('Compras de material', [_empty('No disponible.')], 0);
    }
    if (s.purchases.isEmpty) {
      return _flow(
        'Compras de material',
        [_empty('No hubo ingresos de material.')],
        0,
      );
    }
    final costsHidden = s.unavailable.contains('costs');
    return _flow(
      'Compras de material',
      [
        _table(
          headers: const [
            'Ingreso',
            'Proveedor',
            'Material',
            'Cantidad',
            'Costo',
          ],
          rows: [
            for (final p in s.purchases)
              [
                p.consecutive,
                _clip(p.supplier, 22),
                _clip(p.material, 18),
                p.quantity,
                costsHidden
                    ? 'No disponible'
                    : (p.cost == null ? 'Sin costo' : formatCop(p.cost!)),
              ],
          ],
          widths: const [2, 4, 4, 3, 3],
          leftCols: const {0, 1, 2},
          total: costsHidden
              ? null
              : ['Total', '', '', '', formatCop(s.purchasesTotal)],
        ),
      ],
      s.purchases.length,
    );
  }

  static List<pw.Widget> _activitySection(DaySummary s) {
    return _flow(
      'Actividad del día: qué se hizo, quién y a qué hora',
      [
        _table(
          headers: const ['Hora', 'Qué pasó', 'Detalle', 'Quién'],
          rows: [
            for (final e in s.activity)
              [
                formatTime(e.at),
                _clip(e.title, 54),
                _clip(e.detail, 36),
                _clip(e.actor, 24),
              ],
          ],
          widths: const [3, 8, 5, 4],
          leftCols: const {0, 1, 2, 3},
        ),
      ],
      s.activity.length,
    );
  }

  static pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    required List<int> widths,
    List<String>? total,
    Set<int> badLastColumnRows = const {},
    Set<int> leftCols = const {0},
  }) {
    pw.Widget cell(
      String text, {
      bool header = false,
      bool strong = false,
      bool right = false,
      PdfColor color = _ink,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: pw.Text(
          text,
          maxLines: 2,
          textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: header ? 7.5 : 8.5,
            color: header ? _muted : color,
            fontWeight: (header || strong) ? pw.FontWeight.bold : null,
          ),
        ),
      );
    }

    pw.TableRow row(
      List<String> cells, {
      bool header = false,
      bool strong = false,
      int? index,
    }) {
      return pw.TableRow(
        decoration: header
            ? const pw.BoxDecoration(color: _soft)
            : (strong ? const pw.BoxDecoration(color: _soft) : null),
        children: [
          for (var i = 0; i < cells.length; i++)
            cell(
              cells[i],
              header: header,
              strong: strong,
              right: !leftCols.contains(i),
              color: (!header &&
                      i == cells.length - 1 &&
                      index != null &&
                      badLastColumnRows.contains(index))
                  ? _bad
                  : _ink,
            ),
        ],
      );
    }

    return pw.Table(
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FlexColumnWidth(widths[i].toDouble()),
      },
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.4),
        bottom: pw.BorderSide(color: _line, width: 0.4),
      ),
      children: [
        row(headers, header: true),
        for (var i = 0; i < rows.length; i++) row(rows[i], index: i),
        if (total != null) row(total, strong: true),
      ],
    );
  }

  static pw.Widget _empty(String text) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Text(
          text,
          style: const pw.TextStyle(fontSize: 8.5, color: _muted),
        ),
      );

  static pw.Widget _more(int n) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 2, left: 5),
        child: pw.Text(
          'y $n más',
          style: const pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
      );

  static String _diff(num value) {
    if (value == 0) return 'Cuadra';
    return '${value > 0 ? 'Sobra' : 'Falta'} ${formatCop(value.abs())}';
  }

  static String _clip(String text, int max) =>
      text.length <= max ? text : '${text.substring(0, max - 1).trimRight()}…';

  static String _unit(String unit) =>
      unit.toLowerCase().startsWith('kilogramo') ? 'kg' : unit.toLowerCase();

  static String _quantity(Map<String, num> byUnit) {
    if (byUnit.isEmpty) return '—';
    return byUnit.entries
        .map((e) => '${formatQuantity(e.value)} ${_unit(e.key)}')
        .join(' · ');
  }
}
