import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../utils/clock.dart';
import '../../features/admin/presentation/admin_metrics_screen.dart';
import '../../features/admin/presentation/admin_settings_screen.dart';
import '../../features/admin/presentation/admin_shell.dart';
import '../../features/admin/presentation/clients_breakdown_screen.dart';
import '../../features/admin/presentation/commission_agents_breakdown_screen.dart';
import '../../features/admin/presentation/materials_breakdown_screen.dart';
import '../../features/admin/presentation/payers_breakdown_screen.dart';
import '../../features/admin/presentation/payments_via_delegation_screen.dart';
import '../../features/auditor/presentation/auditor_dashboard_screen.dart';
import '../../features/cashier/presentation/cash_accumulated_screen.dart';
import '../../features/cashier/presentation/cash_close_screen.dart';
import '../../features/cashier/presentation/cash_day_edit_screen.dart';
import '../../features/cashier/presentation/cashier_home_screen.dart';
import '../../features/cashier/presentation/sale_payments_screen.dart';
import '../../features/cashier/presentation/sale_process_screen.dart';
import '../../features/admin/presentation/duplicate_review_screen.dart';
import '../../features/admin/presentation/master_list_detail_screen.dart';
import '../../features/admin/presentation/master_lists_screen.dart';
import '../../features/admin/presentation/sales_delegation_screen.dart';
import '../../features/admin/presentation/user_form_screen.dart';
import '../../features/admin/presentation/users_screen.dart';
import '../../features/admin/presentation/work_schedule_settings_screen.dart';
import '../../features/remissions/data/remissions_repository.dart';
import '../../features/remissions/presentation/remission_detail_screen.dart';
import '../../features/remissions/presentation/remission_form_screen.dart';
import '../../features/remissions/presentation/remissions_list_screen.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/users_repository.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/home_hub_screen.dart';
import '../../features/hours/presentation/hours_admin_screen.dart';
import '../../features/hours/presentation/hours_home_screen.dart';
import '../../features/hours/presentation/manual_hours_entry_screen.dart';
import '../../features/hours/presentation/shift_form_screen.dart';
import '../../features/hours/presentation/shifts_screen.dart';
import '../../features/hours/presentation/worker_day_screen.dart';
import '../../features/admin/presentation/material_admin_screen.dart';
import '../../features/admin/presentation/material_costs_screen.dart';
import '../../features/admin/presentation/profit_screen.dart';
import '../../features/admin/presentation/material_notification_settings_screen.dart';
import '../../features/expenses/data/expenses_repository.dart';
import '../../features/expenses/domain/expense.dart';
import '../../features/expenses/presentation/expense_detail_screen.dart';
import '../../features/expenses/presentation/expense_form_screen.dart';
import '../../features/expenses/presentation/expenses_list_screen.dart';
import '../../features/material/data/material_entries_repository.dart';
import '../../features/material/domain/material_entry.dart';
import '../../features/material/presentation/material_entry_detail_screen.dart';
import '../../features/material/presentation/material_entry_form_screen.dart';
import '../../features/material/presentation/material_home_screen.dart';
import '../../features/sales/data/sales_repository.dart';
import '../../features/sales/domain/sale.dart';
import '../../features/sales/presentation/sale_detail_screen.dart';
import '../../features/sales/presentation/sale_form_screen.dart';
import '../../features/sales/presentation/sales_home_screen.dart';
import '../../features/sales/presentation/sales_list_screen.dart';
import '../../features/workers/data/workers_repository.dart';
import '../../features/workers/presentation/worker_form_screen.dart';
import '../../features/workers/presentation/workers_screen.dart';
import '../constants/roles.dart';

