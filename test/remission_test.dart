import 'package:ci_quality_group/features/remissions/domain/remission.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RemissionItem', () {
    test('el neto es lleno menos vacío', () {
      const i = RemissionItem(
        description: 'Chatarra',
        emptyWeight: 17040,
        fullWeight: 45280,
      );
      expect(i.netWeight, 28240);
      expect(i.weightError, isNull);
    });

    test('sin los dos pesos no hay neto', () {
      const i = RemissionItem(description: 'Láminas', fullWeight: 500);
      expect(i.netWeight, isNull);
      expect(i.weightError, 'Falta el peso vacío.');
    });

    test('el lleno no puede ser menor que el vacío', () {
      const i = RemissionItem(
        description: 'Chatarra',
        emptyWeight: 900,
        fullWeight: 800,
      );
      expect(i.weightError, isNotNull);
    });
  });

  group('RemissionData', () {
    RemissionData build(List<RemissionItem> items) => RemissionData(
          date: DateTime(2026, 12, 23),
          clientName: 'Cliente',
          clientCity: 'Yumbo',
          driverName: 'Dayro',
          driverIdNumber: '1143826129',
          plate: 'TRN107',
          originCity: 'Cartagena',
          items: items,
        );

    test('el total suma solo los renglones pesados', () {
      final d = build(const [
        RemissionItem(description: 'A', emptyWeight: 100, fullWeight: 350),
        RemissionItem(description: 'Láminas'),
        RemissionItem(description: 'B', emptyWeight: 10, fullWeight: 60),
      ]);
      expect(d.totalWeight, 300);
    });

    test('sin ningún renglón pesado no hay total', () {
      expect(build(const [RemissionItem(description: 'A')]).totalWeight, isNull);
    });

    test('la información del conductor lleva el teléfono si existe', () {
      expect(build(const []).driverInfo, 'CC 1143826129');
    });
  });

  test('número y placa se escriben como en el formato', () {
    expect(Remission.formatConsecutive(1), '001');
    expect(Remission.formatConsecutive(10), '010');
    expect(Remission.formatConsecutive(1234), '1234');
    expect(Remission.normalizePlate('trn 107'), 'TRN107');
  });
}
