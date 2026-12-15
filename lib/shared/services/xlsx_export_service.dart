import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/expenses/domain/expense.dart';
import '../../features/hours/domain/hours_categories.dart';
import '../../features/hours/domain/hours_entry.dart';
import '../../features/sales/domain/payment.dart';
import '../../features/sales/domain/sale.dart';
// Conditional import: en native (Android/iOS) usa path_provider+share_plus,
// en web usa Blob + anchor download. Mismo API público `deliverBytes`.
import '_export_io.dart' if (dart.library.html) '_export_web.dart' as deliver;

/// Exporta colecciones de datos a `.xlsx` y abre el share sheet del sistema
/// para que el admin lo envíe por correo, WhatsApp o lo guarde en Drive.
class XlsxExportService {
  XlsxExportService._();

  /// Entrega un PDF con el mismo mecanismo que los Excel: share sheet en
  /// native y descarga en web.
  static Future<void> deliverPdf({
    required BuildContext context,
    required List<int> bytes,
    required String filename,
    required String subject,
    required String message,
  }) {
    return deliver.deliverFiles(
      files: [
        deliver.ExportFile(
          bytes: bytes,
          filename: filename,
          mimeType: 'application/pdf',
        ),
      ],
      subject: subject,
      message: message,
      sharePositionOrigin: _shareOrigin(context),
    );
  }

  static const _headerHexBg = '#1F5128';
  static const _headerHexFg = '#FFFFFF';
  static const _summaryHexBg = '#E8F0E9';

  /// Calcula la posición de origen para el share sheet en iPad. iOS exige
  /// un `Rect` ancla cuando es iPad o el sistema crashea con assertion.
  /// Para iPhone es opcional. Usamos un cuadro pequeño en la esquina
  /// superior derecha (donde típicamente está el botón de exportar) como
  /// fallback razonable cuando no tenemos un widget origin específico.
  static Rect _shareOrigin(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Rect.fromLTWH(size.width - 80, 80, 40, 40);
  }

  // -------------------- VENTAS --------------------

