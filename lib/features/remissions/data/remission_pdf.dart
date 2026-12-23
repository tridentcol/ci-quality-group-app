import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/dates.dart';
import '../domain/remission.dart';

/// PDF de una remisión: un recibo pequeño (media hoja) con lo que piden en
/// un control de carretera y nada más.
class RemissionPdf {
  RemissionPdf._();

  static const _green = PdfColor.fromInt(0xFF1F5128);
  static const _ink = PdfColor.fromInt(0xFF1A1A1A);
  static const _muted = PdfColor.fromInt(0xFF666666);
  static const _line = PdfColor.fromInt(0xFFD9D9D9);

  static String filenameFor(Remission r) => '${r.consecutive}.pdf';

  static Future<Uint8List> build(
    Remission r, {
    required DateTime generatedAt,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
    final doc = pw.Document(
      title: 'Remisión ${r.consecutive}',
      author: r.originCompany,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 26),
        build: (_) => _content(r),
        footer: (_) => pw.Text(
          'Generada el ${formatDateTime(generatedAt)}',
          style: const pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
      ),
    );
    return doc.save();
  }

  static List<pw.Widget> _content(Remission r) {
    return [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  r.originCompany.toUpperCase(),
                  style: pw.TextStyle(
                    fontSize: 9,
                    color: _green,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Remisión de transporte',
                  style: pw.TextStyle(
                    fontSize: 18,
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
                r.consecutive,
                style: pw.TextStyle(
                  fontSize: 15,
                  color: _green,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                formatDate(r.date),
                style: const pw.TextStyle(fontSize: 10, color: _muted),
              ),
            ],
          ),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Divider(color: _green, thickness: 1.4, height: 1),
      pw.SizedBox(height: 14),
      _pair(
        _field('Origen', r.originCity, detail: r.originCompany),
        _field('Destino', r.destinationCity, detail: r.recipient),
      ),
      pw.SizedBox(height: 14),
      _field('Mercancía', r.goods, big: true),
      pw.SizedBox(height: 14),
      pw.Divider(color: _line, height: 1),
      pw.SizedBox(height: 12),
      _field('Conductor', r.driverName),
      pw.SizedBox(height: 8),
      _pair(
        _field('Cédula', r.driverIdNumber),
        _field('Teléfono', r.driverPhone),
      ),
      pw.SizedBox(height: 14),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _green, width: 1.2),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'PLACA DEL VEHÍCULO',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.Text(
              r.plate,
              style: pw.TextStyle(
                fontSize: 20,
                color: _ink,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  static pw.Widget _pair(pw.Widget a, pw.Widget b) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: a),
          pw.SizedBox(width: 16),
          pw.Expanded(child: b),
        ],
      );

  static pw.Widget _field(
    String label,
    String value, {
    String? detail,
    bool big = false,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label.toUpperCase(),
          style: const pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: big ? 12 : 11,
            color: _ink,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (detail != null && detail.isNotEmpty) ...[
          pw.SizedBox(height: 1),
          pw.Text(
            detail,
            style: const pw.TextStyle(fontSize: 9.5, color: _muted),
          ),
        ],
      ],
    );
  }
}
