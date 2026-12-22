# Arquitectura

Capas, providers, routing y patrones que rigen el código. Si tocás
arquitectura, actualizá este doc.

## Capas

Cada feature en `lib/features/<name>/` sigue **clean architecture light**:

```
presentation/   ← widgets, screens, ConsumerWidget. NO accede a Firebase directo.
    ↓ consume
data/           ← Repository (Firebase Firestore/Auth) + providers de Riverpod.
    ↓ usa
domain/         ← Modelos puros + lógica de negocio. Sin imports de Firebase ni Flutter.
```

**Regla**: `presentation/` nunca importa `cloud_firestore` ni `firebase_auth`.
Si necesita data, usa un provider expuesto desde `data/`.

## Estado: Riverpod

Convenciones:

- **Providers globales** se declaran al final del archivo donde vive el
  repositorio o modelo. No hay un `providers.dart` centralizado.
- **Naming:**
  - `xxxRepositoryProvider` — singleton del repo (`Provider<XxxRepository>`).
  - `xxxProvider` — stream/future del data leído del repo. Casi siempre `autoDispose`.
  - `xxxByIdProvider`, `xxxByRangeProvider` — `family` con argumento tipado.
- **`ref.watch(authStateProvider)`** dentro de un StreamProvider es la
  forma de **rebindear listeners cuando cambia la sesión**. Hacelo en
  todos los providers que tocan Firestore. Si no, los listeners viejos
  se quedan con tokens stale post-login y devuelven `permission-denied`.
- **`autoDispose`** por default — solo prescindir cuando explícitamente
  querés que el stream sobreviva navegación (caso raro).

### Patrón estándar de provider de stream

```dart
final salesByRangeProvider =
    StreamProvider.family.autoDispose<List<Sale>, SalesDateRange>((ref, range) {
  ref.watch(authStateProvider);   // ← rebind on auth change
  return ref
      .watch(salesRepositoryProvider)
      .watchByDateRange(range.start, range.end);
});
```

### Métricas: separar "data crudo" de "métrica computada"

`metrics.dart` expone:

- `salesByRangeProvider` → lista cruda de `Sale`.
- `salesMetricsProvider(range)` → un `Provider.family` que mapea
  `salesByRangeProvider.whenData(SalesMetrics.compute)`. Esto memoiza:
  Riverpod recompute solo si cambia la lista de ventas, no en cada `build()`.

Mismo patrón para `clientMetricsProvider`, `hoursMetricsProvider`.

## Routing: go_router

Una sola instancia en `lib/core/routing/app_router.dart`:

- **`routerProvider`** — único `Provider<GoRouter>`.
- **`_routerRefreshProvider`** — `ValueNotifier<int>` que listenea
  `authStateProvider` + `currentProfileProvider` para que el router
  reaccione a cambios de sesión sin recrearse.
- **`redirect`** — única fuente de verdad sobre acceso por rol:
  - No logueado → `/login`
  - Logueado sin perfil cargado → `/` (splash con spinner)
  - Logueado con perfil → `AppUser.homePath`: `/admin` para el admin; para
    el resto, su módulo si solo tiene uno, la pantalla de su rol si sus
    permisos son los de un rol completo (cajero, encargado de horas…), o
    el menú de módulos `/home` si tiene una combinación propia
  - Acceso a una ruta de un módulo que no tiene (`can(módulo, ver)`) →
    su home
- **ShellRoute para admin** — el admin tiene NavigationRail/drawer
  persistente vía `AdminShell`. Las rutas `/admin/*` viven adentro.
- **Patrón dual operativo/gerencia** — `/hours` (fuera del shell,
  pantalla operativa del rol) + `/admin/hours` (dentro del shell,
  vista de gerencia) es el precedente que siguió `/material` +
  `/admin/material`: la persona que hace el trabajo entra por la
  ruta top-level, el admin ve el agregado desde el shell. Ambos
  apuntan al mismo detalle (`/material/:id`) para no duplicar pantalla.
- **Detalle/edit** — patrón `(_, state) => _EditXRoute(id: state.pathParameters['id']!)`
  donde `_EditXRoute` envuelve el screen con un `_asyncEntityScreen` helper
  que maneja loading/error/null antes de pasarle el modelo al screen real.

## Firebase init

En `main.dart`:

1. `WidgetsFlutterBinding.ensureInitialized()`.
2. Init en paralelo: timezones, locale `es_CO`, Firebase.
3. `SharedPreferences` para tema (sincrono después de cargar).
4. `Firestore.persistenceEnabled = true` **solo en native** (`!kIsWeb`),
   en try/catch (IndexedDB puede fallar en incógnito web).
