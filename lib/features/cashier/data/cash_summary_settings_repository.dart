import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../auth/data/auth_repository.dart';

/// Configuración del resumen PDF que se envía al cerrar la caja: a quién y
/// si está activo. Doc singleton `settings/cash_close_summary`, solo
/// escribe el admin (las rules de `mail` leen de aquí la lista de
/// destinatarios permitidos).
class CashSummarySettings {
  const CashSummarySettings({
    required this.recipientEmails,
    required this.enabled,
  });

  final List<String> recipientEmails;
  final bool enabled;

  /// Destinatario con el que arranca la pantalla de configuración mientras
  /// el admin no ha guardado nada.
  static const suggestedRecipient = 'yoni.sanjuan01@gmail.com';

  /// ¿Hay a quién enviar? Con la lista vacía o desactivado, el cierre no
  /// manda correo.
  bool get canSend => enabled && recipientEmails.isNotEmpty;

  factory CashSummarySettings.fromMap(Map<String, dynamic> data) {
    final raw = data['recipientEmails'] as List?;
    return CashSummarySettings(
      recipientEmails: (raw ?? const []).cast<String>(),
      enabled: (data['enabled'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'recipientEmails': recipientEmails,
        'enabled': enabled,
      };
}

class CashSummarySettingsRepository {
  CashSummarySettingsRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> get _ref => _firestore
      .collection(FirestorePaths.settings)
      .doc(FirestorePaths.cashCloseSummarySettings);

  /// `null` mientras el admin no haya guardado la configuración.
  Stream<CashSummarySettings?> watch() {
    return _ref.snapshots().map((snap) {
      final data = snap.data();
      return data == null ? null : CashSummarySettings.fromMap(data);
    });
  }

  Future<CashSummarySettings?> get() async {
    final data = (await _ref.get()).data();
    return data == null ? null : CashSummarySettings.fromMap(data);
  }

  Future<void> save(CashSummarySettings settings) async {
    await _ref.set(settings.toMap(), SetOptions(merge: true));
  }
}

final cashSummarySettingsRepositoryProvider =
    Provider<CashSummarySettingsRepository>((ref) {
  return CashSummarySettingsRepository(FirebaseFirestore.instance);
});

final cashSummarySettingsProvider =
    StreamProvider.autoDispose<CashSummarySettings?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(cashSummarySettingsRepositoryProvider).watch();
});
