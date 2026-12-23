import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';

/// Menú de módulos para quien tiene acceso a más de uno. Los usuarios con
/// un solo módulo, o con la combinación de un rol completo (solo caja,
/// solo horas…), entran directo a su pantalla y no pasan por aquí.
class HomeHubScreen extends ConsumerWidget {
  const HomeHubScreen({super.key});

  static IconData _iconFor(AppModule m) => switch (m) {
        AppModule.sales => Icons.receipt_long_outlined,
        AppModule.cashier => Icons.payments_outlined,
        AppModule.cashClose => Icons.lock_clock_outlined,
        AppModule.expenses => Icons.request_quote_outlined,
        AppModule.hours => Icons.schedule_outlined,
        AppModule.material => Icons.inventory_2_outlined,
        AppModule.remissions => Icons.local_shipping_outlined,
        AppModule.audit => Icons.fact_check_outlined,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final modules = profile?.modules ?? const <AppModule>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inicio'),
        actions: [
          const NotificationsBell(),
          const ThemeModeIconButton(),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_outlined),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: modules.isEmpty
          ? const EmptyState(
              icon: Icons.lock_outline,
              title: 'Sin acceso asignado',
              message: 'Pídele al administrador que te asigne los módulos '
                  'que necesitas.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (profile != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Hola, ${profile.fullName}. ¿Qué vas a hacer?',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                for (final m in modules) ...[
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor:
                            theme.colorScheme.primary.withValues(alpha: 0.12),
                        child: Icon(
                          _iconFor(m),
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      title: Text(m.label),
                      subtitle: Text(
                        profile!.permissions.levelOf(m) >= Access.operate
                            ? m.description
                            : '${m.description} Solo consulta.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.go(m.path),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
    );
  }
}
