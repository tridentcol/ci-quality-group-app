/// Los roles fijos de la app.
///
/// El rol sigue existiendo, pero ya no decide por sí solo qué puede hacer
/// un usuario: el acceso real sale de [Permissions] (nivel por módulo).
/// `admin` es el único rol que sigue siendo una bandera aparte: da todo y
/// es lo único que habilita panel, usuarios, configuración y borrados.
/// Para el resto, `users/{uid}.role` se guarda como el rol "principal"
/// derivado de los permisos, para que las versiones viejas de la app
/// sigan funcionando hasta actualizarse.
///
/// - `admin`: control total + métricas + listas maestras + usuarios.
/// - `sales`: registra solicitudes de venta y consulta históricos propios.
/// - `hours`: marca entrada/salida de los trabajadores, administra los
///   turnos y registra ingresos/salidas de material.
/// - `cajero`: toma las solicitudes de sales, las procesa, registra
///   abonos parciales y marca pérdidas. Es la única vía para mover el
///   workflow más allá de `generada`.
/// - `auditor`: lectura solamente, dashboard filtrado por un campo
///   configurable. Pensado para socios/inversores que quieren ver
///   solo las ventas de su material/variante (ej. Pedro ve solo
///   ventas con `materialVariant == "PEDRO"`).
enum AppRole {
  admin,
  sales,
  hours,
  cajero,
  auditor;

  String get label => switch (this) {
        AppRole.admin => 'Administrador',
        AppRole.sales => 'Control de ventas',
        AppRole.hours => 'Horas y material',
        AppRole.cajero => 'Caja',
        AppRole.auditor => 'Auditor / Inversor',
      };

  String get id => name;

  static AppRole fromId(String id) => AppRole.values.firstWhere(
        (r) => r.id == id,
        orElse: () => throw ArgumentError('Rol desconocido: $id'),
      );
}

/// Niveles de acceso a un módulo.
class Access {
  Access._();

  static const none = 0;

  /// Ver: leer los datos del módulo.
  static const view = 1;

  /// Operar: ver y además crear/editar según las reglas de cada módulo.
  /// Borrar, anular y configurar siguen siendo solo del administrador.
  static const operate = 2;

  static String label(int level) => switch (level) {
        operate => 'Operar',
        view => 'Ver',
        _ => 'Sin acceso',
      };
}

/// Módulos de la app a los que el admin da acceso por separado.
enum AppModule {
  sales(
    'Ventas',
    'Registrar ventas y consultarlas.',
    '/sales',
  ),
  cashier(
    'Caja',
    'Procesar ventas, registrar abonos y marcar pérdidas.',
    '/cashier',
  ),
  cashClose(
    'Cierre de caja',
    'Abrir y cerrar la caja y descargar el informe del día.',
    '/cashier/cierre',
  ),
  expenses(
    'Gastos',
    'Registrar y consultar los gastos de bodega.',
    '/expenses',
  ),
  hours(
    'Horas y turnos',
    'Marcar horas de los trabajadores y administrar los turnos.',
    '/hours',
  ),
  material(
    'Material',
    'Registrar ingresos y salidas de material con foto.',
    '/material',
  ),
  remissions(
    'Remisiones',
    'Generar la remisión de transporte en PDF y consultar las anteriores.',
    '/remissions',
  ),
  audit(
    'Auditoría',
    'Dashboard de solo lectura filtrado por el criterio del usuario.',
    '/audit',
  );

  const AppModule(this.label, this.description, this.path);

  final String label;
  final String description;

  /// Ruta de entrada al módulo.
  final String path;

  String get id => name;

  /// Niveles que tienen sentido para el módulo. Auditoría solo se ve; los
  /// demás se pueden ver u operar.
  List<int> get levels => this == AppModule.audit
      ? const [Access.none, Access.view]
      : const [Access.none, Access.view, Access.operate];
}