5. `runApp(ProviderScope(...))`.

El `_initFirebase` traga el error `duplicate-app` que aparece en mobile
cuando el plugin nativo inicializa antes que Dart.

## Auth: pseudo-emails

Firebase Auth exige emails. La app usa **username + password** internamente.
`AppUser.emailFor(username) => '$username@cqg.app'`. Los usuarios nunca
ven correos. Cuando admin crea un usuario, le pasa solo el username.

## Multi-platform: conditional imports

Para código que diverge entre web y native usamos imports condicionales:

```dart
import '_export_io.dart' if (dart.library.html) '_export_web.dart' as deliver;
```

- `_export_io.dart` — usa `dart:io`, `path_provider`, `share_plus`.
- `_export_web.dart` — usa `dart:html` para Blob + AnchorElement download.

Ambos archivos exportan la **misma API pública** (`ExportFile` class,
`deliverFiles(...)` function). El consumidor (`xlsx_export_service.dart`)
no sabe en qué plataforma corre.

**Nunca** importes directo `dart:io` desde un archivo compartido —
romperá el bundle web aunque uses `kIsWeb` para gatear.

## Formulario de ventas

`sale_form_screen.dart` lleva la creación/edición de una venta con la
estructura canónica de la app (fecha, documento, cliente, uno o más
items de material, totales). Es un layout estático — no hay un
constructor dinámico que pueda romperlo.

**Items de material** — el formulario soporta uno o varios items por
venta. El primer item es obligatorio; los adicionales se agregan con
el botón "Agregar otro material" y se pueden quitar uno a uno.
Internamente, cada item es un `_ItemFormState` con sus propios
controllers (cantidad, precio) más las selecciones reactivas de
material/variante/unidad. Al submit, se mapean a `SaleItem` y se pasan
al repo via `items: [...]`.

**Mirror del primer item** — `SalesRepository.createSale` / `updateSale`
escribe `items[0]` también a los campos top-level (`material`,
`materialVariant`, `unit`, `quantity`, `unitPrice`) para que las
queries indexadas (auditor filtrado por material/variant) sigan
funcionando. El `totalValue` siempre se recalcula como suma de los
subtotales de items.

Si agregás un campo core nuevo al modelo Sale:
1. Sumalo al constructor de `Sale` y a `toMap` / `fromSnapshot`.
2. Sumá el widget al layout de `sale_form_screen.dart` y a la
   pantalla de detalle (`sale_detail_screen.dart`).
3. Si el campo va a la card o al export xlsx, actualizalos también.

Ver `docs/workflows.md` → "Agregar un campo core a Sale".

## Horas: jornada general y turnos

- `HoursCalculator(schedule)` es puro y solo conoce un `WorkSchedule`.
  No sabe de turnos ni de trabajadores.
- La **jornada general** vive en `settings/work_schedule` (solo admin).
  Un **turno** (`work_shifts/{id}`, admin + hours) reemplaza los rangos
  ordinarios y el almuerzo: `WorkShift.applyTo(jornadaGeneral)` devuelve
  el `WorkSchedule` efectivo. Las franjas diurna/nocturna siempre salen
  de la jornada general.
- Cada `hours_entries` guarda `shiftId`/`shiftName`. Al abrir el día se
  copia el turno activo del trabajador (`workers.shiftId`); después se
  puede cambiar solo para ese día. Toda pantalla que calcule pasa por
  `resolveSchedule(base, shifts, entry.shiftId)`; sin turno (o en
  registros viejos) cae a la jornada general.
- El `breakdown` se persiste al cerrar, así que editar un turno no
  altera días ya calculados — solo los que se abran o editen después.
- Las pantallas esperan `workShiftsProvider.future` antes de guardar:
  resolver con la lista aún sin cargar dejaría persistido un desglose
  calculado con la jornada general.

## Permisos por módulo

- El acceso sale de `AppUser.permissions` (`Permissions`, nivel 0/1/2 por
  `AppModule`), no del rol. `admin` es la única bandera real
  (`AppUser.isAdmin`). Las pantallas preguntan `profile.can(módulo, nivel)`.
- `users/{uid}.role` se sigue escribiendo (rol principal derivado) para
  que las versiones viejas de la app funcionen; un usuario sin `perms`
  hereda los de su rol, **tanto en el cliente como en las reglas**
  (`legacyPerm()`). Nada de eso requiere migrar datos.
