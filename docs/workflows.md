# Playbooks — Cómo hacer cambios comunes

Recetas paso a paso. Si vas a hacer algo de esta lista, seguila al pie
de la letra. Si tu cambio no está acá pero lo querés agregar al canon,
sumalo después de hacerlo.

---

## 1. Agregar un campo nuevo al modelo `Sale`

Caso: el admin quiere capturar un dato adicional en cada venta (ej.
"orden de compra del cliente"). El formulario de ventas ya no tiene
constructor dinámico: cualquier campo nuevo es core y se suma al
layout estático.

1. **`lib/features/sales/domain/sale.dart`**:
   - Agregalo al constructor con `required` o como nullable.
   - Agregá el final field con su tipo.
   - Sumalo a `toMap()`.
   - Sumalo a `fromSnapshot()` con el cast correcto. Para ventas viejas
     que no lo tienen, definí default sensato (`?? defaultValue`).
   - Si es un campo de un item (no de la venta), agregalo a `SaleItem`
     en su lugar y replicá los pasos en la sección de items.
2. **`lib/features/sales/data/sales_repository.dart`**:
   - Agregalo a la signatura de `createSale(...)`.
   - Agregalo a `updateSale(...)`. Si es nullable y querés permitir
     "limpiar", sumá un flag `clearXxx: bool = false` (patrón de
     `clearCashAmount` etc.).
   - Pasalo al `Sale(...)` que se construye en `createSale`.
3. **`lib/features/sales/presentation/sale_form_screen.dart`**:
   - Sumá state field (`String? _xxx`).
   - Init desde `editingSale` en `initState`.
   - Sumá el widget al `build` (`TextFormField`, dropdown,
     `MasterListField`, etc.).
   - Recoge en `_submit` y pasalo al `createSale`/`updateSale`.
4. **`lib/features/sales/presentation/sale_detail_screen.dart`**:
   - Sumá un `_Row(label: ..., value: ...)` en el card principal donde
     corresponda.
5. **`lib/shared/services/xlsx_export_service.dart`**:
   - Sumá la columna al header + width + valor en la fila.
6. **`docs/data-model.md`**:
   - Documentá el campo en la tabla de `sales/{id}`.
7. **Validar:**
   - `flutter analyze`
   - Correr en emulador / chrome
   - Crear una venta nueva y editarla.
   - Verificar que ventas viejas siguen funcionando (backwards-compat).

---

## 2. Agregar una lista maestra nueva