/// Nivel de acceso por módulo de un usuario.
///
/// Se guarda en `users/{uid}.perms` como `{ "<módulo>": 0|1|2 }`. Los
/// usuarios anteriores a los permisos no tienen ese campo: su acceso se
/// deriva de su rol con [Permissions.fromRole], que reproduce exactamente
/// lo que ese rol podía hacer. `firestore.rules` hace la misma derivación;
/// si se cambia esta tabla hay que cambiar `legacyPerm()` allá también.
class Permissions {
  const Permissions(this._levels);

  final Map<AppModule, int> _levels;

  static const empty = Permissions({});

  /// Lee el mapa guardado en Firestore. Tolerante: niveles ausentes o
  /// inválidos quedan en "sin acceso".
  factory Permissions.fromMap(Map<String, dynamic> raw) {
    final levels = <AppModule, int>{};
    for (final m in AppModule.values) {
      final v = raw[m.id];
      if (v is num) levels[m] = v.toInt().clamp(0, 2);
    }
    return Permissions(levels);
  }

  /// Lo que el rol [role] podía hacer antes de que existieran los permisos
  /// por módulo.
  factory Permissions.fromRole(AppRole role) => switch (role) {
        AppRole.admin => Permissions({
            for (final m in AppModule.values)
              m: m == AppModule.audit ? Access.view : Access.operate,
          }),
        AppRole.sales => const Permissions({AppModule.sales: Access.operate}),
        AppRole.cajero => const Permissions({
            AppModule.cashier: Access.operate,
            AppModule.cashClose: Access.operate,
            AppModule.expenses: Access.operate,
          }),
        AppRole.hours => const Permissions({
            AppModule.hours: Access.operate,
            AppModule.material: Access.operate,
            AppModule.expenses: Access.operate,
          }),
        AppRole.auditor => const Permissions({AppModule.audit: Access.view}),
      };

  int levelOf(AppModule m) => _levels[m] ?? Access.none;

  bool can(AppModule m, [int level = Access.view]) => levelOf(m) >= level;

  /// Módulos con al menos acceso de lectura, en el orden del enum.
  List<AppModule> get modules => [
        for (final m in AppModule.values)
          if (can(m)) m,
      ];

  Permissions withLevel(AppModule m, int level) =>
      Permissions({..._levels, m: level});

  Map<String, int> toMap() => {
        for (final m in AppModule.values) m.id: levelOf(m),
      };

  /// Rol "principal" que se guarda en `users/{uid}.role` para las
  /// versiones viejas de la app. Para quien tiene los permisos de un rol
  /// completo devuelve ese mismo rol.
  AppRole get primaryRole {
    if (can(AppModule.cashier) || can(AppModule.cashClose)) {
      return AppRole.cajero;
    }
    if (can(AppModule.sales)) return AppRole.sales;
    if (can(AppModule.hours) ||
        can(AppModule.material) ||
        can(AppModule.expenses)) {
      return AppRole.hours;
    }
    return AppRole.auditor;
  }

  /// ¿Son idénticos a los de [role]? Sirve para saber si el usuario sigue
  /// siendo "un cajero" o "un encargado de horas" tal cual, y por tanto
  /// entra directo a su pantalla sin pasar por el menú de módulos.
  bool matchesRole(AppRole role) {
    final base = Permissions.fromRole(role);
    for (final m in AppModule.values) {
      if (levelOf(m) != base.levelOf(m)) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is Permissions &&
      AppModule.values.every((m) => other.levelOf(m) == levelOf(m));

  @override
  int get hashCode => Object.hashAll(AppModule.values.map(levelOf));
}

/// Plantillas que llenan la matriz de permisos con un clic. Son un punto
/// de partida: después el admin puede ajustar módulo por módulo.
class PermissionPreset {
  const PermissionPreset(this.label, this.permissions);

  final String label;
  final Permissions permissions;

  static final all = <PermissionPreset>[
    PermissionPreset('Ventas', Permissions.fromRole(AppRole.sales)),
    PermissionPreset('Horas y material', Permissions.fromRole(AppRole.hours)),
    PermissionPreset('Caja', Permissions.fromRole(AppRole.cajero)),
    PermissionPreset('Auditor', Permissions.fromRole(AppRole.auditor)),
  ];
}
