import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/clock.dart';

/// Remisión de transporte: el papel que lleva el conductor cuando saca
/// mercancía de la bodega y que piden en los controles de carretera. Es
/// independiente de ventas e inventario: la mercancía es texto libre.
class Remission {
  const Remission({
    required this.id,
    required this.consecutive,
    required this.date,
    required this.originCompany,
    required this.originCity,
    required this.recipient,
    required this.destinationCity,
    required this.goods,
    required this.driverName,
    required this.driverIdNumber,
    required this.driverPhone,
    required this.plate,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;

  /// `REM-001`, asignado en una transacción.
  final String consecutive;
  final DateTime date;

  final String originCompany;
  final String originCity;

  final String recipient;
  final String destinationCity;

  /// Qué lleva el vehículo, en texto libre.
  final String goods;

  final String driverName;
  final String driverIdNumber;
  final String driverPhone;

  /// En mayúsculas y sin espacios.
  final String plate;

  final String createdBy;
  final String createdByName;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Todo lo que se puede buscar, en un solo texto.
  String get searchText => [
        consecutive,
        originCompany,
        originCity,
        recipient,
        destinationCity,
        goods,
        driverName,
        driverIdNumber,
        driverPhone,
        plate,
      ].join(' ');

  Map<String, dynamic> toMap() => {
        'consecutive': consecutive,
        'date': Timestamp.fromDate(AppClock.toInstant(date)),
        'originCompany': originCompany,
        'originCity': originCity,
        'recipient': recipient,
        'destinationCity': destinationCity,
        'goods': goods,
        'driverName': driverName,
        'driverIdNumber': driverIdNumber,
        'driverPhone': driverPhone,
        'plate': plate,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(AppClock.toInstant(createdAt)),
        'updatedAt': updatedAt == null
            ? null
            : Timestamp.fromDate(AppClock.toInstant(updatedAt!)),
      };

  factory Remission.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data()!;
    String s(String key) => (d[key] as String?) ?? '';
    DateTime ts(String key) =>
        AppClock.fromInstant((d[key] as Timestamp).toDate());
    return Remission(
      id: snap.id,
      consecutive: s('consecutive'),
      date: ts('date'),
      originCompany: s('originCompany'),
      originCity: s('originCity'),
      recipient: s('recipient'),
      destinationCity: s('destinationCity'),
      goods: s('goods'),
      driverName: s('driverName'),
      driverIdNumber: s('driverIdNumber'),
      driverPhone: s('driverPhone'),
      plate: s('plate'),
      createdBy: s('createdBy'),
      createdByName: s('createdByName'),
      createdAt: ts('createdAt'),
      updatedAt: d['updatedAt'] == null ? null : ts('updatedAt'),
    );
  }

  /// Deja la placa como se imprime: sin espacios ni guiones y en mayúsculas.
  static String normalizePlate(String raw) =>
      raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
}