/// Notifier que GoRouter escucha. Lo creamos UNA sola vez y lo reusamos
/// para evitar acumular listeners cada vez que cambia el estado de auth.
final _routerRefreshProvider = Provider<ValueNotifier<int>>((ref) {
  final notifier = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, __) => notifier.value++);
  ref.listen(currentProfileProvider, (_, __) => notifier.value++);
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Fecha `YYYY-MM-DD` del parámetro `date`: abre el formulario ya fechado en
/// un día anterior (corrección de caja). Sin parámetro, el formulario usa hoy.
DateTime? _dateParam(GoRouterState state) {
  final raw = state.uri.queryParameters['date'];
  return raw == null ? null : DateTime.tryParse(raw);
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(_routerRefreshProvider);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      // Leemos los estados con `read` para no rebuiildear el provider del
      // router cuando cambia auth o profile (de eso se encarga el listenable).
      final auth = ref.read(authStateProvider);
      final profile = ref.read(currentProfileProvider);

      final loggedIn = auth.valueOrNull != null;
      final loadingProfile = loggedIn && profile.isLoading;
      final atLogin = state.matchedLocation == '/login';
      final atSplash = state.matchedLocation == '/';

      if (!loggedIn) return atLogin ? null : '/login';
      if (loadingProfile) return atSplash ? null : '/';

      final user = profile.valueOrNull;
      if (user == null || !user.active) return atSplash ? null : '/';

      final home = user.homePath;

      if (atLogin || atSplash) return home;

      // Cada prefijo exige al menos "ver" en su módulo; el panel admin
      // exige ser administrador. `/cashier/cierre` es el módulo de cierre
      // de caja y el resto de `/cashier` es el de caja.
      final loc = state.matchedLocation;
      bool allowed(AppModule m) => user.can(m);
      if (loc.startsWith('/admin') && !user.isAdmin) return home;
      if (loc.startsWith('/sales') && !allowed(AppModule.sales)) return home;
      if (loc.startsWith('/hours') && !allowed(AppModule.hours)) return home;
      if (loc.startsWith('/material') && !allowed(AppModule.material)) {
        return home;
      }
      if (loc.startsWith('/expenses') && !allowed(AppModule.expenses)) {
        return home;
      }
      if (loc.startsWith('/remissions')) {
        // El admin usa las mismas pantallas dentro de su menú lateral.
        if (user.isAdmin) return '/admin$loc';
        if (!allowed(AppModule.remissions)) return home;
      }
      if (loc.startsWith('/cashier/cierre')) {
        if (!allowed(AppModule.cashClose)) return home;
        // Con caja, el cierre es una pestaña de la propia pantalla de caja.
        if (allowed(AppModule.cashier)) return '/cashier?tab=cierre';
      } else if (loc == '/cashier/acumulado') {
        if (!allowed(AppModule.cashier) && !allowed(AppModule.cashClose)) {
          return home;
        }
      } else if (loc.startsWith('/cashier') && !allowed(AppModule.cashier)) {
        return home;
      }
      // El dashboard de auditoría es de quien tiene ese módulo; el admin
      // tiene su propio panel y no entra aquí.
      if (loc.startsWith('/audit') &&
          (user.isAdmin || !user.permissions.can(AppModule.audit))) {
        return home;
      }
      // El admin ve Caja y Gastos dentro de su menú lateral (mismo shell que
      // el resto de pantallas admin), no como pantallas sueltas.
      if (user.isAdmin && (loc == '/cashier' || loc == '/expenses')) {
        final q = state.uri.hasQuery ? '?${state.uri.query}' : '';
        return '/admin${loc == '/cashier' ? '/cashier' : '/expenses'}$q';
      }
      // El menú de módulos solo es para quien tiene más de un destino.
      if (loc == '/home' && home != '/home') return home;
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, __) => const _SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      // Menú de módulos para usuarios con acceso a más de uno.
      GoRoute(path: '/home', builder: (_, __) => const HomeHubScreen()),
      // Dashboard exclusivo para auditores (socios/inversores). Solo
      // ven las ventas que matchean su `auditFilter`.
      GoRoute(
        path: '/audit',
        builder: (_, __) => const AuditorDashboardScreen(),
      ),

      // Admin: todas las rutas /admin/* viven dentro de un ShellRoute
      // que provee el AdminShell — NavigationRail persistente en wide
      // screens, drawer-on-AppBar en mobile (cada pantalla decide si
      // expone el drawer o no).
      ShellRoute(
        builder: (context, state, child) => AdminShell(
          location: state.uri.toString(),
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/admin',
            // /admin es directamente la pantalla de Métricas. Antes había
            // un AdminDashboardScreen con un grid de tiles para mobile,
            // pero el drawer (con todos los módulos) lo dejó redundante.
            builder: (_, __) => const AdminMetricsScreen(),
            routes: [
              // Breakdowns detallados — accesibles desde tap en las cards
              // del dashboard de métricas, no aparecen en el menú lateral.
              GoRoute(
                path: 'metrics/clients',
                builder: (_, __) => const ClientsBreakdownScreen(),
              ),
              GoRoute(
                path: 'metrics/materials',
                builder: (_, __) => const MaterialsBreakdownScreen(),
              ),
              GoRoute(
                path: 'metrics/payers',
                builder: (_, __) => const PayersBreakdownScreen(),
              ),
              GoRoute(
                path: 'metrics/commission-agents',
                builder: (_, __) => const CommissionAgentsBreakdownScreen(),
              ),
              GoRoute(
                path: 'delegation/payments',
                builder: (_, __) => const PaymentsViaDelegationScreen(),
              ),
              GoRoute(
                path: 'master-lists',
                builder: (_, __) => const MasterListsScreen(),
                routes: [
                  GoRoute(
                    path: ':listId',
                    builder: (_, state) => MasterListDetailScreen(
                      listId: state.pathParameters['listId']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'duplicates',
                        builder: (_, state) => DuplicateReviewScreen(
                          listId: state.pathParameters['listId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              GoRoute(
                path: 'cashier',
                builder: (_, state) => CashierHomeScreen(
                  openClosingTab: state.uri.queryParameters['tab'] == 'cierre',
                ),
              ),
              GoRoute(
                path: 'expenses',
                builder: (_, state) => ExpensesListScreen(
                  initialKind: state.uri.queryParameters['kind'] == 'payment'
                      ? ExpenseKind.payment
                      : ExpenseKind.expense,
                ),
              ),
              GoRoute(
                path: 'sales',
                builder: (_, __) => const SalesListScreen(),
              ),
              GoRoute(
                path: 'remissions',
                builder: (_, __) => const RemissionsListScreen(),
                routes: _remissionSubRoutes(),
              ),
              GoRoute(
                path: 'profit',
                builder: (_, __) => const ProfitScreen(),
                routes: [
                  GoRoute(
                    path: 'costs',
                    builder: (_, __) => const MaterialCostsScreen(),
                  ),
                ],
              ),
              GoRoute(
                path: 'hours',
                builder: (_, __) => const HoursAdminScreen(),
                routes: [
                  GoRoute(
                    path: 'manual',
                    builder: (_, __) => const ManualHoursEntryScreen(),
                    routes: [
                      GoRoute(
                        path: ':entryId',
                        builder: (_, state) => ManualHoursEntryScreen(
                          entryId: state.pathParameters['entryId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              GoRoute(
                path: 'material',
                builder: (_, __) => const MaterialAdminScreen(),
              ),
              GoRoute(
                path: 'settings',
                builder: (_, __) => const AdminSettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'schedule',
                    builder: (_, __) => const WorkScheduleSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'delegation',
                    builder: (_, __) => const SalesDelegationScreen(),
                  ),
                  GoRoute(
                    path: 'material-notifications',
                    builder: (_, __) =>
                        const MaterialNotificationSettingsScreen(),
                  ),
                ],
              ),
              GoRoute(
                path: 'users',
                builder: (_, __) => const UsersScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (_, __) => const UserFormScreen(),
                  ),
                  GoRoute(
                    path: ':uid',
                    builder: (_, state) =>
                        _EditUserRoute(uid: state.pathParameters['uid']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'workers',
                builder: (_, __) => const WorkersScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (_, __) => const WorkerFormScreen(),
                  ),
                  GoRoute(
                    path: ':id/edit',
                    builder: (_, state) => _EditWorkerRoute(
                      workerId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),

      // Remisiones para quien tiene el módulo (el admin entra por /admin).
      GoRoute(
        path: '/remissions',
        builder: (_, __) => const RemissionsListScreen(),
        routes: _remissionSubRoutes(),
      ),

      // Sales (admin + sales)
      GoRoute(
        path: '/sales',
        builder: (_, state) => SalesHomeScreen(
          initialClient: state.uri.queryParameters['client'],
        ),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) => SaleFormScreen(
              initialDate: _dateParam(state),
            ),
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                SaleDetailScreen(saleId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) {
                  final extra = state.extra;
                  if (extra is Sale) {
                    return SaleFormScreen(editingSale: extra);
                  }
                  // Fallback: si llegó por deep link sin `extra`, carga vía
                  // provider para no romper.
                  return _EditSaleRoute(saleId: state.pathParameters['id']!);
                },
              ),
            ],
          ),
        ],
      ),

      // Hours (admin + hours)
      GoRoute(
        path: '/hours',
        builder: (_, __) => const HoursHomeScreen(),
        routes: [
          // `shifts` va antes de `:workerId` para que el parámetro no se
          // lo trague como si fuera el id de un trabajador.
          GoRoute(
            path: 'shifts',
            builder: (_, __) => const ShiftsScreen(),
            routes: [
              GoRoute(
                path: 'new',
                builder: (_, __) => const ShiftFormScreen(),
              ),
              GoRoute(
                path: ':shiftId',
                builder: (_, state) => ShiftFormScreen(
                  shiftId: state.pathParameters['shiftId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: ':workerId',
            builder: (_, state) =>
                WorkerDayScreen(workerId: state.pathParameters['workerId']!),
          ),
        ],
      ),

      // Material (admin + hours). Pantalla operativa fuera del shell,
      // igual que `/hours` — el dashboard agregado de gerencia vive en
      // `/admin/material`, dentro del shell.
      GoRoute(
        path: '/material',
        builder: (_, __) => const MaterialHomeScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) {
              final extra = state.extra;
              return MaterialEntryFormScreen(
                type: extra is MaterialMovementType
                    ? extra
                    : MaterialMovementType.ingreso,
                initialDate: _dateParam(state),
              );
            },
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) => MaterialEntryDetailScreen(
              entryId: state.pathParameters['id']!,
            ),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) {
                  final extra = state.extra;
                  if (extra is MaterialEntry) {
                    return MaterialEntryFormScreen(editingEntry: extra);
                  }
                  return _EditMaterialEntryRoute(
                    entryId: state.pathParameters['id']!,
                  );
                },
              ),
            ],
          ),
        ],
      ),

      // Gastos de bodega (admin + cajero + hours). Fuera del shell, igual
      // que `/material`.
      GoRoute(
        path: '/expenses',
        builder: (_, state) => ExpensesListScreen(
          initialKind: state.uri.queryParameters['kind'] == 'payment'
              ? ExpenseKind.payment
              : ExpenseKind.expense,
        ),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) => ExpenseFormScreen(
              kind: state.uri.queryParameters['kind'] == 'payment'
                  ? ExpenseKind.payment
                  : ExpenseKind.expense,
              initialDate: _dateParam(state),
            ),
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) => ExpenseDetailScreen(
              expenseId: state.pathParameters['id']!,
            ),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) {
                  final extra = state.extra;
                  if (extra is Expense) {
                    return ExpenseFormScreen(editingExpense: extra);
                  }
                  return _EditExpenseRoute(
                    expenseId: state.pathParameters['id']!,
                  );
                },
              ),
            ],
          ),
        ],
      ),

      // Cashier (admin + cajero). El home tiene 3 tabs (Pendientes /
      // Deudas / Cerradas) y desde una venta se llega al detalle de
      // proceso. El detalle de pagos (`/cashier/:id/payments`) entra
      // en Fase 4.
      GoRoute(
        path: '/cashier',
        builder: (_, state) => CashierHomeScreen(
          openClosingTab: state.uri.queryParameters['tab'] == 'cierre',
        ),
        routes: [
          // Cierre de caja como pantalla propia, para quien tiene ese módulo
          // pero no el de caja (quien tiene caja lo ve como una pestaña).
          // Va antes de `:saleId` para que `cierre` no se tome como el id de
          // una venta.
          GoRoute(
            path: 'cierre',
            builder: (_, __) => const CashCloseScreen(),
          ),
          GoRoute(
            path: 'dia/:date',
            builder: (_, state) => CashDayEditScreen(
              day: DateTime.tryParse(state.pathParameters['date']!) ??
                  AppClock.now(),
            ),
          ),
          GoRoute(
            path: 'acumulado',
            builder: (_, __) => const CashAccumulatedScreen(),
          ),
          GoRoute(
            path: ':saleId',
            builder: (_, state) =>
                SaleProcessScreen(saleId: state.pathParameters['saleId']!),
            routes: [
              GoRoute(
                path: 'payments',
                builder: (_, state) => SalePaymentsScreen(
                  saleId: state.pathParameters['saleId']!,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Helper que envuelve un `AsyncValue` para mostrar loading/error/no-data
/// con el mismo Scaffold que las pantallas de edición usan tres veces.
Widget _asyncEntityScreen<T>({
  required AsyncValue<T?> async,
  required String notFoundLabel,
  required Widget Function(T value) onData,
}) {
  return async.when(
    loading: () => const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    ),
    error: (e, _) => Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text('Error: $e')),
      ),
    ),
    data: (value) {
      if (value == null) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(notFoundLabel)),
        );
      }
      return onData(value);
    },
  );
}

