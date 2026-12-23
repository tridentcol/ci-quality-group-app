import 'package:ci_quality_group/core/constants/roles.dart';
import 'package:ci_quality_group/features/auth/domain/app_user.dart';
import 'package:flutter_test/flutter_test.dart';

AppUser user(AppRole role, {Permissions? perms}) => AppUser(
      uid: 'u',
      username: 'u',
      fullName: 'U',
      role: role,
      permissions: perms,
    );

void main() {
  group('Permissions.fromRole', () {
    test('cada rol que no es admin vuelve a su mismo rol principal', () {
      for (final role in AppRole.values.where((r) => r != AppRole.admin)) {
        final p = Permissions.fromRole(role);
        expect(p.primaryRole, role, reason: '$role');
        expect(p.matchesRole(role), isTrue, reason: '$role');
      }
    });

    test('caja opera caja y cierre pero no ve material ni horas', () {
      final p = Permissions.fromRole(AppRole.cajero);
      expect(p.can(AppModule.cashier, Access.operate), isTrue);
      expect(p.can(AppModule.cashClose, Access.operate), isTrue);
      expect(p.can(AppModule.expenses, Access.operate), isTrue);
      expect(p.can(AppModule.material), isFalse);
      expect(p.can(AppModule.hours), isFalse);
      expect(p.can(AppModule.sales), isFalse);
    });

    test('horas opera horas, material y gastos', () {
      final p = Permissions.fromRole(AppRole.hours);
      expect(p.can(AppModule.hours, Access.operate), isTrue);
      expect(p.can(AppModule.material, Access.operate), isTrue);
      expect(p.can(AppModule.expenses, Access.operate), isTrue);
      expect(p.can(AppModule.cashier), isFalse);
    });

    test('auditor solo ve auditoría', () {
      final p = Permissions.fromRole(AppRole.auditor);
      expect(p.modules, [AppModule.audit]);
      expect(p.can(AppModule.audit, Access.operate), isFalse);
    });
  });

  group('Permissions mapa', () {
    test('toMap y fromMap son inversos', () {
      final p = Permissions.fromRole(AppRole.cajero)
          .withLevel(AppModule.sales, Access.view);
      expect(Permissions.fromMap(Map<String, dynamic>.from(p.toMap())), p);
    });

    test('fromMap ignora basura y limita los niveles', () {
      final p = Permissions.fromMap({
        'sales': 7,
        'cashier': 'x',
        'hours': -3,
        'inexistente': 2,
        'material': 1.0,
      });
      expect(p.levelOf(AppModule.sales), 2);
      expect(p.levelOf(AppModule.cashier), 0);
      expect(p.levelOf(AppModule.hours), 0);
      expect(p.levelOf(AppModule.material), 1);
    });
  });

  group('AppUser', () {
    test('sin perms guardados hereda los de su rol', () {
      final u = user(AppRole.cajero);
      expect(u.permissions, Permissions.fromRole(AppRole.cajero));
      expect(u.can(AppModule.cashier, Access.operate), isTrue);
      expect(u.can(AppModule.material), isFalse);
    });

    test('el admin puede todo y entra al panel', () {
      final u = user(AppRole.admin);
      expect(u.isAdmin, isTrue);
      expect(u.can(AppModule.material, Access.operate), isTrue);
      expect(u.homePath, '/admin');
      expect(u.usesHub, isFalse);
    });

    test('los roles de siempre entran directo a su pantalla', () {
      expect(user(AppRole.sales).homePath, '/sales');
      expect(user(AppRole.hours).homePath, '/hours');
      expect(user(AppRole.cajero).homePath, '/cashier');
      expect(user(AppRole.auditor).homePath, '/audit');
      for (final role in AppRole.values) {
        expect(user(role).usesHub, isFalse, reason: '$role');
      }
    });

    test('un solo módulo entra directo a ese módulo', () {
      final u = user(
        AppRole.hours,
        perms: Permissions.empty.withLevel(AppModule.expenses, Access.operate),
      );
      expect(u.homePath, '/expenses');
      expect(u.usesHub, isFalse);
    });

    test('una combinación personalizada pasa por el menú de módulos', () {
      final perms = Permissions.fromRole(AppRole.sales)
          .withLevel(AppModule.cashier, Access.operate);
      final u = user(perms.primaryRole, perms: perms);
      expect(u.homePath, '/home');
      expect(u.usesHub, isTrue);
    });

    test('sin ningún módulo va al menú y no tiene acceso', () {
      final u = user(AppRole.auditor, perms: Permissions.empty);
      expect(u.homePath, '/home');
      expect(u.modules, isEmpty);
      expect(u.can(AppModule.audit), isFalse);
    });

    test('vender y cobrar a la vez no usa la delegación de caja', () {
      expect(user(AppRole.sales).usesCashDelegation, isTrue);
      final both = Permissions.fromRole(AppRole.sales)
          .withLevel(AppModule.cashier, Access.operate);
      expect(user(both.primaryRole, perms: both).usesCashDelegation, isFalse);
      expect(user(AppRole.admin).usesCashDelegation, isFalse);
    });

    test('los avisos llegan por cada módulo que opera', () {
      expect(user(AppRole.admin).notificationRoles, {AppRole.admin});
      expect(user(AppRole.cajero).notificationRoles, {AppRole.cajero});
      final both = Permissions.fromRole(AppRole.sales)
          .withLevel(AppModule.cashier, Access.operate);
      expect(
        user(both.primaryRole, perms: both).notificationRoles,
        {AppRole.cajero, AppRole.sales},
      );
    });

    test('Remisiones es un módulo aparte: ningún rol lo trae, el admin sí', () {
      for (final r in [AppRole.sales, AppRole.hours, AppRole.cajero]) {
        expect(Permissions.fromRole(r).can(AppModule.remissions), isFalse);
      }
      expect(
        Permissions.fromRole(AppRole.admin)
            .can(AppModule.remissions, Access.operate),
        isTrue,
      );
    });

    test('ventas y material más remisiones opera los tres', () {
      final p = Permissions.fromRole(AppRole.sales)
          .withLevel(AppModule.material, Access.operate)
          .withLevel(AppModule.remissions, Access.operate);
      expect(p.can(AppModule.remissions, Access.operate), isTrue);
      expect(p.can(AppModule.sales, Access.operate), isTrue);
      expect(p.can(AppModule.cashier), isFalse);
      expect(p.toMap()['remissions'], 2);
    });
  });
}
