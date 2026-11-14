import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';

/// Filtro asociado a un usuario `auditor`. Define qué subset de ventas
/// puede ver en su dashboard:
///   field: 'materialVariant' / 'material' / 'providerName' / etc.
///   value: el valor exacto (ej. 'PEDRO').
///
/// Se guarda como un mapa anidado en `users/{uid}.auditFilter`. Si el
/// rol no es auditor, este campo viene null.
class AuditFilter {
  const AuditFilter({required this.field, required this.value});
  final String field;
  final String value;

  /// Etiqueta legible del campo para mostrar en UI ("Tipo de material",
  /// "Cliente", etc.). Se mantiene en español y mapeada explícitamente
  /// para que admin entienda qué está configurando.
  String get fieldLabel => switch (field) {
        'materialVariant' => 'Tipo de material',
        'material' => 'Material',
        'providerName' => 'Cliente',
        'payerName' => 'Quién recibe',
        'paymentMethod' => 'Método de pago',
        'transferDestination' => 'Destino transferencia',
        _ => field,
      };

  Map<String, dynamic> toMap() => {'field': field, 'value': value};

  static AuditFilter? fromMap(Map<String, dynamic>? data) {
    if (data == null) return null;
    final f = data['field'] as String?;
    final v = data['value'] as String?;
    if (f == null || v == null || f.isEmpty || v.isEmpty) return null;
    return AuditFilter(field: f, value: v);
  }
}

/// Usuario de la app.
///
/// `username` es lo que el usuario digita en el login. Internamente se
/// mapea a un correo sintético (`<username>@cqg.app`) que es lo que Firebase
/// Auth necesita.
///
/// Qué puede hacer sale de [permissions] (nivel por módulo). [role] es el
/// rol "principal": `admin` es una bandera real y para el resto es solo el
/// rol derivado de los permisos, que se sigue guardando para que las
/// versiones viejas de la app funcionen. Un usuario sin `perms` guardado
/// (anterior a los permisos) hereda los de su rol.
class AppUser {
  AppUser({
    required this.uid,
    required this.username,
    required this.fullName,
    required this.role,
    Permissions? permissions,
    this.active = true,
    this.createdAt,
    this.auditFilter,
  }) : permissions = permissions ?? Permissions.fromRole(role);

  final String uid;
  final String username;
  final String fullName;
  final AppRole role;
  final Permissions permissions;
  final bool active;
  final DateTime? createdAt;

  /// Solo se setea cuando el usuario tiene el módulo de auditoría. Define
  /// qué ventas ve.
  final AuditFilter? auditFilter;

  static String emailFor(String username) =>
      '${username.trim().toLowerCase()}@cqg.app';

  bool get isAdmin => role == AppRole.admin;

  /// ¿Puede entrar al módulo [m] con al menos el nivel [level]? El admin
  /// siempre puede.
  bool can(AppModule m, [int level = Access.view]) =>
      isAdmin || permissions.can(m, level);

  /// ¿Registra el pago de una venta nueva por delegación de caja? Aplica a
  /// quien opera ventas pero no opera caja; con caja puede cobrar directo.
  bool get usesCashDelegation =>
      !isAdmin &&
      permissions.can(AppModule.sales, Access.operate) &&
      !permissions.can(AppModule.cashier, Access.operate);

  /// Módulos a los que tiene acceso (sin contar el panel del admin).
  List<AppModule> get modules => permissions.modules;

  /// ¿Debe pasar por el menú de módulos? Solo si tiene acceso a más de uno
  /// y su combinación no es la de un rol completo; los usuarios que siguen
  /// siendo "un cajero" o "un encargado de horas" entran directo.
  bool get usesHub =>
      !isAdmin && modules.length > 1 && !permissions.matchesRole(role);

  /// Pantalla a la que entra al iniciar sesión.
  String get homePath {
    if (isAdmin) return '/admin';
    final mods = modules;
    if (mods.isEmpty) return '/home';
    if (mods.length == 1) return mods.first.path;
    if (permissions.matchesRole(role)) return _roleHome(role);
    return '/home';
  }

  static String _roleHome(AppRole role) => switch (role) {
        AppRole.admin => '/admin',
        AppRole.sales => '/sales',
        AppRole.hours => '/hours',
        AppRole.cajero => '/cashier',
        AppRole.auditor => '/audit',
      };

  /// Roles a los que apuntan las notificaciones que le llegan. El admin
  /// solo recibe las dirigidas a `admin`, igual que antes.
  Set<AppRole> get notificationRoles {
    if (isAdmin) return {AppRole.admin};
    return {
      if (permissions.can(AppModule.cashier, Access.operate)) AppRole.cajero,
      if (permissions.can(AppModule.sales, Access.operate)) AppRole.sales,
      if (permissions.can(AppModule.hours, Access.operate)) AppRole.hours,
      if (permissions.can(AppModule.audit)) AppRole.auditor,
    };
  }

  Map<String, dynamic> toMap() => {
        'username': username,
        'fullName': fullName,
        'role': role.id,
        'perms': permissions.toMap(),
        'active': active,
        'createdAt': createdAt == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(AppClock.toInstant(createdAt!)),
        if (auditFilter != null) 'auditFilter': auditFilter!.toMap(),
      };

  factory AppUser.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    final data = snap.data()!;
    final role = AppRole.fromId(data['role'] as String);
    final rawPerms = data['perms'];
    return AppUser(
      uid: snap.id,
      username: data['username'] as String,
      fullName: data['fullName'] as String,
      role: role,
      permissions: rawPerms is Map
          ? Permissions.fromMap(Map<String, dynamic>.from(rawPerms))
          : Permissions.fromRole(role),
      active: (data['active'] as bool?) ?? true,
      createdAt: data['createdAt'] == null
          ? null
          : AppClock.fromInstant((data['createdAt'] as Timestamp).toDate()),
      auditFilter:
          AuditFilter.fromMap(data['auditFilter'] as Map<String, dynamic>?),
    );
  }
}
