import 'package:flutter/material.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/skeleton.dart';
import '../data/sales_history_provider.dart';
import 'widgets/sales_search_view.dart';
import '../../../shared/widgets/module_bottom_bar.dart';
import '../../../shared/widgets/account_menu_button.dart';
import '../../../core/constants/roles.dart';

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
        actions: const [
          NotificationsBell(),
          AccountMenuButton(),
        ],
      ),
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.sales),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/sales/new'),
        icon: const Icon(Icons.add),
        label: const Text('Nueva venta'),
      ),
      body: CenteredContent(
        maxWidth: 1280,
        child: salesAsync.when(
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
      ),
    );
  }
}
