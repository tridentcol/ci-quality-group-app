import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import 'sales_repository.dart';
import '../domain/sale.dart';

/// Todas las ventas de la historia, para buscar y filtrar sin límite de
/// fechas. Para volúmenes típicos (<10K ventas) es liviano; si crece mucho
/// convendría paginar o agregar en servidor.
final salesHistoryProvider = StreamProvider.autoDispose<List<Sale>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(salesRepositoryProvider).watchByDateRange(
        DateTime(2020),
        DateTime.now().add(const Duration(days: 1)),
      );
});