class _EditUserRoute extends ConsumerWidget {
  const _EditUserRoute({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(userByIdProvider(uid)),
      notFoundLabel: 'Usuario no encontrado.',
      onData: (u) => UserFormScreen(editing: u),
    );
  }
}

class _EditWorkerRoute extends ConsumerWidget {
  const _EditWorkerRoute({required this.workerId});
  final String workerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(workerByIdProvider(workerId)),
      notFoundLabel: 'Trabajador no encontrado.',
      onData: (w) => WorkerFormScreen(editing: w),
    );
  }
}

class _EditMaterialEntryRoute extends ConsumerWidget {
  const _EditMaterialEntryRoute({required this.entryId});
  final String entryId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(materialEntryByIdProvider(entryId)),
      notFoundLabel: 'Ingreso no encontrado.',
      onData: (e) => MaterialEntryFormScreen(editingEntry: e),
    );
  }
}

class _EditExpenseRoute extends ConsumerWidget {
  const _EditExpenseRoute({required this.expenseId});
  final String expenseId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(expenseByIdProvider(expenseId)),
      notFoundLabel: 'Gasto no encontrado.',
      onData: (e) => ExpenseFormScreen(editingExpense: e),
    );
  }
}

/// Alta, detalle y edición de remisiones: iguales dentro del panel admin
/// (`/admin/remissions`) y para quien tiene el módulo (`/remissions`).
List<GoRoute> _remissionSubRoutes() => [
      GoRoute(
        path: 'new',
        builder: (_, __) => const RemissionFormScreen(),
      ),
      GoRoute(
        path: ':id',
        builder: (_, state) => RemissionDetailScreen(
          remissionId: state.pathParameters['id']!,
        ),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) => _EditRemissionRoute(
              remissionId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
    ];

class _EditRemissionRoute extends ConsumerWidget {
  const _EditRemissionRoute({required this.remissionId});
  final String remissionId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(remissionByIdProvider(remissionId)),
      notFoundLabel: 'Remisión no encontrada.',
      onData: (r) => RemissionFormScreen(editing: r),
    );
  }
}