Caso: el admin necesita un nuevo dropdown gestionable (ej. "tipos de
empaque").

1. **`lib/features/admin/data/master_lists_repository.dart`**:
   - Sumá al array de `_defaultListsSeed()`:
     ```dart
     {
       'id': 'package_types',
       'name': 'Tipos de empaque',
       'allowFreeText': true,
       'description': 'Cómo viene empaquetado el material recibido.',
       'items': <String>['Granel', 'Caja', 'Bolsa', 'Paleta'],
     },
     ```
   - Si la lista se referencia desde `sales`, sumala a `_saleFieldByListId`:
     ```dart
     'package_types': 'packageType',
     ```
2. **`docs/data-model.md`**: agregala a la tabla de listas maestras existentes.
3. **El field en sale form**: ver receta 1 paso 4 (case en `_buildCoreField`
   con `MasterListField(listId: 'package_types', ...)`).
4. **Validar:**
   - Login como admin → abrir "Listas maestras". Eso dispara `seedDefaults`
     y crea la lista nueva.
   - Si el admin ya había abierto el panel antes (en la misma sesión),
     el `_didSeed` flag salta. Hacé logout/login.
5. **Reglas de Firestore**: no requiere cambios — `master_lists/{listId}`
   y `items/{itemId}` ya cubren cualquier lista nueva.

---

## 3. Agregar un módulo o cambiar los permisos

El acceso ya no sale de un rol único sino de un **nivel por módulo**
(`Permissions`, ver `docs/data-model.md` → `users/{uid}`). Dar a alguien
un acceso distinto no requiere código: se hace desde Usuarios, con la
matriz de permisos y las plantillas. Esta receta es para cuando aparece
un **módulo nuevo** (ej. "inventario") que debe poder darse por separado.

1. **`lib/core/constants/roles.dart`**:
   - Sumá el valor a `AppModule` (`label`, `description`, `path`) y, si
     solo admite ver, ajustá `levels`.
   - Decidí qué roles de siempre lo tenían y sumalo a
     `Permissions.fromRole` (si ninguno, no hace falta).
2. **`firestore.rules`**:
   - Usá `can('<módulo>', 1)` para leer y `can('<módulo>', 2)` para
     escribir en cada `match` de la colección nueva.
   - Si un rol de siempre ya accedía a ese dato, sumalo al `legacyPerm()`
     con la **misma tabla** que `Permissions.fromRole`.
   - **Desplegá las reglas antes del cliente**: `firebase deploy --only firestore:rules`.
3. **`lib/core/routing/app_router.dart`**: sumá el prefijo con su guardia
   `allowed(AppModule.<módulo>)` y la ruta del módulo. Si es un destino de
   entrada, el menú `/home` ya lo lista solo (usa `AppModule.path`).
4. **`lib/shared/widgets/role_pill.dart`**: sumá un color en
   `ModulePill.colorOf`.
5. **Pantallas**: preguntá los permisos con `profile.can(AppModule.x, Access.operate)`
   — **nunca** compares el rol (`profile.role == ...`). Solo `isAdmin`
   sigue siendo una bandera. Agregá `HubButton` a la barra superior del
   home del módulo.
6. **Validar**: con usuarios de prueba (uno con solo ese módulo, uno sin
   acceso, uno legacy sin `perms`) confirmar permitido/denegado.

> Las reglas se pueden probar contra el emulador local de Firestore
> (`firebase emulators:exec --only firestore`, requiere JDK 21) con
> `@firebase/rules-unit-testing`: la matriz usuario × operación y la
> equivalencia "usuario sin `perms` == usuario con los permisos de su rol"
> es la comprobación más valiosa al tocar permisos.

---

## 4. Agregar un campo filtrable para el rol auditor

Caso: querés que un auditor pueda filtrar por algo nuevo (ej. por unidad).

1. **`lib/features/admin/presentation/user_form_screen.dart`**:
   - Sumá el campo a `_AuditorFilterCard._fieldOptions`.
   - Sumá al switch de `_listIdForField` y `_labelForField`.
2. **`lib/features/auth/domain/app_user.dart`**:
   - Sumá al switch de `AuditFilter.fieldLabel`.
3. **`lib/features/sales/data/sales_repository.dart`**:
   - `watchByField` ya es genérico, no requiere cambios.
4. **Firestore**: si el campo no estaba indexado, Firestore te va a
   pedir un índice compuesto la primera vez. El log de la consola te
   da link directo para crearlo.

---

## 5. Agregar una métrica nueva al dashboard del admin

Caso: querés mostrar "ventas con pago mixto" como KPI separado.

1. **`lib/features/admin/data/metrics.dart`**:
   - Sumá un campo al class `SalesMetrics` (`final int mixedPaymentCount`).
   - Calculalo en `SalesMetrics.compute`.
   - Sumalo a `SalesMetrics.empty()`.
2. **`lib/features/admin/presentation/admin_metrics_screen.dart`**:
   - Sumá el KPI a la `KpiRow` correspondiente:
     ```dart
     KpiCard(
       label: 'Ventas con pago mixto',
       value: '${metrics.mixedPaymentCount}',
       icon: Icons.call_split_outlined,
     ),
     ```
3. **Si querés tap-to-expand a un breakdown**:
   - Creá `mixed_payments_breakdown_screen.dart` en `features/admin/presentation/`.
   - Agregá el `GoRoute` debajo del `ShellRoute` de admin.
   - Envolvé el KPI en un `InkWell` con `onTap: () => context.push('/admin/metrics/...')`.

---

## 6. Agregar un export xlsx nuevo

Caso: querés un reporte distinto (ej. ventas por cliente con totales).

Opción A — agregar columnas al export existente: editá
`xlsx_export_service.dart > exportSales`.

Opción B — export nuevo:

1. Sumá `static Future<void> exportXxxx(...)` en `XlsxExportService`.
2. Reusá `_stylizeHeader`, `_applyColumnWidths` para consistencia visual.
3. Llamá a `deliver.deliverFiles(...)` con el bytes resultante.
4. Conectalo desde donde corresponda en la UI (típicamente desde
   `admin_metrics_screen.dart` con un `IconButton` o `PopupMenuButton`).

---

## 7. Cambiar la jornada laboral default

Caso: la empresa cambia los horarios.

- **Si es un cambio del default que aplica a instalaciones nuevas:**
  - Editá `lib/features/hours/data/work_schedule_repository.dart` →
    `_defaultSchedule()`.
- **Si es un cambio para esta empresa específica:**
  - Login como admin → `/admin/settings/schedule` → cambiá los valores ahí.
  - Esto persiste en `settings/work_schedule` y el motor de horas lo lee.
- **Si lo que cambia es el horario de un grupo de trabajadores (turnos):**
  - No se toca código ni la jornada general. Login como `admin` o
    `hours` → `/hours/shifts` → crear/editar el turno y asignar
    trabajadores. Un cambio puntual de un día se hace desde el registro
    del trabajador ("Turno de este día").
  - El motor no sabe de turnos: `WorkShift.applyTo(jornadaGeneral)`
    devuelve un `WorkSchedule` y ese es el que recibe `HoursCalculator`.
    Cualquier pantalla nueva que calcule horas debe pasar por
    `resolveSchedule(base, shifts, entry.shiftId)` — nunca usar la
    jornada general directo.

---

## 8. Migrar el schema de una colección

Caso: cambiás cómo se guarda un campo y necesitás actualizar docs existentes.

**Riesgo**: este tipo de cambio es destructivo si se hace mal.
**Confirmá con el usuario antes** de correr cualquier migración.

Patrón seguro:

1. **Backwards-compat primero**: hacé que el modelo lea AMBAS formas
   (campo viejo y nuevo) con un getter de derivación. Deploy. Verificá.
2. **Migrar en cliente o con Cloud Function**: para volúmenes pequeños
   (<10K docs), un script que corre desde admin panel:
   ```dart
   // Pseudo
   final snap = await firestore.collection('sales').get();
   for (final doc in snap.docs) {
     final data = doc.data();
     if (data['campo_nuevo'] == null && data['campo_viejo'] != null) {
       await doc.reference.update({'campo_nuevo': transform(data['campo_viejo'])});
     }
   }
   ```
   Hacé batches de 400. Probá primero en una colección de staging.
3. **Eliminar el campo viejo**: solo después de verificar que toda la
   data está migrada. **No** lo borres del modelo Dart en el mismo
   deploy que la migración — esperá uno más para tener fallback.

---

## 9. Agregar un test (solo motores)

Solo para `core/utils/*` puro o motores como `hours_calculator.dart` y
`colombian_holidays.dart`.

```dart
// test/mi_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:ci_quality_group/features/hours/domain/hours_calculator.dart';

void main() {
  test('Un caso descriptivo', () {
    final result = HoursCalculator.compute(...);
    expect(result.ordinary, equals(Duration(hours: 8)));
  });
}
```

Correr con `flutter test`.

---

## 10. Workflow de release

Receta para liberar una versión nueva (APK + web):

1. **Cambios en código** → commit + push.
2. **Bumpear `pubspec.yaml`**: `version: X.Y.Z+N` (subí ambos).
3. **Actualizar `CHANGELOG.md`** agregando arriba un nuevo bloque
   `## [X.Y.Z+N] — YYYY-MM-DD` con secciones Agregado / Cambiado /
   Corregido / Eliminado según corresponda.
4. **Commit:**
   ```
   git add pubspec.yaml CHANGELOG.md
   git commit -m "Bump versión X.Y.Z+N + changelog"
   git push origin claude/check-system-status-FP9g9
   ```
5. **Tag opcional:**
   ```
   git tag -a vX.Y.Z -m "Release X.Y.Z+N — descripción corta"
   git push origin vX.Y.Z
   ```
6. **Build APK:**
   ```
   flutter build apk --release --split-per-abi
   ```
   El APK queda en `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk`.
7. **Distribuir APK** por WhatsApp/Drive al equipo. **Avisarles que no
   tienen que desinstalar** (mismo keystore).
8. **Deploy web** (si aplica):
   ```
   flutter build web --release --no-tree-shake-icons --no-wasm-dry-run
   firebase deploy --only hosting
   ```
9. **Verificar** en `https://quality-group-app.web.app` que el deploy
   levantó (hard refresh).

---

## 11. Eliminar un feature

Caso: hay que sacar algo (ej. el in-app updater que sacamos en 1.0.2).

1. **Identificar todos los archivos** del feature:
   ```bash
   find lib -path 'lib/features/<feature_name>*'
   ```
2. **Identificar referencias externas** al feature:
   ```bash
   grep -rn "FeatureName\|feature_provider\|FeatureScreen" lib/
   ```
3. **Remover referencias UNA POR UNA**:
   - Imports en otros archivos.
   - Rutas en `app_router.dart`.
   - Llamados en otras pantallas.
4. **Borrar el directorio del feature**.
5. **Quitar dependencias del `pubspec.yaml`** que solo usaba el feature.
6. **Quitar reglas de Firestore** específicas si las tenía
   (`firestore.rules`).
7. **`flutter clean && flutter pub get`** — limpia caché de plugins.
8. **`flutter analyze`** — debe pasar limpio.
9. **CHANGELOG.md**: documentalo en "Eliminado".

---

## 12. Debugging cuando algo se queda cargando

Ver `docs/debugging.md` → "App se queda en splash".

---

## 13. Cambiar permisos por estado de venta

Cada vez que sumes/quites un estado del workflow de `Sale` o cambies
quién puede tocar qué, hay cuatro lugares en sincronía:

1. **`Sale.SaleState`** (`lib/features/sales/domain/sale.dart`) — el
   enum. Si agregás un estado nuevo, sumalo y actualizá `isWorkflowFinal`
   si corresponde.
2. **`firestore.rules` → `match /sales/{sid}`** — el guard rail server-
   side. Mirá los helpers `isSales()/isCajero()/isAdmin()` y el check
   sobre `editableUntil` (la regla actual NO mira `state` para sales —
   el único gate de tiempo es la ventana fija de 24 h desde
   `createdAt`). Las rules son la última línea de defensa: aunque el
   cliente permita una acción, si la rule la rechaza el doc no se
   modifica.
3. **`CashierRepository`** (`lib/features/cashier/data/`) — todas las
   transiciones `state → state` viven acá en `runTransaction`. Cualquier
   chequeo en cliente sobre "qué estado puedo dejar" va en estos
   métodos (no en la UI), para que admin y cajero compartan la misma
   guarda.
4. **`SaleDetailScreen._canEdit`** y **`SaleFormScreen`** — controlan
   qué campos mostrar y permitir editar. Hoy el único gate de tiempo
   para sales es la ventana de 24 h desde `createdAt` (no se reinicia
   al editar, no depende del `state`). Estos chequeos son puramente
   cosméticos: la verdad la dicen rules + repo.

Después actualizá `docs/data-model.md` (tabla de `sales/{id}`) y dejá
una entrada en `CHANGELOG.md` describiendo el cambio de permisos.

---

## 14. Agregar un tipo nuevo de notificación

Las notifs in-app son auto-contenidas: cliente escribe, cliente lee.
Para sumar un evento nuevo (ej. "abono recibido" si decidimos avisar a
sales cuando cajero registra un pago):

1. **Modelo** — agregá un `case` al enum `NotificationType` en
   `lib/shared/models/app_notification.dart`. Definí su `icon` y
   `accentFor(scheme)` (usá íconos canónicos del font — ver CLAUDE.md
   regla 6).
2. **Emit** — en el repo que produce el evento, llamá
   `notificationsRepository.emitInTxn` **adentro de la misma
   `runTransaction`** del cambio:
   ```dart
   _notifications.emitInTxn(
     txn,
     type: NotificationType.miTipoNuevo,
     title: 'Algo pasó',
     body: '${sale.consecutive} — detalle',
     saleId: saleId,
     actorUid: actor.uid,
     actorName: actor.fullName,
     targetUids: [...],     // o
     targetRoles: const [AppRole.foo],
   );
   ```
   Importante: el emit debe ir **después** de todos los `txn.get(...)`
   del runTransaction — Firestore exige todos los reads antes de cualquier
   write y `emitInTxn` hace `txn.set`.
3. **UI (opcional)** — `NotificationsSheet._summaryTitle` y
   `_NotificationGroupTile._summaryBody` cubren el caso genérico. Si tu
   tipo necesita un texto agrupado especial (ej. "3 abonos recibidos"),
   sumá un branch al switch. Si no, no toques nada — el fallback cae a
   "$n notificaciones".
4. **Decidir target** — `targetUids` para personas concretas (ej. el
   creador de la venta) y `targetRoles` para todos los que ejerzan un
   rol (ej. cajero/admin para avisar a caja). Combinables.
5. **Reglas Firestore** — no hace falta tocar nada si el tipo respeta
   los campos estándar (`createdBy == request.auth.uid` + uids/roles
   válidos). Solo si introducís un schema distinto.
6. **Anti-spam** — pensá si el evento es realmente accionable o solo
   ruido. La regla actual: registerPayment / takeRequest / returnToSales
   / updates menores NO emiten notif. Mantener la lista corta.

`CHANGELOG.md` entry: "Agregado — notificación de X cuando Y".
