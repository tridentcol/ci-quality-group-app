import 'package:ci_quality_group/features/cashier/domain/cash_day_count.dart';
import 'package:ci_quality_group/features/cashier/domain/day_history.dart';
import 'package:flutter_test/flutter_test.dart';

CashDayCount _count(String date, {num diff = 0}) => CashDayCount(
      businessDate: date,
      countedCash: 100,
      expectedCash: 100 - diff,
      cashDiscrepancy: diff,
      confirmedTransfer: 0,
      expectedTransfer: 0,
      transferDiscrepancy: 0,
      countedBy: 'u',
      countedByName: 'Ana',
      countedAt: DateTime(2026, 12, 20, 20),
    );

void main() {
  final today = DateTime(2026, 12, 22, 15);

  test('hoy no entra; un día sin conteo con cobros queda pendiente', () {
    final list = DayHistory.build(
      today: today,
      receipts: [
        (at: DateTime(2026, 12, 22, 9), amount: 500),
        (at: DateTime(2026, 12, 21, 9), amount: 300),
        (at: DateTime(2026, 12, 21, 11), amount: 200),
      ],
      outflows: [(at: DateTime(2026, 12, 21, 12), amount: 50)],
      counts: const [],
      legacyShifts: const [],
    );
    expect(list.map((e) => e.businessDate), ['2026-12-21']);
    expect(list.single.received, 500);
    expect(list.single.outflows, 50);
    expect(list.single.pendingCount, isTrue);
  });

  test('con conteo deja de estar pendiente y distingue diferencias', () {
    final list = DayHistory.build(
      today: today,
      receipts: [
        (at: DateTime(2026, 12, 20, 9), amount: 100),
        (at: DateTime(2026, 12, 19, 9), amount: 100),
      ],
      outflows: const [],
      counts: [_count('2026-12-20'), _count('2026-12-19', diff: -10)],
      legacyShifts: const [],
    );
    expect(list.map((e) => e.businessDate), ['2026-12-20', '2026-12-19']);
    expect(list[0].pendingCount, isFalse);
    expect(list[0].balances, isTrue);
    expect(list[1].balances, isFalse);
  });

  test('un conteo sin cobros igual aparece, ordenado de más reciente a antiguo',
      () {
    final list = DayHistory.build(
      today: today,
      receipts: [(at: DateTime(2026, 12, 18, 9), amount: 10)],
      outflows: const [],
      counts: [_count('2026-12-20')],
      legacyShifts: const [],
    );
    expect(list.map((e) => e.businessDate), ['2026-12-20', '2026-12-18']);
  });
}
