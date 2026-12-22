import 'cash_day_count.dart';
import 'cash_shift.dart';

/// Un día en el historial de caja: lo cobrado y lo que salió ese día, y si
/// alguien contó el efectivo.
class DayHistoryEntry {
  const DayHistoryEntry({
    required this.businessDate,
    required this.received,
    required this.outflows,
    this.count,
    this.legacy,
  });

  /// `YYYY-MM-DD`.
  final String businessDate;

  /// Dinero cobrado ese día (efectivo + transferencias).
  final num received;

  /// Gastos y pagos de ese día.
  final num outflows;

  /// Conteo opcional de ese día.
  final CashDayCount? count;

  /// Turno antiguo, abierto y cerrado a mano, de ese día. Si existe, manda su
  /// registro (quedó congelado al cerrar).
  final CashShift? legacy;

  DateTime get day => DateTime.parse(businessDate);

  /// Alguien contó el efectivo (o el turno antiguo se cerró con arqueo).
  bool get counted => legacy != null || count != null;

  /// Pendiente: hubo plata cobrada y nadie la contó.
  bool get pendingCount => !counted && received > 0;

  bool get balances => legacy?.balances ?? count?.balances ?? true;
}

/// Arma el historial de caja: un renglón por cada día pasado con movimiento.
///
/// Hoy no entra (se ve aparte, en vivo). Un día entra si se cobró o se gastó
/// algo, si se contó el efectivo o si hay un turno antiguo cerrado ese día.
class DayHistory {
  DayHistory._();

  static List<DayHistoryEntry> build({
    required DateTime today,
    required Iterable<({DateTime at, num amount})> receipts,
    required Iterable<({DateTime at, num amount})> outflows,
    required Iterable<CashDayCount> counts,
    required Iterable<CashShift> legacyShifts,
  }) {
    String label(DateTime d) => CashShift.businessDateLabel(d);
    final todayLabel = label(today);
    final received = <String, num>{};
    final out = <String, num>{};
    for (final r in receipts) {
      received.update(
        label(r.at),
        (v) => v + r.amount,
        ifAbsent: () => r.amount,
      );
    }
    for (final o in outflows) {
      out.update(label(o.at), (v) => v + o.amount, ifAbsent: () => o.amount);
    }
    final countByDate = {for (final c in counts) c.businessDate: c};
    // Si hubo más de un turno antiguo el mismo día, vale el último.
    final legacyByDate = <String, CashShift>{};
    for (final s in legacyShifts) {
      final prev = legacyByDate[s.businessDate];
      if (prev == null ||
          (s.closedAt ?? s.openedAt).isAfter(prev.closedAt ?? prev.openedAt)) {
        legacyByDate[s.businessDate] = s;
      }
    }
    final dates = <String>{
      ...received.keys,
      ...out.keys,
      ...countByDate.keys,
      ...legacyByDate.keys,
    }..removeWhere((d) => d.compareTo(todayLabel) >= 0);
    return [
      for (final d in dates)
        DayHistoryEntry(
          businessDate: d,
          received: received[d] ?? 0,
          outflows: out[d] ?? 0,
          count: countByDate[d],
          legacy: legacyByDate[d],
        ),
    ]..sort((a, b) => b.businessDate.compareTo(a.businessDate));
  }
}