- Las reglas usan `can('<módulo>', nivel)`. Quien opera `cashClose`
  también lee ventas, abonos, gastos y material, porque el resumen del
  cierre los necesita.
- Notificaciones: `AppUser.notificationRoles` traduce los permisos a los
  ids de rol a los que apuntan los avisos (`admin` solo recibe los de
  `admin`). Se hace una query por rol (no `array-contains-any`) porque la
  regla de lectura evalúa un rol por consulta.
- Menú `/home` (`HomeHubScreen`) para quien tiene varios módulos; cada
  módulo muestra un `HubButton` para volver.

## Informe del día (cierre de caja)

La caja es **automática**: no se abre ni se cierra. Cada día calendario
(hora de Colombia) es un informe que se arma con lo registrado; `Hoy` es
siempre el día en curso y a la medianoche empieza otro en cero (base 0). El
único dato propio es el **conteo opcional** de efectivo en
`cash_days/{YYYY-MM-DD}` (`CashDayCount`, se puede repetir: queda el último).
Los turnos antiguos de `cash_shifts` solo se leen para el historial.

Vive como la pestaña **Cierre** de la pantalla de Caja
(`CashierHomeScreen` → `CashClosePanel`, vistas Hoy | Historial). Quien tiene
el módulo de cierre pero no el de caja lo ve como pantalla propia en
`/cashier/cierre` (`CashCloseScreen`). Para un día se arma un `CashShift`
sintético (`CashShift.forDay`, `isDay: true`) que reutiliza `DaySummary` y el
PDF; el historial (`DayHistory.build`, puro, con tests) junta cobros, gastos,
conteos y turnos antiguos de los últimos 60 días. El admin puede corregir un día hasta 3 días después
(`CashEditWindow`, puro con tests): `CashDayEditScreen` (`/cashier/dia/:date`)
lista lo del día y abre los formularios existentes con `?date=` (ventas,
gastos/pagos, material) y el abono con `registeredAt`; en cargas tardías las
fotos obligatorias son opcionales. La ventana se aplica en cliente (pantalla y
selectores de fecha), no en `firestore.rules`. Al pedir el informe,
`CashSummaryService`:

1. Lee los datos: abonos de la ventana del informe `(periodStart, closedAt]` (día: de las 12:00 a. m. hasta ahora o el final del día)
   (de cada abono saca su venta, `sales/{id}/payments`), y ventas, gastos y
   material del `businessDate`, más los costos de compra
   (`material_costs`, solo admin). Una sección que no se pueda leer queda
   como "No disponible" en vez de mostrar ceros.
2. `DaySummary.compute` (puro, con tests) arma el resumen con estas reglas:
   - En **ventas** solo cuentan las del día con pago total o parcial; las
     sin pago se informan aparte y no suman.
   - El dinero de **ventas de otros días** (abono de venta anterior, abono
     de deuda si la venta tiene plazo, o de venta posterior) va aparte, no
     es "vendido de hoy" y no entra al resultado.
   - **Resultado** = vendido (con pago) − gastos − compras de material
     (costos). Sin permiso para ver costos queda "No disponible".
   - Incluye la **actividad del día** (qué, quién, hora).
3. `DaySummaryPdf` lo dibuja como informe de varias páginas con Roboto
   embebida (`assets/fonts`), para que tildes y ñ salgan bien, y
   `XlsxExportService.deliverPdf` lo descarga o comparte.

**No se envía por correo**: solo se descarga, desde el detalle del cierre o
desde el historial. Corre en el cliente (no hay Cloud Functions) y el cierre
es inmutable, así que el PDF sale igual cada vez.

El **historial de cierres** (en `CashClosePanel`) usa `SearchFilterHeader`
(búsqueda por fecha, persona o nota; chips Todos/Cuadran/Con diferencias;
rango de fechas). Cada cierre abre `CashCloseDetailScreen`, que muestra el
mismo `DaySummary` con todo el detalle y permite descargar el PDF.

## Entrega, caja de una pantalla, clientes y utilidad

- **Entrega (venta → material):** `Sale.delivery` (`pending`/`delivered`) con
  fecha y hora editables y fotos. Marcarla `delivered` crea, en la misma
  transacción, una salida de material por ítem (`SaleDeliverySync`); detalle
  en `docs/data-model.md` → "Sincronización venta → salida de material".
  Se carga en el formulario de venta o desde el detalle (`DeliveryEditor` /
  `saveSaleDelivery`), también fuera de la ventana de 24 h.
