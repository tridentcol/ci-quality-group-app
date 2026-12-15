import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../domain/client_summary.dart';
import 'sales_repository.dart';

/// Todos los clientes con su historial, a partir de las ventas completas.
/// Para volúmenes típicos (<10K ventas) es liviano; si crece mucho convendría
/// una agregación aparte.
final clientSummariesProvider =
    StreamProvider.autoDispose<List<ClientSummary>>((ref) {
  ref.watch(authStateProvider);
  return ref
      .watch(salesRepositoryProvider)
      .watchByDateRange(
        DateTime(2020),
        DateTime.now().add(const Duration(days: 1)),
      )
      .map(ClientSummary.fromSales);
});

/// Un cliente por su clave normalizada, o null si ya no tiene ventas.
final clientSummaryProvider =
    Provider.family.autoDispose<AsyncValue<ClientSummary?>, String>((ref, key) {
  return ref.watch(clientSummariesProvider).whenData(
        (list) => list.where((c) => c.key == key).firstOrNull,
      );
});
