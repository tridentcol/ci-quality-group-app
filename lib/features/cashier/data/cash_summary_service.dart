import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../expenses/domain/expense.dart';
import '../../material/domain/material_entry.dart';
import '../../sales/domain/payment.dart';
import '../../sales/domain/sale.dart';
import '../domain/cash_shift.dart';
import '../domain/day_summary.dart';
import 'cash_summary_settings_repository.dart';
import 'day_summary_pdf.dart';

/// Resultado de intentar enviar el resumen de un cierre.
enum CashSummaryOutcome {
  /// Se encoló el correo.
  sent,

  /// No se envió porque el resumen está desactivado o no hay destinatarios.
  notConfigured,
}

typedef CashSummaryResult = ({
  CashSummaryOutcome outcome,
  List<String> to,
  bool attached,
});

/// Estado guardado del envío del resumen de un cierre
/// (`cash_summaries/{shiftId}`).
class CashSummaryRecord {
  const CashSummaryRecord({
    required this.status,
    required this.to,
    required this.attached,
    this.sentAt,
    this.error,
  });

  final String status;
  final List<String> to;
  final bool attached;
  final DateTime? sentAt;
  final String? error;

  bool get wasSent => status == 'sent';

  factory CashSummaryRecord.fromMap(Map<String, dynamic> data) {
    final sentAt = data['sentAt'];
    return CashSummaryRecord(
      status: (data['status'] as String?) ?? 'failed',
      to: ((data['to'] as List?) ?? const []).cast<String>(),
      attached: (data['attached'] as bool?) ?? false,
      sentAt: sentAt is Timestamp ? AppClock.fromInstant(sentAt.toDate()) : null,
      error: data['error'] as String?,
    );
  }
}

/// Arma el resumen del día de un cierre, genera su PDF y lo envía por
/// correo (colección `mail`, que consume la extensión
/// `firestore-send-email`).
///
/// Corre en el cliente, justo después de cerrar la caja: no hay Cloud
/// Functions. Si el envío falla o la app se cierra antes, el cierre queda
/// guardado igual y el resumen se puede reenviar después desde el
/// historial: el cierre es inmutable, así que el PDF sale idéntico.
class CashSummaryService {
  CashSummaryService(this._firestore, this._settings);

  final FirebaseFirestore _firestore;
  final CashSummarySettingsRepository _settings;

  /// Un documento de Firestore admite ~1 MiB y el adjunto viaja en base64
  /// dentro del doc de `mail`. El PDF real pesa ~20 KB; este tope es solo
  /// una red de seguridad: pasado el límite se envía el correo sin adjunto
  /// (las cifras igual van en el cuerpo).
  static const _maxAttachmentBase64 = 800 * 1024;

  Timestamp _ts(DateTime d) => Timestamp.fromDate(AppClock.toInstant(d));

