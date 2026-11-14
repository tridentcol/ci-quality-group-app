import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../domain/day_summary.dart';

/// Arma el PDF de una página con el resumen ejecutivo del día.
///
/// Una sola página por diseño: cada lista va recortada a unas pocas filas
/// ("y N más") para que el contenido siempre quepa, sin importar cuántas
/// ventas, abonos o gastos tuvo el día. Las cifras completas siguen en la
/// app.
class DaySummaryPdf {
  DaySummaryPdf._();

  static const _green = PdfColor.fromInt(0xFF1F5128);
  static const _ink = PdfColor.fromInt(0xFF1A1A1A);
  static const _muted = PdfColor.fromInt(0xFF666666);
  static const _line = PdfColor.fromInt(0xFFD9D9D9);
  static const _soft = PdfColor.fromInt(0xFFF1F5F1);
  static const _bad = PdfColor.fromInt(0xFFB3261E);

  static const _maxReceivers = 6;
  static const _maxDestinations = 4;
  static const _maxExpenses = 5;
  static const _maxMaterials = 3;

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
      title: 'Resumen del día ${summary.shift.businessDate}',
      author: 'CI Quality Group',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 24),
        build: (_) => _page(summary, generatedAt),
      ),
    );
    return doc.save();
  }

  // ---------------------------------------------------------------------
  // Página
  // ---------------------------------------------------------------------

  static pw.Widget _page(DaySummary s, DateTime generatedAt) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(s),
        pw.SizedBox(height: 12),
        _kpis(s),
        pw.SizedBox(height: 14),
        _receivedSection(s),
        pw.SizedBox(height: 12),
        _cashSection(s),
        pw.SizedBox(height: 12),
        _expensesSection(s),
        pw.SizedBox(height: 12),
        _materialSection(s),
        pw.Spacer(),
        pw.Divider(color: _line, thickness: 0.5),
        pw.Text(
          'Generado el ${formatDateTime(generatedAt)} · CI Quality Group',
          style: const pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
      ],
    );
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
                    'Resumen del día',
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
                    'Caja cerrada ${formatDateTime(closedAt)}'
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
    return pw.Row(
      children: [
        _kpi(
          'Vendido en el día',
          s.unavailable.contains('sales') ? null : formatCop(s.salesTotal),
          s.unavailable.contains('sales')
              ? ''
              : '${s.salesCount} ${s.salesCount == 1 ? 'venta' : 'ventas'}',
        ),
        pw.SizedBox(width: 8),
        _kpi(
          'Dinero recibido',
          formatCop(s.totalReceived),
          '${s.paymentsCount} ${s.paymentsCount == 1 ? 'abono' : 'abonos'}',
        ),
        pw.SizedBox(width: 8),
        _kpi(
          'Gastos',
          s.unavailable.contains('expenses')
              ? null
              : formatCop(s.expensesTotal),
          s.unavailable.contains('expenses')
              ? ''
              : '${s.expensesCount} ${s.expensesCount == 1 ? 'gasto' : 'gastos'}',
        ),
        pw.SizedBox(width: 8),
        _kpi(
          'Efectivo contado',
          formatCop(s.shift.countedCash ?? 0),
          s.shift.balances ? 'La caja cuadra' : 'Con diferencias',
          subtitleColor: s.shift.balances ? _muted : _bad,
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
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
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

  static pw.Widget _section(String title, pw.Widget child) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title.toUpperCase(),
          style: pw.TextStyle(
            fontSize: 8.5,
            color: _green,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        pw.SizedBox(height: 4),
        child,
      ],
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
                        headers: const ['Recibió', 'Efectivo', 'Transf.', 'Total'],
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

  static pw.Widget _expensesSection(DaySummary s) {
    if (s.unavailable.contains('expenses')) {
      return _section('Gastos del día', _empty('No disponible.'));
    }
    if (s.expensesCount == 0) {
      return _section('Gastos del día', _empty('Sin gastos registrados.'));
    }
    final top = s.topExpenses.take(_maxExpenses).toList();
    final hidden = s.topExpenses.length - top.length;
    final payers = s.expensesByPayer
        .take(4)
        .map((p) => '${p.name} ${formatCop(p.amount)}')
        .join('   ·   ');
    return _section(
      'Gastos del día',
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _table(
            headers: const ['Descripción', 'Pagó', 'Monto'],
            rows: [
              for (final e in top)
                [_clip(e.description, 48), e.paidBy, formatCop(e.amount)],
            ],
            widths: const [6, 3, 2],
            total: ['Total', '', formatCop(s.expensesTotal)],
          ),
          if (hidden > 0) _more(hidden),
          if (payers.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 3),
              child: pw.Text(
                'Quién pagó: $payers',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ),
        ],
      ),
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

  static pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    required List<int> widths,
    List<String>? total,
    Set<int> badLastColumnRows = const {},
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
          maxLines: 1,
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
              right: i > 0,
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
