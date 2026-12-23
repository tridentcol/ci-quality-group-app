import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/roles.dart';
import '../../features/auth/data/auth_repository.dart';

/// Barra inferior para saltar entre los módulos a los que el usuario tiene
/// acceso (Ventas, Caja, Horas, Material, Gastos, Remisiones). Solo aparece con dos o más
/// módulos y para quien no es administrador (el admin usa su menú lateral).
/// Así no hay que volver al menú de módulos para cambiar de uno a otro.
class ModuleBottomBar extends ConsumerWidget {
  const ModuleBottomBar({super.key, required this.current});

  final AppModule current;

  static const _items = <(AppModule, IconData, IconData, String)>[
    (
      AppModule.sales,
      Icons.receipt_long_outlined,
      Icons.receipt_long,
      'Ventas'
    ),
    (
      AppModule.cashier,
      Icons.point_of_sale_outlined,
      Icons.point_of_sale,
      'Caja'
    ),
    (AppModule.hours, Icons.schedule_outlined, Icons.schedule, 'Horas'),
    (
      AppModule.material,
      Icons.inventory_2_outlined,
      Icons.inventory_2,
      'Material'
    ),
    (
      AppModule.expenses,
      Icons.request_quote_outlined,
      Icons.request_quote,
      'Gastos'
    ),
    (
      AppModule.remissions,
      Icons.local_shipping_outlined,
      Icons.local_shipping,
      'Remisiones'
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    if (profile == null || profile.isAdmin) return const SizedBox.shrink();
    final visible = [
      for (final i in _items)
        if (profile.can(i.$1)) i,
    ];
    if (visible.length < 2) return const SizedBox.shrink();
    final index = visible.indexWhere((i) => i.$1 == current);
    return NavigationBar(
      selectedIndex: index < 0 ? 0 : index,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (i) {
        final target = visible[i].$1;
        if (target != current) context.go(target.path);
      },
      destinations: [
        for (final i in visible)
          NavigationDestination(
            icon: Icon(i.$2),
            selectedIcon: Icon(i.$3),
            label: i.$4,
          ),
      ],
    );
  }
}
