import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../domain/remission.dart';

/// PDF de una remisión, igual al formato impreso de CI Quality Group:
/// encabezado negro con el logo, datos del cliente y del conductor, tabla de
/// 12 renglones con pesos, observaciones y cuadros para firmar.
class RemissionPdf {
  RemissionPdf._();

  static const companyName = 'CI QUALITY GROUP SAS';
  static const companyNit = 'NIT: 901.361.037-9';

  static const _black = PdfColor.fromInt(0xFF000000);
  static const _white = PdfColor.fromInt(0xFFFFFFFF);
  static const _green = PdfColor.fromInt(0xFF34A835);
  static const _orange = PdfColor.fromInt(0xFFF57C00);
  static const _peach = PdfColor.fromInt(0xFFFDEBD9);
  static const _mint = PdfColor.fromInt(0xFFE4F1E3);

  static String filenameFor(Remission r) => 'Remision_${r.consecutive}.pdf';

  static Future<Uint8List> build(Remission r) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
    final logo = pw.MemoryImage(
      (await rootBundle.load('assets/images/logo_mark_dark.png'))
          .buffer
          .asUint8List(),
    );
    final doc = pw.Document(
      title: 'Remisión ${r.consecutive}',
      author: 'CI Quality Group',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => _page(r, logo),
      ),
    );
    return doc.save();
  }

  static pw.Widget _page(Remission r, pw.ImageProvider logo) {
    final d = r.data;
    final gap = pw.SizedBox(height: 7);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _header(r, logo),
        gap,
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 1)),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(color: _peach, child: _label('SEÑORES:', _peach)),
              pw.Container(
                decoration: const pw.BoxDecoration(
                  border: pw.Border(top: pw.BorderSide(width: 1)),
                ),
                child: _value(d.clientName, bold: true, size: 12),
              ),
            ],
          ),
        ),
        _table(
          widths: const [5, 1, 2.2],
          rows: [
            [
              _label('NIT', _mint),
              _label('DV', _mint),
              _label('FECHA', _mint),
            ],
            [
              _value(d.clientNit),
              _value(d.clientDv),
              _value(formatDate(d.date)),
            ],
          ],
        ),
        gap,
        _table(
          widths: const [5, 2.4, 2.8],
          rows: [
            [
              _label('DIRECCION:', _peach),
              _label('CIUDAD:', _peach),
              _label('DCTO. INTERNO', _peach),
            ],
            [
              _value(d.clientAddress),
              _value(d.clientCity),
              _value(d.internalDoc),
            ],
          ],
        ),
        gap,
        _table(
          widths: const [3.2, 4, 2],
          rows: [
            [
              _label('CONDUCTOR', _mint),
              _label('INFORMACION CONDUCTOR', _mint),
              _label('PLACA:', _mint),
            ],
            [
              _value(d.driverName, bold: true),
              _value(d.driverInfo),
              _value(d.plate, bold: true),
            ],
          ],
        ),
        gap,
        _table(
          widths: const [2.4, 4],
          rows: [
            [_label('ORIGEN DEL VIAJE', _peach), _value(d.originCity)],
            [_label('TIPO DE VEHICULO', _peach), _value(d.vehicleType)],
          ],
        ),
        gap,
        _items(d),
        gap,
        _footer(d),
      ],
    );
  }

  static pw.Widget _header(Remission r, pw.ImageProvider logo) {
    return pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
      child: pw.Column(
        children: [
          pw.SizedBox(
            height: 64,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Container(
                  width: 64,
                  height: 64,
                  color: _black,
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Image(logo),
                ),
                pw.Expanded(
                  flex: 5,
                  child: pw.Container(
                    color: _black,
                    alignment: pw.Alignment.center,
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Text(
                          companyName,
                          style: pw.TextStyle(
                            color: _white,
                            fontSize: 17,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          companyNit,
                          style: pw.TextStyle(
                            color: _white,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Container(
                    color: _green,
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'REMISION',
                      style: pw.TextStyle(
                        color: _white,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                width: 56,
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                alignment: pw.Alignment.center,
                color: _peach,
                child: pw.Text(
                  'No.',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Container(
                width: 70,
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  r.consecutive,
                  style: pw.TextStyle(
                    color: _orange,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _items(RemissionData d) {
    const widths = <int, pw.TableColumnWidth>{
      0: pw.FixedColumnWidth(34),
      1: pw.FlexColumnWidth(5),
      2: pw.FixedColumnWidth(46),
      3: pw.FixedColumnWidth(50),
      4: pw.FixedColumnWidth(62),
      5: pw.FixedColumnWidth(62),
      6: pw.FixedColumnWidth(66),
    };
    pw.Widget head(String t) => pw.Container(
          color: _green,
          height: 28,
          padding: const pw.EdgeInsets.symmetric(horizontal: 3),
          alignment: pw.Alignment.center,
          child: pw.Text(
            t,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: _white,
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        );
    pw.Widget cell(String t, {pw.Alignment a = pw.Alignment.center}) =>
        pw.Container(
          constraints: const pw.BoxConstraints(minHeight: 18),
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: 4),
          alignment: a,
          child: pw.Text(t, style: const pw.TextStyle(fontSize: 9.5)),
        );
    String w(num? n) => n == null ? '' : formatQuantity(n);

    final rows = <pw.TableRow>[
      pw.TableRow(
        children: [
          head('ITEMS'),
          head('DESCRIPCION DEL ARTICULO'),
          head('PACAS'),
          head('UNI DE\nMEDID'),
          head('PESO\nVACIO'),
          head('PESO\nLLENO'),
          head('PESO NETO'),
        ],
      ),
      for (var i = 0; i < RemissionData.maxItems; i++)
        pw.TableRow(
          children: i < d.items.length
              ? [
                  cell('${i + 1}'),
                  cell(d.items[i].description, a: pw.Alignment.centerLeft),
                  cell(d.items[i].bales?.toString() ?? ''),
                  cell(d.items[i].unit),
                  cell(w(d.items[i].emptyWeight)),
                  cell(w(d.items[i].fullWeight)),
                  cell(w(d.items[i].netWeight)),
                ]
              : [
                  cell('${i + 1}'),
                  cell(''),
                  cell(''),
                  cell(''),
                  cell(''),
                  cell(''),
                  cell(''),
                ],
        ),
    ];
    return pw.Column(
      children: [
        pw.Table(
          border: pw.TableBorder.all(width: 1),
          columnWidths: widths,
          children: rows,
        ),
        pw.Container(
          decoration: pw.BoxDecoration(
            color: _peach,
            border: pw.Border.all(width: 1),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    'PESO TOTAL',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
              pw.Container(
                width: 66,
                padding: const pw.EdgeInsets.all(4),
                color: _white,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  w(d.totalWeight),
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _footer(RemissionData d) {
    pw.Widget head(String t) => pw.Container(
          color: _black,
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: pw.Text(
            t,
            style: pw.TextStyle(
              color: _white,
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        );
    pw.Widget box(String t) => pw.Container(
          height: 58,
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(t, style: const pw.TextStyle(fontSize: 9.5)),
        );
    return pw.Table(
      border: pw.TableBorder.all(width: 1),
      columnWidths: const {
        0: pw.FlexColumnWidth(3),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(2),
      },
      children: [
        pw.TableRow(
          children: [
            head('OBSERVACIONES:'),
            head('TRANSPORTADO'),
            head('RECIBIDO'),
          ],
        ),
        pw.TableRow(children: [box(d.observations), box(''), box('')]),
      ],
    );
  }

  /// Tabla de bloque con bordes negros.
  static pw.Widget _table({
    required List<double> widths,
    required List<List<pw.Widget>> rows,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(width: 1),
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FlexColumnWidth(widths[i]),
      },
      children: [for (final r in rows) pw.TableRow(children: r)],
    );
  }

  static pw.Widget _label(String t, PdfColor bg) => pw.Container(
        color: bg,
        padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 6),
        child: pw.Text(
          t,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
      );

  static pw.Widget _value(String t, {bool bold = false, double size = 10}) =>
      pw.Container(
        constraints: const pw.BoxConstraints(minHeight: 20),
        padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 6),
        alignment: pw.Alignment.centerLeft,
        child: pw.Text(
          t,
          style: pw.TextStyle(
            fontSize: size,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );
}
