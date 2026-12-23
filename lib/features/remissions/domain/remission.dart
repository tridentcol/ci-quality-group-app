import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/clock.dart';

/// Un renglón de la remisión: qué se lleva y, si se pesó, cuánto.
///
/// El peso neto no se guarda: es el lleno menos el vacío.
class RemissionItem {
  const RemissionItem({
    required this.description,
    this.bales,
    this.unit = defaultUnit,
    this.emptyWeight,
    this.fullWeight,
  });

  static const defaultUnit = 'KG';

  final String description;
  final int? bales;
  final String unit;
  final num? emptyWeight;
  final num? fullWeight;

  /// Solo hay neto cuando se conocen los dos pesos.
  num? get netWeight => emptyWeight != null && fullWeight != null
      ? fullWeight! - emptyWeight!
      : null;

  /// Mensaje si los pesos no tienen sentido, o `null` si están bien.
  String? get weightError {
    final hasEmpty = emptyWeight != null;
    final hasFull = fullWeight != null;
    if (hasEmpty != hasFull) {
      return hasEmpty ? 'Falta el peso lleno.' : 'Falta el peso vacío.';
    }
    if (hasEmpty && fullWeight! < emptyWeight!) {
      return 'El peso lleno no puede ser menor que el vacío.';
    }
    return null;
  }

  Map<String, dynamic> toMap() => {
        'description': description,
        'bales': bales,
        'unit': unit,
        'emptyWeight': emptyWeight,
        'fullWeight': fullWeight,
      };

  factory RemissionItem.fromMap(Map<String, dynamic> d) => RemissionItem(
        description: (d['description'] as String?) ?? '',
        bales: (d['bales'] as num?)?.toInt(),
        unit: (d['unit'] as String?) ?? defaultUnit,
        emptyWeight: d['emptyWeight'] as num?,
        fullWeight: d['fullWeight'] as num?,
      );
}

/// Lo que el usuario llena en una remisión (todo menos número y registro).
class RemissionData {
  const RemissionData({
    required this.date,
    required this.clientName,
    this.clientNit = '',
    this.clientDv = '',
    this.clientAddress = '',
    required this.clientCity,
    this.internalDoc = '',
    required this.driverName,
    required this.driverIdNumber,
    this.driverPhone = '',
    required this.plate,
    required this.originCity,
    this.vehicleType = '',
    required this.items,
    this.observations = '',
  });

  /// Renglones que caben en el formato impreso.
  static const maxItems = 12;

  final DateTime date;

  /// "Señores": a quien va la mercancía. La ciudad es el destino.
  final String clientName;
  final String clientNit;
  final String clientDv;
  final String clientAddress;
  final String clientCity;

  /// Número de otro documento (por ejemplo una venta), texto libre.
  final String internalDoc;

  final String driverName;
  final String driverIdNumber;
  final String driverPhone;

  /// En mayúsculas y sin espacios.
  final String plate;
  final String originCity;
  final String vehicleType;

  final List<RemissionItem> items;
  final String observations;

  /// Suma de los netos de los renglones que se pesaron; `null` si ninguno.
  num? get totalWeight {
    num? total;
    for (final i in items) {
      final n = i.netWeight;
      if (n != null) total = (total ?? 0) + n;
    }
    return total;
  }

  /// "CC 1143826129 · Tel. 3105550101", como va en el formato.
  String get driverInfo => [
        'CC $driverIdNumber',
        if (driverPhone.isNotEmpty) 'Tel. $driverPhone',
      ].join(' · ');

  /// Todo lo que se puede buscar, en un solo texto.
  String get searchText => [
        clientName,
        clientNit,
        clientAddress,
        clientCity,
        internalDoc,
        driverName,
        driverIdNumber,
        driverPhone,
        plate,
        originCity,
        vehicleType,
        observations,
        for (final i in items) i.description,
      ].join(' ');

  Map<String, dynamic> toMap() => {
        'date': Timestamp.fromDate(AppClock.toInstant(date)),
        'clientName': clientName,
        'clientNit': clientNit,
        'clientDv': clientDv,
        'clientAddress': clientAddress,
        'clientCity': clientCity,
        'internalDoc': internalDoc,
        'driverName': driverName,
        'driverIdNumber': driverIdNumber,
        'driverPhone': driverPhone,
        'plate': plate,
        'originCity': originCity,
        'vehicleType': vehicleType,
        'items': [for (final i in items) i.toMap()],
        'observations': observations,
      };

  factory RemissionData.fromMap(Map<String, dynamic> d) {
    String s(String key) => (d[key] as String?) ?? '';
    return RemissionData(
      date: AppClock.fromInstant((d['date'] as Timestamp).toDate()),
      clientName: s('clientName'),
      clientNit: s('clientNit'),
      clientDv: s('clientDv'),
      clientAddress: s('clientAddress'),
      clientCity: s('clientCity'),
      internalDoc: s('internalDoc'),
      driverName: s('driverName'),
      driverIdNumber: s('driverIdNumber'),
      driverPhone: s('driverPhone'),
      plate: s('plate'),
      originCity: s('originCity'),
      vehicleType: s('vehicleType'),
      items: [
        for (final i in (d['items'] as List?) ?? const [])
          RemissionItem.fromMap(Map<String, dynamic>.from(i as Map)),
      ],
      observations: s('observations'),
    );
  }
}

/// Remisión de transporte: el documento que lleva el conductor cuando saca
/// mercancía de la bodega y que piden en los controles de carretera. Sigue
/// el formato impreso de CI Quality Group y es independiente de ventas e
/// inventario: los renglones son texto libre.
class Remission {
  const Remission({
    required this.id,
    required this.consecutive,
    required this.data,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;

  /// `001`, asignado en una transacción.
  final String consecutive;
  final RemissionData data;
  final String createdBy;
  final String createdByName;
  final DateTime createdAt;
  final DateTime? updatedAt;

  static String formatConsecutive(int n) => n.toString().padLeft(3, '0');

  Map<String, dynamic> toMap() => {
        ...data.toMap(),
        'consecutive': consecutive,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(AppClock.toInstant(createdAt)),
        'updatedAt': updatedAt == null
            ? null
            : Timestamp.fromDate(AppClock.toInstant(updatedAt!)),
      };

  factory Remission.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data()!;
    DateTime ts(String key) =>
        AppClock.fromInstant((d[key] as Timestamp).toDate());
    return Remission(
      id: snap.id,
      consecutive: (d['consecutive'] as String?) ?? '',
      data: RemissionData.fromMap(d),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: ts('createdAt'),
      updatedAt: d['updatedAt'] == null ? null : ts('updatedAt'),
    );
  }

  /// Deja la placa como se imprime: sin espacios ni guiones y en mayúsculas.
  static String normalizePlate(String raw) =>
      raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
}
