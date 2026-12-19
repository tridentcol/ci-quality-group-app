import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme_mode_controller.dart';
import '../../features/auth/data/auth_repository.dart';
import 'theme_mode_toggle.dart';

enum _AccountAction { signOut }

/// Un solo icono para lo de la cuenta: quién está conectado, el tema
/// (Sistema / Claro / Oscuro) y Cerrar sesión. Reemplaza dos iconos sueltos
/// en las barras de los módulos para dejar el espacio al título y a las
/// acciones del propio módulo.
class AccountMenuButton extends ConsumerWidget {
  const AccountMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final theme = Theme.of(context);
    return PopupMenuButton<Object>(
      tooltip: 'Cuenta y tema',
      icon: const Icon(Icons.account_circle_outlined),
      position: PopupMenuPosition.under,
      onSelected: (value) {
        if (value is ThemeMode) {
          ref.read(themeModeProvider.notifier).set(value);
        } else if (value == _AccountAction.signOut) {
          ref.read(authRepositoryProvider).signOut();
        }
      },
      itemBuilder: (context) => [
        if (profile != null)
          PopupMenuItem<Object>(
            enabled: false,
            child: Text(
              profile.fullName,
              style: theme.textTheme.titleSmall,
            ),
          ),
        const PopupMenuDivider(),
        for (final m in ThemeMode.values)
          PopupMenuItem<Object>(
            value: m,
            child: Row(
              children: [
                Icon(themeModeIcon(m), size: 18),
                const SizedBox(width: 12),
                Expanded(child: Text('Tema: ${themeModeLabel(m)}')),
                if (m == mode)
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<Object>(
          value: _AccountAction.signOut,
          child: Row(
            children: [
              Icon(Icons.logout_outlined, size: 18),
              SizedBox(width: 12),
              Text('Cerrar sesión'),
            ],
          ),
        ),
      ],
    );
  }
}
