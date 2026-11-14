import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';

/// Botón "Inicio" de la barra superior de cada módulo. Solo aparece para
/// quien tiene acceso a varios módulos (y por eso entra por el menú de
/// módulos); para los demás no ocupa espacio.
class HubButton extends ConsumerWidget {
  const HubButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usesHub = ref.watch(
      currentProfileProvider.select((a) => a.valueOrNull?.usesHub ?? false),
    );
    if (!usesHub) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Inicio',
      icon: const Icon(Icons.apps_outlined),
      onPressed: () => context.go('/home'),
    );
  }
}