  /// Exporta una lista de ventas en formato tabular (una venta por fila).
  /// Filtra por rango antes de generar; si la lista llega vacía, lanza error
  /// para que el caller muestre snackbar.
  ///
  /// `paymentsBySaleId` (opcional): mapa saleId → payments para hidratar
  /// las columnas de pago en ventas del flujo nuevo (`paymentMethod` en
  /// blanco). Sin este mapa, esas ventas exportan método/efectivo/
  /// transferencia/payer vacíos aunque tengan dinero cobrado en la
  /// subcolección de payments. El caller (sales_list_screen) hace la
  /// query del collection group una vez y pasa el agregado.
  static Future<void> exportSales({
    required BuildContext context,
    required List<Sale> sales,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    Map<String, List<SalePayment>> paymentsBySaleId = const {},
  }) async {
    if (sales.isEmpty) {
      throw StateError('No hay ventas en el rango seleccionado.');
    }

    final excel = Excel.createExcel();
    excel.delete('Sheet1');
    final sheet = excel['Ventas'];

    final headers = <String>[
      'Consecutivo',
      'Fecha',
      'Tipo documento',
      'Número documento',
      'Cliente',
      'Comisionista',
      'Material',
      'Tipo lámina',
      'Unidad',
      'Cantidad',
      'Valor unitario',
      'Valor total',
      'Método de pago',
      'Efectivo',
      'Transferencia',
      'Destino transferencia',
      'Quién recibe',
      'Registrada por',
      'Registrada el',
      // Columna nueva al final: no corre las que ya existían.
      'Teléfono cliente',
    ];

    // Anchos pensados para los datos típicos: consecutivos cortos,
    // nombres y materiales más anchos, valores monetarios con espacio.
    final widths = <double>[
      14, // Consecutivo
      12, // Fecha
      14, // Tipo doc
      18, // Núm doc
      28, // Cliente
      22, // Comisionista
      18, // Material
      18, // Tipo lámina
      12, // Unidad
      12, // Cantidad
      16, // Valor unit
      18, // Valor total
      16, // Método pago
      16, // Efectivo
      16, // Transferencia
      22, // Destino transferencia
      24, // Quién recibe
      22, // Registrada por
      22, // Registrada el
      16, // Teléfono cliente
    ];

    sheet.appendRow(headers.map<CellValue>((h) => TextCellValue(h)).toList());

    final dateFmt = DateFormat('dd/MM/yyyy', 'es_CO');
    final dateTimeFmt = DateFormat('dd/MM/yyyy h:mm a', 'es_CO');

    final sorted = [...sales]..sort((a, b) => a.date.compareTo(b.date));
    for (final s in sorted) {
      // Para ventas del flujo nuevo (`paymentMethod` vacío en el doc
      // padre, los datos reales viven en payments) agregamos los
      // payments del mapa entrante. Para ventas legacy seguimos
      // tomando los valores del doc Sale.
      final payInfo = _SalePaymentSummary.from(
        s,
        paymentsBySaleId[s.id] ?? const [],
      );
      // Una venta con N items se despliega como N filas que comparten el
      // consecutivo + datos generales. Los montos de pago aparecen solo
      // en la primera fila para no duplicarlos contablemente; las filas
      // siguientes los dejan en blanco. `Valor total` también se imprime
      // únicamente en la primera fila por la misma razón — las demás
      // sólo aportan su subtotal del item.
      for (var idx = 0; idx < s.items.length; idx++) {
        final i = s.items[idx];
        final isFirst = idx == 0;
        sheet.appendRow(<CellValue>[
          TextCellValue(s.consecutive),
          TextCellValue(dateFmt.format(s.date)),
          TextCellValue(s.documentType),
          TextCellValue(s.documentNumber),
          TextCellValue(s.providerName),
          TextCellValue(
            (s.commissionAgent?.trim().isNotEmpty ?? false)
                ? s.commissionAgent!
                : 'Bodega',
          ),
          TextCellValue(i.material),
          TextCellValue(i.materialVariant ?? ''),
          TextCellValue(i.unit),
          DoubleCellValue(i.quantity.toDouble()),
          DoubleCellValue(i.unitPrice.toDouble()),
          DoubleCellValue(i.totalValue.toDouble()),
          TextCellValue(isFirst ? payInfo.method : ''),
          DoubleCellValue(isFirst ? payInfo.cash.toDouble() : 0),
          DoubleCellValue(isFirst ? payInfo.transfer.toDouble() : 0),
          TextCellValue(isFirst ? payInfo.transferDestination : ''),
          TextCellValue(isFirst ? payInfo.payer : ''),
          TextCellValue(isFirst ? s.createdByName : ''),
          TextCellValue(isFirst ? dateTimeFmt.format(s.createdAt) : ''),
          TextCellValue(isFirst ? (s.clientPhone ?? '') : ''),
        ]);
      }
    }

    _stylizeHeader(sheet, columns: headers.length);
    _applyColumnWidths(sheet, widths);

    final filename = 'CQG_ventas_'
        '${DateFormat('yyyyMMdd').format(rangeStart)}_'
        '${DateFormat('yyyyMMdd').format(rangeEnd)}.xlsx';

    final bytes = excel.save(fileName: filename);
    if (bytes == null) throw StateError('No se pudo serializar el Excel.');
    await deliver.deliverFiles(
      files: [
        deliver.ExportFile(
          bytes: bytes,
          filename: filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      subject: 'Ventas CI Quality Group',
      message:
          'Exportación de ventas del ${dateFmt.format(rangeStart)} al ${dateFmt.format(rangeEnd)} '
          '(${sales.length} registros).',
      sharePositionOrigin: _shareOrigin(context),
    );
  }

  // -------------------- HORAS --------------------

  /// Exporta los registros de horas con dos formatos según el rango:
  ///
  ///  - **Si el rango cubre EXACTAMENTE un mes calendario completo**
  ///    (ej. el filtro "Este mes"): genera un libro mensual con una
  ///    hoja por bloque de 7 días dentro del mes (1-7, 8-14, 15-21,
  ///    22-28, 29-fin) más una hoja "Resumen del mes" agregada por
  ///    trabajador. Las semanas sin registros no se generan.
  ///
  ///  - **Cualquier otro rango** (Hoy, Esta semana, Últimos 30 días,
  ///    rango custom, o varios meses): genera un libro único con todos
  ///    los registros del rango ordenados cronológicamente, más una
  ///    hoja "Resumen por trabajador". Sin split por semanas, porque el
  ///    rango no encaja con la convención mensual.
  static Future<void> exportHours({
    required BuildContext context,
    required List<HoursEntry> entries,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    if (entries.isEmpty) {
      throw StateError('No hay registros de horas en el rango seleccionado.');
    }

    final monthFmt = DateFormat('MMMM yyyy', 'es_CO');
    final dateRangeFmt = DateFormat('dd/MM/yyyy', 'es_CO');

    if (_isExactCalendarMonth(rangeStart, rangeEnd)) {
      // El rango es exactamente un mes natural — usamos el formato
      // mensual con split por semanas.
      final monthDate = DateTime(rangeStart.year, rangeStart.month, 1);
      final excel = _buildMonthlyHoursWorkbook(
        monthEntries: entries,
        monthDate: monthDate,
      );
      final filename =
          'CQG_horas_${DateFormat('yyyy_MM').format(monthDate)}.xlsx';
      final bytes = excel.save(fileName: filename);
      if (bytes == null) {
        throw StateError('No se pudo serializar el Excel.');
      }
      await deliver.deliverFiles(
        files: [
          deliver.ExportFile(
            bytes: bytes,
            filename: filename,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'Horas laboradas CI Quality Group',
        message: 'Horas del mes de ${monthFmt.format(monthDate)} '
            '(${entries.length} registros).',
        sharePositionOrigin: _shareOrigin(context),
      );
      return;
    }

    // Rango libre: un solo workbook con todos los registros + resumen.
    final excel = _buildRangeHoursWorkbook(
      entries: entries,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    final filename = 'CQG_horas_'
        '${DateFormat('yyyyMMdd').format(rangeStart)}_'
        '${DateFormat('yyyyMMdd').format(rangeEnd)}.xlsx';
    final bytes = excel.save(fileName: filename);
    if (bytes == null) {
      throw StateError('No se pudo serializar el Excel.');
    }
    await deliver.deliverFiles(
      files: [
        deliver.ExportFile(
          bytes: bytes,
          filename: filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      subject: 'Horas laboradas CI Quality Group',
      message:
          'Horas del ${dateRangeFmt.format(rangeStart)} al ${dateRangeFmt.format(rangeEnd)} '
          '(${entries.length} registros).',
      sharePositionOrigin: _shareOrigin(context),
    );
  }

  /// True si el rango va exactamente desde el día 1 hasta el último día
  /// del mismo mes calendario.
  static bool _isExactCalendarMonth(DateTime start, DateTime end) {
    if (start.day != 1) return false;
    if (start.year != end.year || start.month != end.month) return false;
    final lastDay = DateTime(start.year, start.month + 1, 0).day;
    return end.day == lastDay;
  }

  /// Construye un workbook único para un rango libre: una hoja
  /// "Registros" con todas las entradas en orden cronológico + una hoja
  /// "Resumen por trabajador" con totales agregados.
  static Excel _buildRangeHoursWorkbook({
    required List<HoursEntry> entries,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    final excel = Excel.createExcel();
    excel.delete('Sheet1');

    final dateRangeFmt = DateFormat('dd/MM/yyyy', 'es_CO');
    final sheetName = _sanitizeSheetName(
      'Registros (${dateRangeFmt.format(rangeStart)}-${dateRangeFmt.format(rangeEnd)})',
    );
    final sheet = excel[sheetName];

    final headers = _hoursHeaders;
    sheet.appendRow(headers.map<CellValue>((h) => TextCellValue(h)).toList());

    final sorted = [...entries]
      ..sort((a, b) {
        final byDate = a.workDate.compareTo(b.workDate);
        if (byDate != 0) return byDate;
        return a.workerName.compareTo(b.workerName);
      });
    for (final e in sorted) {
      sheet.appendRow(_hoursDataRow(e));
    }

    // Total general al final.
    final totals = entries
        .map((e) => e.breakdown)
        .fold<HoursBreakdown>(HoursBreakdown(), (a, b) => a + b);
    sheet.appendRow(_hoursTotalRow('TOTAL DEL RANGO', totals));
    _stylizeTotalRow(sheet, rowIndex: sorted.length + 1, columns: headers.length);
    _stylizeHeader(sheet, columns: headers.length);
    _applyColumnWidths(sheet, _hoursColumnWidths);

    // Hoja resumen por trabajador, mismo formato que en el export mensual.
    _appendWorkerSummarySheet(
      excel: excel,
      label: 'Resumen del rango',
      entries: entries,
    );

    return excel;
  }

  /// Construye el workbook de UN mes: hojas semanales (por día-de-mes) +
  /// resumen por trabajador del mes.
  ///
  /// Convención de semanas: en lugar de Lun–Dom (que cruza meses), las
  /// semanas se cortan por bloques de 7 días dentro del mes:
  ///   Semana 1 = días 1-7, Semana 2 = 8-14, Semana 3 = 15-21,
  ///   Semana 4 = 22-28, Semana 5 = 29 hasta el último día del mes.
  /// Así el cierre mensual cubre exactamente el mes natural y la semana
  /// final ajusta su tamaño según el mes (28-31 días).
  static Excel _buildMonthlyHoursWorkbook({
    required List<HoursEntry> monthEntries,
    required DateTime monthDate,
  }) {
    final excel = Excel.createExcel();
    excel.delete('Sheet1');

    // El último día del mes se obtiene pidiendo "día 0 del mes siguiente",
    // truco clásico que respeta los meses de 28/29/30/31 días.
    final daysInMonth = DateTime(monthDate.year, monthDate.month + 1, 0).day;

    // Construye los bloques de semana 1..N por día-de-mes. La última
    // semana se trunca al último día real del mes.
    final weeks = <_WeekRange>[];
    var weekFirstDay = 1;
    while (weekFirstDay <= daysInMonth) {
      final weekLastDay = (weekFirstDay + 6).clamp(1, daysInMonth);
      weeks.add(_WeekRange(
        start: DateTime(monthDate.year, monthDate.month, weekFirstDay),
        end: DateTime(monthDate.year, monthDate.month, weekLastDay),
      ),);
      weekFirstDay += 7;
    }

    // Asigna cada entrada a su semana según el día-de-mes de workDate.
    final entriesByWeekIndex = <int, List<HoursEntry>>{};
    for (final e in monthEntries) {
      // Solo entradas dentro del mes; las que cayeran fuera por algún
      // motivo (no debería pasar dado el agrupamiento previo) se ignoran.
      if (e.workDate.year != monthDate.year ||
          e.workDate.month != monthDate.month) {
        continue;
      }
      final weekIdx = ((e.workDate.day - 1) ~/ 7).clamp(0, weeks.length - 1);
      entriesByWeekIndex.putIfAbsent(weekIdx, () => []).add(e);
    }

    int weekNum = 0;
    for (var i = 0; i < weeks.length; i++) {
      final wkEntries = entriesByWeekIndex[i] ?? const [];
      if (wkEntries.isEmpty) continue; // skip semanas sin registros
      weekNum++;
      _appendWeekSheet(
        excel: excel,
        weekNumber: weekNum,
        week: weeks[i],
        entries: wkEntries,
      );
    }

    _appendMonthSummarySheet(
      excel: excel,
      monthDate: monthDate,
      entries: monthEntries,
    );

    return excel;
  }

  static void _appendWeekSheet({
    required Excel excel,
    required int weekNumber,
    required _WeekRange week,
    required List<HoursEntry> entries,
  }) {
    final dayLabel = DateFormat('d MMM', 'es_CO');
    final sheetName = 'Semana $weekNumber '
        '(${dayLabel.format(week.start)}-${dayLabel.format(week.end)})';
    // Excel limita nombres de hoja a 31 chars y ciertos caracteres.
    final safeName = _sanitizeSheetName(sheetName);
    final sheet = excel[safeName];

    final headers = _hoursHeaders;
    sheet.appendRow(headers.map<CellValue>((h) => TextCellValue(h)).toList());

    final sorted = [...entries]..sort((a, b) {
        final byDate = a.workDate.compareTo(b.workDate);
        if (byDate != 0) return byDate;
        return a.workerName.compareTo(b.workerName);
      });

    for (final e in sorted) {
      sheet.appendRow(_hoursDataRow(e));
    }

    // Fila de totales semanales.
    final weekTotals = entries
        .map((e) => e.breakdown)
        .fold<HoursBreakdown>(HoursBreakdown(), (a, b) => a + b);
    sheet.appendRow(_hoursTotalRow('TOTAL SEMANA', weekTotals));
    _stylizeTotalRow(sheet,
        rowIndex: sorted.length + 1, columns: headers.length,);

    _stylizeHeader(sheet, columns: headers.length);
    _applyColumnWidths(sheet, _hoursColumnWidths);
  }

  static void _appendMonthSummarySheet({
    required Excel excel,
    required DateTime monthDate,
    required List<HoursEntry> entries,
  }) {
    final monthLabel = DateFormat('MMMM yyyy', 'es_CO').format(monthDate);
    _appendWorkerSummarySheet(
      excel: excel,
      label: 'Resumen $monthLabel',
      entries: entries,
      totalRowLabel: 'TOTAL MES',
    );
  }

  /// Hoja "Resumen por trabajador" reusable: una fila por trabajador con
  /// horas por categoría + días registrados, y una fila final destacada
  /// con el total general. Se usa tanto en el export mensual ("Resumen
  /// {Mes}") como en el export por rango libre ("Resumen del rango").
  static void _appendWorkerSummarySheet({
    required Excel excel,
    required String label,
    required List<HoursEntry> entries,
    String totalRowLabel = 'TOTAL',
  }) {
    final sheet = excel[_sanitizeSheetName(label)];

    final headers = <String>[
      'Trabajador',
      'Hora ordinaria',
      'Hora extra diurna',
      'Hora extra nocturna',
      'Hora dominical diurna ord.',
      'Hora extra dominical diurna',
      'Hora extra dominical nocturna',
      'Total horas pagas',
      'Días registrados',
      // Las categorías nocturnas van al final para no correr las columnas
      // que ya existían (hay hojas de nómina que las leen por posición).
      'Hora ordinaria nocturna',
      'Hora dominical nocturna ord.',
    ];
    final widths = <double>[28, 16, 18, 18, 24, 24, 26, 18, 16, 22, 26];

    sheet.appendRow(headers.map<CellValue>((h) => TextCellValue(h)).toList());

    final byWorker = <String, HoursBreakdown>{};
    final daysByWorker = <String, int>{};
    for (final e in entries) {
      byWorker[e.workerName] =
          (byWorker[e.workerName] ?? HoursBreakdown()) + e.breakdown;
      daysByWorker[e.workerName] = (daysByWorker[e.workerName] ?? 0) + 1;
    }

    final names = byWorker.keys.toList()..sort();
    for (final name in names) {
      final b = byWorker[name]!;
      sheet.appendRow(<CellValue>[
        TextCellValue(name),
        DoubleCellValue(_hours(b.get(HoursCategory.ordinary))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraDay))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraNight))),
        DoubleCellValue(_hours(b.get(HoursCategory.sundayOrdinary))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraSundayDay))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraSundayNight))),
        DoubleCellValue(_hours(b.totalPaid)),
        IntCellValue(daysByWorker[name] ?? 0),
        DoubleCellValue(_hours(b.get(HoursCategory.ordinaryNight))),
        DoubleCellValue(_hours(b.get(HoursCategory.sundayOrdinaryNight))),
      ]);
    }

    final totals = entries
        .map((e) => e.breakdown)
        .fold<HoursBreakdown>(HoursBreakdown(), (a, b) => a + b);
    sheet.appendRow(<CellValue>[
      TextCellValue(totalRowLabel),
      DoubleCellValue(_hours(totals.get(HoursCategory.ordinary))),
      DoubleCellValue(_hours(totals.get(HoursCategory.extraDay))),
      DoubleCellValue(_hours(totals.get(HoursCategory.extraNight))),
      DoubleCellValue(_hours(totals.get(HoursCategory.sundayOrdinary))),
      DoubleCellValue(_hours(totals.get(HoursCategory.extraSundayDay))),
      DoubleCellValue(_hours(totals.get(HoursCategory.extraSundayNight))),
      DoubleCellValue(_hours(totals.totalPaid)),
      IntCellValue(entries.length),
      DoubleCellValue(_hours(totals.get(HoursCategory.ordinaryNight))),
      DoubleCellValue(_hours(totals.get(HoursCategory.sundayOrdinaryNight))),
    ]);

    _stylizeHeader(sheet, columns: headers.length);
    _stylizeTotalRow(sheet,
        rowIndex: names.length + 1, columns: headers.length,);
    _applyColumnWidths(sheet, widths);
  }

  // -------------------- GASTOS --------------------

  /// Exporta los gastos del rango en una hoja plana "Gastos" con fila
  /// TOTAL al final. Si la lista llega vacía lanza error para que el
  /// caller muestre snackbar.
  static Future<void> exportExpenses({
    required BuildContext context,
    required List<Expense> expenses,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    if (expenses.isEmpty) {
      throw StateError('No hay gastos en el rango seleccionado.');
    }

    final dateFmt = DateFormat('dd/MM/yyyy', 'es_CO');
    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm', 'es_CO');

    final excel = Excel.createExcel();
    const sheetName = 'Gastos';
    excel.rename(excel.getDefaultSheet()!, sheetName);
    final sheet = excel[sheetName];

    const headers = <String>[
      'Fecha',
      'Descripción',
      'Monto',
      'Categoría',
      'Quién pagó',
      'Notas',
      'Foto (URL)',
      'Registrado por',
      'Registrado el',
    ];
    const widths = <double>[12, 36, 14, 22, 20, 30, 40, 22, 18];
    sheet.appendRow(headers.map(TextCellValue.new).toList());

    final sorted = [...expenses]..sort((a, b) => a.date.compareTo(b.date));
    num total = 0;
    for (final e in sorted) {
      total += e.amount;
      sheet.appendRow(<CellValue>[
        TextCellValue(dateFmt.format(e.date)),
        TextCellValue(e.description),
        DoubleCellValue(e.amount.toDouble()),
        TextCellValue(e.category ?? ''),
        TextCellValue(e.paidBy),
        TextCellValue(e.notes ?? ''),
        TextCellValue(e.photoUrl ?? ''),
        TextCellValue(e.createdByName),
        TextCellValue(dateTimeFmt.format(e.createdAt)),
      ]);
    }
    sheet.appendRow(<CellValue>[
      TextCellValue('TOTAL'),
      TextCellValue(''),
      DoubleCellValue(total.toDouble()),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ]);

    _stylizeHeader(sheet, columns: headers.length);
    _stylizeTotalRow(sheet, rowIndex: sorted.length + 1, columns: headers.length);
    _applyColumnWidths(sheet, widths);

    final filename = 'CQG_gastos_'
        '${DateFormat('yyyyMMdd').format(rangeStart)}_'
        '${DateFormat('yyyyMMdd').format(rangeEnd)}.xlsx';
    final bytes = excel.save(fileName: filename);
    if (bytes == null) throw StateError('No se pudo serializar el Excel.');
    await deliver.deliverFiles(
      files: [
        deliver.ExportFile(
          bytes: bytes,
          filename: filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      subject: 'Gastos de bodega CI Quality Group',
      message: 'Gastos del ${dateFmt.format(rangeStart)} al '
          '${dateFmt.format(rangeEnd)} (${expenses.length} registros).',
      sharePositionOrigin: _shareOrigin(context),
    );
  }

  // -------------------- helpers compartidos --------------------

  static const _hoursHeaders = <String>[
    'Trabajador',
    'Fecha',
    'Día',
    'Entrada',
    'Salida',
    'Estado',
    'Hora ordinaria',
    'Hora extra diurna',
    'Hora extra nocturna',
    'Hora dominical diurna ord.',
    'Hora extra dominical diurna',
    'Hora extra dominical nocturna',
    'Total horas pagas',
    'Almuerzo descontado',
    // Columnas nuevas al final: no corren las que ya existían.
    'Hora ordinaria nocturna',
    'Hora dominical nocturna ord.',
    'Turno',
  ];

  static const _hoursColumnWidths = <double>[
    24, // Trabajador
    12, // Fecha
    12, // Día
    11, // Entrada
    11, // Salida
    10, // Estado
    16, // Ordinaria
    18, // Extra diurna
    18, // Extra nocturna
    24, // Dominical diurna ord.
    24, // Extra dominical diurna
    26, // Extra dominical nocturna
    18, // Total
    18, // Almuerzo
    22, // Ordinaria nocturna
    26, // Dominical nocturna ord.
    20, // Turno
  ];

  static List<CellValue> _hoursDataRow(HoursEntry e) {
    final dateFmt = DateFormat('dd/MM/yyyy', 'es_CO');
    final timeFmt = DateFormat('h:mm a', 'es_CO');
    final weekdayFmt = DateFormat('EEEE', 'es_CO');
    return <CellValue>[
      TextCellValue(e.workerName),
      TextCellValue(dateFmt.format(e.workDate)),
      TextCellValue(weekdayFmt.format(e.workDate)),
      TextCellValue(timeFmt.format(e.checkIn)),
      TextCellValue(e.checkOut == null ? '' : timeFmt.format(e.checkOut!)),
      TextCellValue(e.isOpen ? 'Abierto' : 'Cerrado'),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.ordinary))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.extraDay))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.extraNight))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.sundayOrdinary))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.extraSundayDay))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.extraSundayNight))),
      DoubleCellValue(_hours(e.breakdown.totalPaid)),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.lunch))),
      DoubleCellValue(_hours(e.breakdown.get(HoursCategory.ordinaryNight))),
      DoubleCellValue(
        _hours(e.breakdown.get(HoursCategory.sundayOrdinaryNight)),
      ),
      TextCellValue(e.shiftName ?? 'Jornada general'),
    ];
  }

  static List<CellValue> _hoursTotalRow(String label, HoursBreakdown b) =>
      <CellValue>[
        TextCellValue(label),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        DoubleCellValue(_hours(b.get(HoursCategory.ordinary))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraDay))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraNight))),
        DoubleCellValue(_hours(b.get(HoursCategory.sundayOrdinary))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraSundayDay))),
        DoubleCellValue(_hours(b.get(HoursCategory.extraSundayNight))),
        DoubleCellValue(_hours(b.totalPaid)),
        DoubleCellValue(_hours(b.get(HoursCategory.lunch))),
        DoubleCellValue(_hours(b.get(HoursCategory.ordinaryNight))),
        DoubleCellValue(_hours(b.get(HoursCategory.sundayOrdinaryNight))),
        TextCellValue(''),
      ];

  static double _hours(Duration d) =>
      double.parse((d.inMinutes / 60).toStringAsFixed(2));

  static void _stylizeHeader(Sheet sheet, {required int columns}) {
    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString(_headerHexFg),
      backgroundColorHex: ExcelColor.fromHexString(_headerHexBg),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    for (var col = 0; col < columns; col++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
          .cellStyle = headerStyle;
    }
    // Altura del header un poco mayor para que se vea bien con dos líneas.
    sheet.setRowHeight(0, 22);
  }

  static void _stylizeTotalRow(
    Sheet sheet, {
    required int rowIndex,
    required int columns,
  }) {
    final style = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString(_summaryHexBg),
    );
    for (var col = 0; col < columns; col++) {
      sheet
          .cell(
              CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIndex),)
          .cellStyle = style;
    }
  }

  static void _applyColumnWidths(Sheet sheet, List<double> widths) {
    for (var i = 0; i < widths.length; i++) {
      sheet.setColumnWidth(i, widths[i]);
    }
  }

  /// Excel limita el nombre de hoja a 31 caracteres y excluye `:\/?*[]`.
  static String _sanitizeSheetName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\\/\?\*\[\]:]'), '-');
    return cleaned.length <= 31 ? cleaned : cleaned.substring(0, 31);
  }

}

