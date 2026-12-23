import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';

/// Wrapper responsive para todas las rutas `/admin/*`.
///
///   - **Desktop (≥ 1024 px)**: NavigationRail permanente a la izquierda
///     con todos los módulos del admin. El contenido del child queda
///     en la zona derecha. La nav siempre está visible mientras el admin
///     navega entre métricas, ventas, horas, etc.
///   - **Tablet (700-1023 px)**: NavigationRail compacta sin labels.
///   - **Mobile (< 700 px)**: el shell es transparente; cada pantalla
///     mantiene su propio Scaffold con AppBar y un Drawer extra que
///     se abre con el ícono de menú en el AppBar.
///
/// La idea es que en mobile la experiencia es la misma a la que ya están
/// acostumbrados (cada pantalla es una pantalla), pero en web/desktop el
/// admin tiene navegación persistente.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.child, required this.location});

  final Widget child;

  /// Path actual (ej. `/admin/sales`). Sirve para resaltar el item
  /// activo en la rail/drawer.
  final String location;

  // Las pantallas de Trabajadores, Usuarios y Listas maestras se acceden
  // desde el card "Configuración" — sacarlas del sidebar evita
  // duplicación visual ("Usuarios" + "Configuración → Usuarios" se veía
  // raro en web/desktop).
  static const _navItems = <_AdminNavItem>[
    _AdminNavItem(
      label: 'Métricas',
      icon: Icons.insights_outlined,
      route: '/admin',
    ),
    _AdminNavItem(
      label: 'Ventas',
      icon: Icons.receipt_long_outlined,
      route: '/admin/sales',
    ),
    _AdminNavItem(
      label: 'Caja',
      icon: Icons.point_of_sale_outlined,
      route: '/admin/cashier',
    ),
    _AdminNavItem(
      label: 'Horas',
      icon: Icons.schedule_outlined,
      route: '/admin/hours',
    ),
    _AdminNavItem(
      label: 'Material',
      icon: Icons.inventory_2_outlined,
      route: '/admin/material',
    ),
    _AdminNavItem(
      label: 'Gastos',
      icon: Icons.receipt_long_outlined,
      route: '/admin/expenses',
    ),
    _AdminNavItem(
      label: 'Remisiones',
      icon: Icons.local_shipping_outlined,
      route: '/admin/remissions',
    ),
    _AdminNavItem(
      label: 'Utilidad',
      icon: Icons.trending_up_outlined,
      route: '/admin/profit',
    ),
    _AdminNavItem(
      label: 'Configuración',
      icon: Icons.settings_outlined,
      route: '/admin/settings',
    ),
  ];

  /// Rutas que NO viven en el sidebar pero se navegan desde la pantalla
  /// Configuración. Mapean al item padre para que el sidebar resalte
  /// "Configuración" cuando el admin está dentro de cualquiera de ellas.
  static const _childRouteToParent = <String, String>{
    '/admin/users': '/admin/settings',
    '/admin/workers': '/admin/settings',
    '/admin/master-lists': '/admin/settings',
  };

  /// Índice del item activo en `_navItems` según el `location`. Usa el
  /// match más específico (más caracteres) para que `/admin/sales/123`
  /// también marque "Ventas". Para las rutas hidden (users/workers/
  /// master-lists) reescribe a su padre lógico antes de buscar.
  int get _selectedIndex {
    var loc = location;
    for (final entry in _childRouteToParent.entries) {
      if (loc == entry.key || loc.startsWith('${entry.key}/')) {
        loc = entry.value;
        break;
      }
    }
    var bestIdx = 0;
    var bestLen = 0;
    for (var i = 0; i < _navItems.length; i++) {
      final route = _navItems[i].route;
      if (loc == route ||
          loc.startsWith('$route/') ||
          (route == '/admin' && loc == '/admin')) {
        if (route.length > bestLen) {
          bestIdx = i;
          bestLen = route.length;
        }
      }
    }
    return bestIdx;
  }

  void _go(BuildContext context, int index) {
    final route = _navItems[index].route;
    if (location == route) return;
    context.go(route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 700) {
          // Wide o tablet: rail persistente a la izquierda.
          final extended = constraints.maxWidth >= 1100;
          // El menú se pinta DESPUÉS del contenido: si va antes, el Scaffold
          // de la pantalla bloquea sus nodos y el lector de pantalla y el
          // teclado no llegan al menú.
          final railWidth = extended ? 220.0 : 80.0;
          return Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  left: railWidth + 1,
                  child: child,
                ),
                Positioned(
                  left: railWidth,
                  top: 0,
                  bottom: 0,
                  width: 1,
                  child: const VerticalDivider(width: 1, thickness: 1),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: railWidth,
                  child: _AdminRail(
                    items: _navItems,
                    selectedIndex: _selectedIndex,
                    onSelected: (i) => _go(context, i),
                    extended: extended,
                    onSignOut: () => ref.read(authRepositoryProvider).signOut(),
                  ),
                ),
              ],
            ),
          );
        }
        // Mobile: el shell es transparente. Cada pantalla muestra su
        // propio Scaffold/AppBar como antes, y el drawer se obtiene
        // via `AdminNavigationDrawer` si la pantalla decide ofrecerlo.
        return child;
      },
    );
  }
}