- **Caja en una pantalla:** `/cashier/:id` (`SaleProcessScreen`) reúne cobrar,
  procesar, devolver, cancelar, plazo, pérdida y el historial de abonos
  (`SalePaymentsPanel`, mismo panel que la ruta histórica `/payments`). Ya no
  hay paso de "iniciar proceso": `processRequest` y `returnToSales` aceptan
  `generada`, y `registerPayment` sobre una solicitud abierta la procesa en la
  misma transacción.
- **Clientes:** `/sales/clients` (buscador + filtros + orden) y
  `/sales/clients/:key` (detalle e histórico). Se arma en cliente agrupando
  todas las ventas por nombre normalizado (`ClientSummary`). El saldo por
  cobrar solo se muestra a caja y admin.
- **Utilidad (solo admin):** `/admin/profit`. `ProfitReport` (motor puro,
  `test/profit_report_test.dart`) calcula, en general, ventas procesadas del
  rango − compras de material (el valor cargado en `material_costs` a los
  ingresos del rango) − gastos − pagos − pérdidas de cartera. No asocia costos
  a una venta ni a un material: son sumas generales. Abre en **este mes** (la
  única pantalla que no abre en hoy). Los ingresos sin valor cargado se avisan
  en una línea; `/admin/profit/costs` los lista para cargarlos. Las comisiones
  no restan: solo se guarda a quién corresponden, no el valor.

## Listas maestras

`master_lists/{listId}` + subcolección `items/{itemId}`. El admin las
edita desde un panel. Cada lista tiene:

- `allowFreeText` — si `true`, el `MasterListField` permite captura
  libre (cualquier valor que el usuario escriba queda como sugerencia
  `userSuggested: true`). Si `false`, dropdown estricto.
- Items con `parent` opcional — permite jerarquías (ej. tipos de
  material por material principal).

El mapeo **listId → campo de Sale que referencia** vive en
`master_lists_repository.dart` (`_saleFieldByListId`). Es lo que
permite que **renombrar un item propague a sales históricas**.
Si agregás una lista nueva que aparece en sales, sumala a ese mapa.

## Anti-duplicados

Tres capas en `MasterListField` y `confirmFreeTextValues`:

1. **Autocomplete en vivo** mientras tipean.
2. **Snap on blur** — al perder foco, si lo escrito normaliza a un
   canónico existente (incl. fonética), se ajusta silenciosamente.
3. **Modal de confirmación al guardar** — `confirmFreeTextValues` en
   `duplicate_check.dart` corre antes del submit y abre un modal si
   detecta similitud Levenshtein sospechosa.

Normalización en `core/utils/text_match.dart` (h muda, b/v, z=s, etc.).

## Theme

`AppTheme.light()` y `AppTheme.dark()` en `core/theme/app_theme.dart`.
Paleta en `app_colors.dart` (verdes corporativos + grises 100 % neutros).

El modo se persiste en SharedPreferences (`themeModeProvider`).

## Notificaciones in-app

El bell del AppBar + bottom sheet con la lista de notifs. **No** usamos
FCM/APNs por ahora (push del SO requiere setup de Mac + service workers
+ certificados iOS) ni Cloud Functions custom (la app no tiene backend
propio — la única excepción es la extensión oficial de correo del
control de material, ver más abajo, que es un paquete manejado por
Google, no código nuestro).

**Arquitectura:**

- Colección plana `notifications/{id}` (ver `docs/data-model.md`).
- Cliente escribe la notif **en la misma `runTransaction`** que produce
  el evento. Lo hace `NotificationsRepository.emitInTxn`, que solo hace
  `txn.set` (sin reads) para no romper la regla de Firestore "todos los
  reads antes que los writes".
- Cliente lee via dos queries paralelas (`targetUids` / `targetRoles`)
  porque Firestore no permite OR. El merge + dedup + recorte a 30 días
  vive en `_merge` del repo.