  /// Lee los datos del día y calcula el resumen. Los abonos son
  /// imprescindibles; si alguna otra sección no se puede leer (ej. falta de
  /// permiso), queda marcada como no disponible en vez de mostrar ceros.
  Future<DaySummary> build(CashShift shift) async {
    final closedAt = shift.closedAt;
    if (closedAt == null) {
      throw StateError('El cierre todavía no está cerrado.');
    }
    final day = DateTime.tryParse(shift.businessDate) ?? closedAt;
    final start = startOfDay(day);
    final end = endOfDay(day);

    final paymentsSnap = await _firestore
        .collectionGroup('payments')
        .where('registeredAt', isGreaterThan: _ts(shift.periodStart))
        .where('registeredAt', isLessThanOrEqualTo: _ts(closedAt))
        .get();
    final payments = paymentsSnap.docs.map(SalePayment.fromSnapshot).toList();
    // El abono vive en `sales/{saleId}/payments/{id}`: de ahí sale la venta.
    final saleIdByPayment = {
      for (final d in paymentsSnap.docs)
        if (d.reference.parent.parent != null)
          d.id: d.reference.parent.parent!.id,
    };

    final unavailable = <String>{};
    Future<List<T>> section<T>(
      String name,
      String collection,
      T Function(DocumentSnapshot<Map<String, dynamic>>) decode,
    ) async {
      try {
        final snap = await _firestore
            .collection(collection)
            .where('date', isGreaterThanOrEqualTo: _ts(start))
            .where('date', isLessThanOrEqualTo: _ts(end))
            .get();
        return snap.docs.map(decode).toList();
      } catch (_) {
        unavailable.add(name);
        return <T>[];
      }
    }

    final sales = await section<Sale>(
      'sales',
      FirestorePaths.sales,
      Sale.fromSnapshot,
    );
    final expenses = await section<Expense>(
      'expenses',
      FirestorePaths.expenses,
      Expense.fromSnapshot,
    );
    final material = await section<MaterialEntry>(
      'material',
      FirestorePaths.materialEntries,
      MaterialEntry.fromSnapshot,
    );

    // Ventas de otros días que recibieron dinero en la ventana del cierre.
    final dayIds = {for (final s in sales) s.id};
    final otherSales = <String, Sale>{};
    final missing = {
      for (final id in saleIdByPayment.values)
        if (!dayIds.contains(id)) id,
    };
    await Future.wait([
      for (final id in missing)
        _firestore
            .collection(FirestorePaths.sales)
            .doc(id)
            .get()
            .then((snap) {
          if (snap.exists) otherSales[id] = Sale.fromSnapshot(snap);
        }).catchError((_) {}),
    ]);

    // Costos de compra: solo los lee la gerencia. Sin permiso, el resultado
    // del día queda como "No disponible" en vez de calcularse sin costos.
    Map<String, num>? costs;
    final ingresoIds = [
      for (final m in material)
        if (m.type == MaterialMovementType.ingreso) m.id,
    ];
    if (ingresoIds.isEmpty) {
      costs = <String, num>{};
    } else {
      try {
        final snap = await _firestore
            .collection(FirestorePaths.materialCosts)
            .get();
        costs = {
          for (final d in snap.docs)
            if (ingresoIds.contains(d.id))
              d.id: (d.data()['totalCost'] as num?) ?? 0,
        };
      } catch (_) {
        costs = null;
      }
    }

    return DaySummary.compute(
      shift: shift,
      sales: sales,
      payments: payments,
      saleIdByPayment: saleIdByPayment,
      otherSales: otherSales,
      expenses: expenses,
      material: material,
      costs: costs,
      unavailable: unavailable,
    );
  }

  /// Informe en PDF del cierre [shift].
  Future<Uint8List> buildPdf(CashShift shift) async {
    final summary = await build(shift);
    return DaySummaryPdf.build(summary, generatedAt: AppClock.now());
  }

  static String filenameFor(CashShift shift) =>
      'Cierre_de_caja_${shift.businessDate}.pdf';