/// Devuelve el `AdminNavigationDrawer` cuando la pantalla es estrecha
/// (< 700 px), o `null` cuando es wide. En wide, la `NavigationRail`
/// del `AdminShell` ya provee la nav y el drawer extra solo agregaría
/// un botón hamburguesa redundante en cada AppBar.
///
/// Cada Scaffold de pantalla admin lo usa en su slot `drawer:`:
/// ```dart
/// Scaffold(
///   drawer: adminDrawerOrNull(context, '/admin/users'),
///   appBar: AppBar(title: const Text('Usuarios')),
///   ...
/// )
/// ```
Widget? adminDrawerOrNull(BuildContext context, String location) {
  if (MediaQuery.sizeOf(context).width >= 700) return null;
  return AdminNavigationDrawer(location: location);
}

/// Drawer reusable para mobile. Las pantallas que quieran exponer la
/// navegación admin pueden usarlo como `Scaffold.drawer`.
class AdminNavigationDrawer extends ConsumerWidget {
  const AdminNavigationDrawer({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            // Header compacto al estilo del rail (sin DrawerHeader, que
            // impone una altura fija de ~140px y deja mucho espacio en
            // blanco).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  const AppLogo(size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'CI Quality',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const NotificationsBell(),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final item in AdminShell._navItems)
                    ListTile(
                      leading: Icon(item.icon),
                      title: Text(item.label),
                      selected: _matches(location, item.route),
                      selectedTileColor:
                          theme.colorScheme.primary.withValues(alpha: 0.1),
                      onTap: () {
                        Navigator.pop(context);
                        if (location != item.route) {
                          context.go(item.route);
                        }
                      },
                    ),
                ],
              ),
            ),
            const Divider(),
            const ThemeModeListTile(),
            ListTile(
              leading: const Icon(Icons.logout_outlined),
              title: const Text('Cerrar sesión'),
              onTap: () => ref.read(authRepositoryProvider).signOut(),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  static bool _matches(String location, String route) {
    // Reescribir rutas hidden (users/workers/master-lists) a su padre
    // lógico (Configuración) para que el drawer marque el item correcto.
    var loc = location;
    for (final entry in AdminShell._childRouteToParent.entries) {
      if (loc == entry.key || loc.startsWith('${entry.key}/')) {
        loc = entry.value;
        break;
      }
    }
    if (route == '/admin') return loc == '/admin';
    return loc == route || loc.startsWith('$route/');
  }
}

class _AdminNavItem {
  const _AdminNavItem({
    required this.label,
    required this.icon,
    required this.route,
  });
  final String label;
  final IconData icon;
  final String route;
}

class _AdminRail extends StatelessWidget {
  const _AdminRail({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.extended,
    required this.onSignOut,
  });

  final List<_AdminNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool extended;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Container(
        color: theme.colorScheme.surface,
        width: extended ? 220 : 80,
        child: Column(
          children: [
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(size: 36),
                  if (extended) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'CI Quality',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const NotificationsBell(),
                  ],
                ],
              ),
            ),
            if (!extended)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: NotificationsBell(),
              ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final item = items[i];
                  final selected = i == selectedIndex;
                  return _RailItem(
                    item: item,
                    selected: selected,
                    extended: extended,
                    onTap: () => onSelected(i),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            ThemeModeRailButton(extended: extended),
            _RailItem(
              item: const _AdminNavItem(
                label: 'Cerrar sesión',
                icon: Icons.logout_outlined,
                route: '__signout__',
              ),
              selected: false,
              extended: extended,
              onTap: onSignOut,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.item,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final _AdminNavItem item;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        selected ? theme.colorScheme.primary : theme.colorScheme.onSurface;
    final bg = selected
        ? theme.colorScheme.primary.withValues(alpha: 0.1)
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Semantics(
        selected: selected,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: Tooltip(
            message: extended ? '' : item.label,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: extended ? 12 : 8,
                  vertical: 13,
                ),
                child: Row(
                  mainAxisAlignment: extended
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    Icon(item.icon, color: color, size: 22),
                    if (extended) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: color,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