class _WeekRange {
  const _WeekRange({required this.start, required this.end});
  final DateTime start;
  final DateTime end;
}

/// Resumen de pago de una venta para exportación. Para ventas legacy
/// (`Sale.paymentMethod` seteado) toma los datos del doc padre. Para
/// ventas del flujo nuevo (incluyendo delegación caja) agrega los
/// payments de la subcolección — método, montos por canal, destino y
/// payer salen de ahí.
class _SalePaymentSummary {
  const _SalePaymentSummary({
    required this.method,
    required this.cash,
    required this.transfer,
    required this.transferDestination,
    required this.payer,
  });

  final String method;
  final num cash;
  final num transfer;
  final String transferDestination;
  final String payer;

  factory _SalePaymentSummary.from(Sale s, List<SalePayment> payments) {
    if (s.paymentMethod.isNotEmpty) {
      return _SalePaymentSummary(
        method: s.paymentMethod,
        cash: s.cashPortion,
        transfer: s.transferPortion,
        transferDestination: s.transferDestination ?? '',
        payer: s.payerName,
      );
    }
    if (payments.isEmpty) {
      // Venta nueva sin abonos aún (en `generada` pre cierre): nada que
      // exportar todavía. Las cuatro columnas quedan vacías.
      return const _SalePaymentSummary(
        method: '',
        cash: 0,
        transfer: 0,
        transferDestination: '',
        payer: '',
      );
    }
    num cash = 0;
    num transfer = 0;
    final destinations = <String>{};
    final payers = <String>{};
    for (final p in payments) {
      cash += p.cashAmount ??
          (p.paymentMethod.toLowerCase() == 'efectivo' ? p.amount : 0);
      transfer += p.transferAmount ??
          (p.paymentMethod.toLowerCase() == 'transferencia' ? p.amount : 0);
      final dst = p.transferDestination?.trim();
      if (dst != null && dst.isNotEmpty) destinations.add(dst);
      final payer = p.payerName?.trim();
      if (payer != null && payer.isNotEmpty) payers.add(payer);
    }
    final method = (cash > 0 && transfer > 0)
        ? 'Mixto'
        : (transfer > 0 ? 'Transferencia' : 'Efectivo');
    return _SalePaymentSummary(
      method: method,
      cash: cash,
      transfer: transfer,
      transferDestination: destinations.join(', '),
      payer: payers.join(', '),
    );
  }
}