  /// Genera el PDF del cierre [shift] y lo encola por correo a los
  /// destinatarios configurados, dejando el resultado en
  /// `cash_summaries/{shift.id}`. Si el resumen está desactivado o sin
  /// destinatarios, no hace nada y lo informa.
  ///
  /// Si algo falla, deja el error registrado (para mostrar "no se envió" y
  /// ofrecer reenviar) y relanza.
  Future<CashSummaryResult> sendForShift(
    CashShift shift,
    AppUser actor,
  ) async {
    final settings = await _settings.get();
    if (settings == null || !settings.canSend) {
      return (
        outcome: CashSummaryOutcome.notConfigured,
        to: const <String>[],
        attached: false,
      );
    }
    final to = settings.recipientEmails;
    try {
      final summary = await build(shift);
      final pdf = await DaySummaryPdf.build(
        summary,
        generatedAt: AppClock.now(),
      );
      final base64Pdf = base64Encode(pdf);
      final attach = base64Pdf.length <= _maxAttachmentBase64;

      await _firestore.collection(FirestorePaths.mail).add({
        'to': to,
        'message': {
          'subject': 'Resumen del día ${_dayLabel(shift)} — CI Quality Group',
          'html': _html(summary, attached: attach),
          if (attach)
            'attachments': [
              {
                'filename': filenameFor(shift),
                'content': base64Pdf,
                'encoding': 'base64',
                'contentType': 'application/pdf',
              },
            ],
        },
      });
      await _record(shift, actor, status: 'sent', to: to, attached: attach);
      return (outcome: CashSummaryOutcome.sent, to: to, attached: attach);
    } catch (e) {
      try {
        await _record(
          shift,
          actor,
          status: 'failed',
          to: to,
          attached: false,
          error: e.toString(),
        );
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _record(
    CashShift shift,
    AppUser actor, {
    required String status,
    required List<String> to,
    required bool attached,
    String? error,
  }) {
    return _firestore
        .collection(FirestorePaths.cashSummaries)
        .doc(shift.id)
        .set({
      'businessDate': shift.businessDate,
      'status': status,
      'to': to,
      'attached': attached,
      'sentAt': FieldValue.serverTimestamp(),
      'sentBy': actor.uid,
      'sentByName': actor.fullName,
      'error': error,
    });
  }

  Stream<CashSummaryRecord?> watchRecord(String shiftId) {
    return _firestore
        .collection(FirestorePaths.cashSummaries)
        .doc(shiftId)
        .snapshots()
        .map((snap) {
      final data = snap.data();
      return data == null ? null : CashSummaryRecord.fromMap(data);
    });
  }

  // ---------------------------------------------------------------------
  // Cuerpo del correo
  // ---------------------------------------------------------------------

  static const _esc = HtmlEscape();

  static String _dayLabel(CashShift shift) {
    final day = DateTime.tryParse(shift.businessDate);
    return day == null ? shift.businessDate : formatDate(day);
  }

  /// Las cifras clave van también en el cuerpo: el correo es útil aunque el
  /// adjunto no se pueda abrir. Todo el texto de usuario se escapa.
  static String _html(DaySummary s, {required bool attached}) {
    String row(String label, String value, {bool strong = false}) =>
        '<tr><td style="padding:4px 12px 4px 0;color:#555">${_esc.convert(label)}'
        '</td><td style="padding:4px 0;text-align:right;'
        '${strong ? 'font-weight:700;' : ''}">${_esc.convert(value)}</td></tr>';

    final shift = s.shift;
    final result = s.result;
    final rows = StringBuffer()
      ..write(row(
        'Vendido hoy (con pago)',
        s.unavailable.contains('sales')
            ? 'No disponible'
            : '${formatCop(s.salesTotal)} (${s.salesToday.length} ventas)',
        strong: true,
      ),)
      ..write(row(
        'Dinero recibido',
        '${formatCop(s.totalReceived)} (efectivo ${formatCop(s.cashReceived)}'
            ' · transferencias ${formatCop(s.transferReceived)})',
      ),);
    if (s.otherPayments.isNotEmpty) {
      rows.write(row(
        '   · De ventas de otros días',
        '${formatCop(s.otherPaymentsTotal)} (${s.otherPayments.length} abonos)',
      ),);
    }
    for (final r in s.byReceiver.take(6)) {
      rows.write(row('   · Recibió ${r.name}', formatCop(r.total)));
    }
    rows
      ..write(row(
        'Efectivo contado',
        '${formatCop(shift.countedCash ?? 0)} (esperado '
            '${formatCop(shift.expectedCash ?? 0)})',
      ),)
      ..write(row(
        'Cuadre',
        shift.balances ? 'La caja cuadra' : 'Con diferencias',
      ),)
      ..write(row(
        'Gastos',
        s.unavailable.contains('expenses')
            ? 'No disponible'
            : '${formatCop(s.expensesTotal)} (${s.expensesCount})',
      ),)
      ..write(row(
        'Compras de material',
        s.unavailable.contains('costs')
            ? 'No disponible'
            : '${formatCop(s.purchasesTotal)} (${s.purchases.length})',
      ),)
      ..write(row(
        'Resultado del día',
        result == null ? 'No disponible' : formatCop(result),
        strong: true,
      ),);

    final closedBy = shift.closedByName;
    return '<div style="font-family:Arial,sans-serif;max-width:560px;color:#1a1a1a">'
        '<h2 style="margin:0 0 4px;color:#1F5128">Resumen del día '
        '${_esc.convert(_dayLabel(shift))}</h2>'
        '<p style="margin:0 0 14px;color:#666;font-size:13px">CI Quality Group'
        '${closedBy == null ? '' : ' · caja cerrada por ${_esc.convert(closedBy)}'}'
        '</p>'
        '<table style="border-collapse:collapse;font-size:14px;width:100%">'
        '$rows</table>'
        '<p style="margin:16px 0 0;color:#666;font-size:12px">'
        '${attached ? 'El detalle va en el PDF adjunto.' : 'No se pudo adjuntar el PDF por su tamaño; el detalle está en la app.'}'
        '</p></div>';
  }
}

final cashSummaryServiceProvider = Provider<CashSummaryService>((ref) {
  return CashSummaryService(
    FirebaseFirestore.instance,
    ref.watch(cashSummarySettingsRepositoryProvider),
  );
});

/// Estado del envío del resumen de un cierre (`null` si nunca se intentó).
final cashSummaryRecordProvider =
    StreamProvider.family.autoDispose<CashSummaryRecord?, String>((ref, id) {
  ref.watch(authStateProvider);
  return ref.watch(cashSummaryServiceProvider).watchRecord(id);
});
