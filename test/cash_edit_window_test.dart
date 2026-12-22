import 'package:ci_quality_group/features/cashier/domain/cash_edit_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 22, 10);

  test('se puede corregir el día y los 3 siguientes, no más', () {
    expect(CashEditWindow.isOpen(DateTime(2026, 12, 22), now), isTrue);
    expect(CashEditWindow.isOpen(DateTime(2026, 12, 19, 23), now), isTrue);
    expect(CashEditWindow.isOpen(DateTime(2026, 12, 18, 23), now), isFalse);
  });

  test('un día futuro no se corrige', () {
    expect(CashEditWindow.isOpen(DateTime(2026, 12, 23), now), isFalse);
  });

  test('días que quedan', () {
    expect(CashEditWindow.daysLeft(DateTime(2026, 12, 22), now), 3);
    expect(CashEditWindow.daysLeft(DateTime(2026, 12, 19), now), 0);
  });
}
