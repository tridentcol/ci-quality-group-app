import '../../../core/utils/text_match.dart';
import 'sale.dart';

/// Resumen de todo lo que un cliente ha comprado: contacto, totales y su
/// historial de ventas. Se arma agrupando las ventas por nombre normalizado
/// (mayúsculas, acentos y espacios no crean clientes distintos).
class ClientSummary {
  ClientSummary._({
    required this.key,
    required this.name,
    required this.sales,
    required this.documentType,
    required this.documentNumber,
    required this.phone,
  });

  /// Nombre normalizado: identifica al cliente en rutas y agrupaciones.
  final String key;

  /// Nombre tal como se escribió en la venta más reciente.
  final String name;

  /// Ventas del cliente, de la más reciente a la más antigua. Incluye las
  /// canceladas (para el historial), pero los totales las excluyen.
  final List<Sale> sales;

  final String? documentType;
  final String? documentNumber;
  final String? phone;

  Iterable<Sale> get _active =>
      sales.where((s) => s.state != SaleState.cancelada);

  int get salesCount => _active.length;

  num get totalValue => _active.fold<num>(0, (a, s) => a + s.totalValue);

  num get averageTicket => salesCount == 0 ? 0 : totalValue / salesCount;

  DateTime? get lastSaleDate => _active.isEmpty ? null : _active.first.date;

  DateTime? get firstSaleDate => _active.isEmpty ? null : _active.last.date;

  /// Ventas que ya salieron de caja pero cuyo material sigue sin entregarse.
  int get pendingDeliveries => _active
      .where((s) => s.delivery == DeliveryStatus.pending)
      .length;

  /// Saldo por cobrar. Solo lo deben ver caja y admin.
  num get outstandingBalance =>
      _active.fold<num>(0, (a, s) => a + s.outstandingBalance);

  /// Cantidad y valor por material (y unidad) de lo comprado.
  List<ClientMaterialTotal> get materials {
    final byKey = <String, ClientMaterialTotal>{};
    for (final s in _active) {
      for (final item in s.items) {
        final k = '${item.displayLabel}|${item.unit}';
        final prev = byKey[k];
        byKey[k] = ClientMaterialTotal(
          label: item.displayLabel,
          unit: item.unit,
          quantity: (prev?.quantity ?? 0) + item.quantity,
          value: (prev?.value ?? 0) + item.totalValue,
        );
      }
    }
    return byKey.values.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Texto que se compara al buscar: nombre, documento y teléfono.
  String get searchText => normalizeForMatch(
        '$name ${documentNumber ?? ''} ${phone ?? ''}',
      );

  static List<ClientSummary> fromSales(Iterable<Sale> sales) {
    final groups = <String, List<Sale>>{};
    for (final s in sales) {
      final name = s.providerName.trim();
      if (name.isEmpty) continue;
      groups.putIfAbsent(normalizeForMatch(name), () => []).add(s);
    }
    return [
      for (final e in groups.entries) _build(e.key, e.value),
    ];
  }

  static ClientSummary _build(String key, List<Sale> list) {
    final sorted = [...list]..sort((a, b) => b.date.compareTo(a.date));
    String? docType;
    String? doc;
    String? phone;
    for (final s in sorted) {
      if (doc == null && s.documentNumber.trim().isNotEmpty) {
        doc = s.documentNumber.trim();
        docType = s.documentType;
      }
      if (phone == null && (s.clientPhone?.trim().isNotEmpty ?? false)) {
        phone = s.clientPhone!.trim();
      }
      if (doc != null && phone != null) break;
    }
    return ClientSummary._(
      key: key,
      name: sorted.first.providerName.trim(),
      sales: sorted,
      documentType: docType,
      documentNumber: doc,
      phone: phone,
    );
  }
}

class ClientMaterialTotal {
  const ClientMaterialTotal({
    required this.label,
    required this.unit,
    required this.quantity,
    required this.value,
  });

  final String label;
  final String unit;
  final num quantity;
  final num value;
}
