import 'package:ci_quality_group/features/cashier/domain/cash_shift.dart';
import 'package:ci_quality_group/features/expenses/domain/expense.dart';
import 'package:ci_quality_group/features/material/domain/material_entry.dart';
import 'package:ci_quality_group/features/sales/domain/payment.dart';
import 'package:ci_quality_group/features/sales/domain/sale.dart';

final _day = DateTime(2026, 11, 13, 10);

CashShift fixtureShift({
  num? cashDiscrepancy = 0,
  num? transferDiscrepancy = 0,
  String? note,
}) =>
    CashShift(
      id: 's1',
      status: CashShiftStatus.closed,
      businessDate: '2026-11-13',
      openedBy: 'u1',
      openedByName: 'Ana Caja',
      openedAt: DateTime(2026, 11, 13, 7),
      openingFloat: 200000,
      periodStart: DateTime(2026, 11, 12, 18),
      closedBy: 'u1',
      closedByName: 'Ana Caja',
      closedAt: DateTime(2026, 11, 13, 18, 5),
      expectedCash: 1250000,
      countedCash: 1250000 + (cashDiscrepancy ?? 0),
      cashDiscrepancy: cashDiscrepancy,
      cashDiscrepancyReason: (cashDiscrepancy ?? 0) == 0 ? null : 'Faltó un vuelto',
      expectedTransfer: 800000,
      confirmedTransfer: 800000 + (transferDiscrepancy ?? 0),
      transferDiscrepancy: transferDiscrepancy,
      withdrawalAmount: 1000000,
      remainingCash: 250000,
      paymentsCount: 4,
      note: note,
    );

Sale fixtureSale(
  String id,
  num total, {
  SaleState state = SaleState.procesada,
  num paid = 0,
  DateTime? date,
  DateTime? creditDue,
}) =>
    Sale(
      id: id,
      consecutive: 'CQG-$id',
      date: date ?? _day,
      paidAmount: paid,
      outstandingBalance: total - paid,
      creditDueDate: creditDue,
      documentType: 'Cédula',
      documentNumber: '123',
      providerName: 'Cliente $id',
      items: [
        SaleItem(
          material: 'CHATARRA',
          unit: 'Kilogramos',
          quantity: 100,
          unitPrice: total / 100,
        ),
      ],
      totalValue: total,
      paymentMethod: '',
      payerName: '',
      createdBy: 'u2',
      createdByName: 'Vendedor',
      createdAt: _day,
      state: state,
    );

SalePayment fixturePayment(
  String id, {
  required num amount,
  String method = 'Efectivo',
  num? cash,
  num? transfer,
  String? payer,
  String? destination,
}) =>
    SalePayment(
      id: id,
      amount: amount,
      paymentMethod: method,
      cashAmount: cash,
      transferAmount: transfer,
      transferDestination: destination,
      payerName: payer,
      registeredBy: 'u1',
      registeredByName: 'Ana Caja',
      registeredAt: _day,
    );

Expense fixtureExpense(
  String id,
  String desc,
  num amount,
  String paidBy, {
  ExpenseKind kind = ExpenseKind.expense,
}) =>
    Expense(
      id: id,
      kind: kind,
      date: _day,
      description: desc,
      amount: amount,
      paidBy: paidBy,
      createdBy: 'u1',
      createdByName: 'Ana Caja',
      createdAt: _day,
    );

MaterialEntry fixtureMaterial(
  String id,
  MaterialMovementType type,
  String material,
  num quantity, {
  String unit = 'Kilogramos',
  String company = 'Recicladora Sur',
}) =>
    MaterialEntry(
      id: id,
      consecutive: id,
      type: type,
      date: _day,
      material: material,
      quantity: quantity,
      unit: unit,
      providerName: type == MaterialMovementType.ingreso ? company : null,
      clientName: type == MaterialMovementType.salida ? company : null,
      materialPhotoUrl: 'https://firebasestorage.googleapis.com/x',
      createdBy: 'u1',
      createdByName: 'Ana Caja',
      createdAt: _day,
    );