class _EditSaleRoute extends ConsumerWidget {
  const _EditSaleRoute({required this.saleId});
  final String saleId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _asyncEntityScreen(
      async: ref.watch(saleByIdProvider(saleId)),
      notFoundLabel: 'Venta no encontrada.',
      onData: (s) => SaleFormScreen(editingSale: s),
    );
  }
}

class _SplashScreen extends ConsumerWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: profile.when(
          loading: () => const CircularProgressIndicator(),
          error: (e, _) => _AuthErrorView(
            icon: Icons.error_outline,
            message: 'No se pudo cargar tu perfil.\n$e',
            onSignOut: () => ref.read(authRepositoryProvider).signOut(),
            theme: theme,
          ),
          data: (user) {
            if (user == null) {
              return _AuthErrorView(
                icon: Icons.lock_outline,
                message:
                    'Tu cuenta no tiene un perfil asignado. Contacta al administrador.',
                onSignOut: () => ref.read(authRepositoryProvider).signOut(),
                theme: theme,
              );
            }
            return const CircularProgressIndicator();
          },
        ),
      ),
    );
  }
}

class _AuthErrorView extends StatelessWidget {
  const _AuthErrorView({
    required this.icon,
    required this.message,
    required this.onSignOut,
    required this.theme,
  });

  final IconData icon;
  final String message;
  final VoidCallback onSignOut;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.error),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onSignOut,
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
  }
}