**Triggers actuales** (ver tabla en `docs/workflows.md` → "Agregar un
tipo nuevo de notificación"):

| Evento                       | Target                            |
|------------------------------|-----------------------------------|
| sales/admin crea solicitud   | roles cajero + admin              |
| cajero procesa               | uid del sales que la creó         |
| cajero cancela               | uid del sales que la creó         |
| cajero devuelve a sales      | uid del sales que la creó         |
| cajero marca pérdida         | rol admin                         |
| admin anula abono            | uid del cajero que lo registró    |

**Anti-ruido:** registerPayment, takeRequest, updates menores NO disparan
notif. Si en el futuro se justifica avisar un abono individual, se suma
un tipo nuevo (no se reutiliza `saleProcessed`).

**UI:**

- `NotificationsBell` (en `lib/shared/widgets/`) vive en
  `AppBar.actions` de cada home por rol, y dentro del rail/drawer del
  AdminShell.
- `NotificationsSheet` se abre como `showModalBottomSheet` con
  `isScrollControlled: true` (DraggableScrollableSheet adentro). Filtro
  "Todas / No leídas" y botón "Marcar todas" arriba.
- **Agrupación visual:** consecutivas del mismo `type` dentro de 1h se
  unen en un grupo expandible (cada notif persiste por separado en
  backend). Esto se computa en `_groupNotifications` del sheet.
- Tap en item → `markAsRead` + navegación al recurso (path según rol:
  cajero/admin van a `/cashier/:id`, el resto a `/sales/:id`).

**Cuándo evaluar mover a push del SO:** si el usuario necesita avisos
con la app cerrada o en background. Hoy no es el caso — los avisos son
útiles solo durante la sesión activa de trabajo, y el bell con badge
cubre el 100% de ese flujo.

## Cloud Storage: fotos del control de material

Primera vez que la app sube archivos binarios (hasta ahora solo
generaba/compartía `.xlsx`). Patrón en
`lib/features/material/data/material_entries_repository.dart`:

- **Sin conditional import** — a diferencia de `xlsx_export_service`
  (que sí diverge web/native), `image_picker` y `firebase_storage`
  exponen la misma API en las 3 plataformas: `XFile.readAsBytes()` +
  `Reference.putData(Uint8List)`. Un solo archivo de código sirve para
  Android, iOS y Web.
- **Id generado en cliente antes de subir**: `_col.doc()` da un id sin
  escribir todavía. Se usa ese id para el path en Storage
  (`material_entries/{id}/...`) y luego para el doc de Firestore — así
  las fotos ya tienen URL antes de que el doc exista.
- **Download URLs sin sesión**: `getDownloadURL()` de Firebase Storage
  devuelve una URL con un token embebido que **no requiere Firebase
  Auth** para verse — es justo lo que permite incrustar la foto como
  `<img>` en el correo a gerencia sin que el destinatario tenga que
  loguearse. La lectura autenticada (`storage.rules`) es una capa
  aparte que protege quién puede listar/enumerar objetos desde la app.
- **`storage.rules`** (raíz del repo, análogo a `firestore.rules`) NO
  usa `firestore.get()` cross-service, a pesar de que en teoría
  permitiría leer `users/{uid}` y decidir el rol igual que Firestore —
  se probó (compila sin error) pero en runtime siempre devuelve
  `permission-denied` para este proyecto (ver comentario largo al
  principio del archivo). Storage solo exige sesión autenticada; el
  control de acceso real por rol lo hace `firestore.rules` sobre
  `material_entries`. Deploy: `firebase deploy --only storage`. Después
  de desplegar reglas nuevas, esperar ~20-30s antes de probar — la
  propagación no es instantánea y un test inmediato puede dar falsos
  negativos.

## Extensión de correo: `firestore-send-email`

El control de material manda un correo a gerencia por cada ingreso
nuevo. Como la app no tiene backend custom, esto usa la extensión
oficial de Firebase **`firestore-send-email`**: el cliente escribe un
doc en `mail/{id}` (`to` + `message.subject/html`) y la extensión —
instalada y configurada por el usuario, con sus propias credenciales
SMTP — lo envía. Es la única pieza de la app que corre como Cloud
Function, pero es un paquete pre-armado y mantenido por Google, no
código que mantengamos nosotros.

Si `settings/material_notifications.recipientEmails` está vacío, el
repo no escribe nada en `mail/` — el resto del flujo (dashboard,
notificación in-app) sigue funcionando igual. Sin la extensión
instalada, los docs en `mail/` simplemente quedan sin procesar; no
rompen nada.

## Auditor: filtro genérico

`AppUser.auditFilter: AuditFilter?` con `field` + `value`. El campo
puede ser cualquier columna indexable de `sales`: `materialVariant`,
`material`, `providerName`, `payerName`, `paymentMethod`,
`transferDestination`. El dashboard usa `salesByFieldProvider` para
filtrar.

Para agregar un nuevo campo filtrable, actualizá:
- `user_form_screen.dart` → `_fieldOptions`, `_listIdForField`, `_labelForField`.
- `app_user.dart` → `AuditFilter.fieldLabel`.
