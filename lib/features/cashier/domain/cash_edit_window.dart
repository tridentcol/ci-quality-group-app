import '../../../core/utils/dates.dart';

/// Ventana para corregir la caja de un día ya pasado: el día en sí y los
/// [days] siguientes. Pasado ese plazo la caja queda cerrada para todos, para
/// que los registros tardíos se hagan a tiempo.
class CashEditWindow {
  CashEditWindow._();

  static const days = 3;

  /// El día más antiguo que aún se puede corregir si hoy es [now].
  static DateTime earliest(DateTime now) =>
      startOfDay(startOfDay(now).subtract(const Duration(days: days)));

  /// Primera fecha que ofrece el selector de fechas: la ventana, salvo que el
  /// registro que se edita ya sea más antiguo (así conserva su fecha).
  static DateTime pickerFirst(DateTime now, DateTime current) {
    final e = earliest(now);
    return current.isBefore(e) ? startOfDay(current) : e;
  }

  /// Un registro fechado en un día anterior a hoy es una corrección tardía:
  /// ahí las fotos obligatorias pasan a ser opcionales.
  static bool isLate(DateTime date, DateTime now) =>
      startOfDay(date).isBefore(startOfDay(now));

  static bool isOpen(DateTime day, DateTime now) =>
      !startOfDay(day).isBefore(earliest(now)) && !startOfDay(day).isAfter(now);

  /// Días que le quedan a [day] para corregirse (0 = hoy es el último).
  static int daysLeft(DateTime day, DateTime now) => startOfDay(day)
      .add(const Duration(days: days))
      .difference(startOfDay(now))
      .inDays;
}
