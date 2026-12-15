import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hub_button.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';
import '../data/sales_history_provider.dart';
import 'widgets/sales_search_view.dart';

/// Pantalla principal de ventas: una sola lista con buscador y filtros
/// arriba (ver [SalesSearchView]) y la acción de registrar una venta nueva.
class SalesHomeScreen extends ConsumerWidget {
  const SalesHomeScreen({super.key, this.initialClient});

  /// Cliente con el que se abre ya filtrado (desde "Ver historial").
  final String? initialClient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesAsync = ref.watch(salesHistoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas'),
        actions: [
          const HubButton(),
          const NotificationsBell(),
          const ThemeModeIconButton(),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_outlined),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/sales/new'),
        icon: const Icon(Icons.add),
        label: const Text('Nueva venta'),
      ),
      body: salesAsync.when(
        loading: () => const SkeletonList(),
        error: (e, _) => AppErrorView(
          error: e,
          onRetry: () => ref.invalidate(salesHistoryProvider),
        ),
        data: (all) => SalesSearchView(
          // `key` por cliente: si se llega con otro cliente, se reinicia.
          key: ValueKey(initialClient),
          sales: all,
          initialClient: initialClient,
          onRefresh: () async => ref.invalidate(salesHistoryProvider),
        ),
      ),
    );
  }
}
