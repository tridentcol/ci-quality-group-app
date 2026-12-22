# Convenciones de código

Reglas que el proyecto sigue de forma consistente. Si rompés una sin
razón, el agente revisor te lo va a marcar.

## Lint y formato

- **`flutter analyze` debe pasar sin errores antes de cualquier commit.**
  Warnings tolerables si son falsos positivos justificados.
- **`analysis_options.yaml`** define el set de lints. Trailing commas
  obligatorias en cualquier bloque multi-línea.
- **No usar `dart format` global** sin pensarlo — el repo tiene
  decisiones de estilo manual (ej. closing brackets bien identados con
  trailing commas explícitas). Si formateás, hacelo archivo por archivo.

## Naming

- **Archivos**: `snake_case.dart`.
- **Clases**: `PascalCase`.
- **Providers**: `xxxProvider` (camelCase final con sufijo `Provider`).
- **Privados a un archivo**: prefijo `_`. Usalo sin culpa para widgets
  internos (`_TotalCard`, `_DropdownField`, etc.).
- **Const string `_defaultXxx`**: para defaults sentinela locales.

## Estructura de archivos

- Una clase pública por archivo (la principal). Clases privadas y
  widgets internos pueden compartir archivo si están acoplados.
- Imports ordenados por bloques con línea en blanco entre:
  1. `dart:` (si usás)
  2. `package:flutter/`
  3. Otros `package:`
  4. Imports relativos (`../../../core/...`)

## Comentarios — política clara

**Default: NO escribas comentarios.** Solo agregá uno cuando:

1. **El WHY no es obvio** del código. Ejemplo:
   ```dart
   // Reuso watchByDateRange con un rango "amplio" para no tener que
   // agregar otro método al repository — desde 2020 hasta mañana.
   return repo.watchByDateRange(DateTime(2020), ...);
   ```
2. **Un workaround para un bug específico**:
   ```dart
   // fl_chart respeta `interval` solo en line charts. En bar chart
   // los labels se solapan independiente del intervalo.
   ```
3. **Una invariante o constraint oculto**:
   ```dart
   // 'lamina_brands' es el listId histórico; el display name cambió
   // a "Tipos de materiales" pero no podemos renombrar el id sin
   // migrar producción.
   ```
4. **Una decisión que un futuro lector podría querer revertir**:
   ```dart
   // Persistence offline desactivada en web: IndexedDB falla en
   // incógnito y deja la app trabada en el splash.
   ```

**No escribas:**

- Descripciones de lo que el código hace (`// Set the username` antes
  de `_username = v;`). Eso es ruido.
- Referencias al issue o PR que motivó el cambio (`// fix #42`). Eso
  rota fuera del PR.
- Comentarios "TODO" salvo que sean accionables ya (ideal: ticket
  externo).

**Sí escribí docstrings `///`** para:

- Clases públicas (lo que hacen, no cómo).
- Métodos no triviales en repositorios y servicios.
- Providers complejos.

Ejemplo bueno:

```dart
/// Renombra el `value` de un item del catálogo Y propaga el cambio a
/// todas las ventas que referencian el value viejo.
///
/// Diferencia con `updateItem`:
///   - `updateItem` solo toca el documento del catálogo.
///   - `renameItem` también reescribe sales históricas para mantener
///     consistencia entre catálogo y ventas.
///
/// Devuelve cuántas ventas se actualizaron.
Future<int> renameItem({ ... }) async { ... }
```

## Listas, búsqueda y accesibilidad

Principio: **menos pantallas, una búsqueda que sirva para cualquier consulta y
accesibilidad completa.**

- **Una lista = una pantalla.** Lo reciente va arriba (orden descendente por
  fecha) y no hay secciones "recientes" ni pantallas aparte para consultar el
  historial. Para ver todo lo de un cliente se busca al cliente en la lista
  (si queda uno solo, arriba aparece su resumen).
- **Buscador común**: `SearchFilterHeader` (`shared/widgets/`) arriba de toda
  lista: campo de texto que filtra mientras se escribe, botón de filtros con
  contador, chips de filtros activos que se quitan con un toque, filtros
  rápidos visibles y una línea de resumen (cuántos y cuánto suman). Los
  filtros se modelan como una clase inmutable con `matches` (`SalesFilters`,
  `ExpenseFilters`, `MaterialFilters`) y la hoja de filtros usa
  `FilterSheetScaffold`. El texto libre exige que cada palabra aparezca, en
  cualquier orden, normalizado (`normalizeForMatch`).
- **Estado visible sin depender del color**: etiqueta de texto + ícono
  (p. ej. "Entrega pendiente"), y color ámbar (`AppColors.warning`) para lo
  pendiente y verde (`AppColors.success`) para lo cumplido.
- **Accesibilidad**: tarjetas de lista con un solo `Semantics` que anuncia el
  resumen completo (`excludeSemantics`), chips de filtro con etiqueta y conteo,
  títulos de sección con `Semantics(header: true)`, resúmenes de resultado con
  `liveRegion`, tooltips en todo botón de ícono y zonas táctiles de 48 px.

## Riverpod

- **No mezcles `ref.read` y `ref.watch` al voleo.** `watch` en build,
  `read` en callbacks/funciones imperativas (`onPressed`, etc.).
- **`ref.watch(authStateProvider)`** en todo StreamProvider que toca
  Firestore — fuerza rebind del listener al cambiar sesión.
- **`autoDispose`** por default. Solo no-autoDispose cuando explícitamente
  querés que sobreviva navegación.
- **`Provider.family`** para queries parametrizadas — siempre tipá el
  argumento con una clase `==`/`hashCode` (ej. `SalesDateRange`,
  `MasterListItemsQuery`). No uses tuples ni records — Riverpod requiere
  identidad de valor estable.

## Errores

- **`AsyncValue.when(loading:, error:, data:)`** en la UI — usá
  `AppErrorView` para el caso `error` y `SkeletonList` o
  `CircularProgressIndicator` para `loading`.
- **`friendlyError(e)`** en `core/utils/errors.dart` convierte excepciones
  de Firebase/Firestore a strings legibles en español. Usá siempre que
  vayas a mostrarle el error a un usuario.

## Validación

- En formularios, `Form` + `GlobalKey<FormState>` + `validator` de cada
  field. Patrón estándar en `sale_form_screen.dart`, `worker_form_screen.dart`.
- `AutovalidateMode.onUserInteraction` — feedback en vivo después del
  primer intento de submit.

## Estilo de UI

- **Material 3** (`useMaterial3: true` en `AppTheme`).
- **`FilledButton` / `FilledButton.icon`** para acción primaria.
- **`OutlinedButton.icon`** para acciones secundarias destructivas
  (anular, eliminar).
- **`TextButton`** para acciones de baja prioridad.
- **`Card`** para agrupar contenido relacionado.
- **`HeroBanner`** para el encabezado de cada home screen / detalle.
- **`KpiCard` + `KpiRow`** para métricas.
- **`RangeFilterBar`** para filtros de fecha en dashboards.
- **`SkeletonList`** para loading states de listas.
- **`EmptyState`** cuando no hay data.

## Iconografía

- **Material Icons outlined** por default (`Icons.x_outlined`). Algunos
  pocos están como filled cuando hace sentido visual (ej. `Icons.tag`,
  `Icons.warning`).
- **NUNCA `Icons.merge_type` ni `Icons.merge`** — tree-shake los come en
  web. Usá `Icons.call_merge`.
- Antes de agregar un icono nuevo, verificá que renderice en web
  release haciendo `flutter build web --release` y probando.

## Theming

- Usar siempre `Theme.of(context).colorScheme.primary` etc, no
  `AppColors.X` directo en widgets. La paleta solo se referencia
  directamente en `app_theme.dart` y en paletas de gráficos
  (`AppColors.chartPaletteFor(brightness)`).

## Formato de moneda y fechas

- **`formatCop(num)`** de `core/utils/money.dart` — siempre. Devuelve
  `$ 1.234.567` con punto como miles, sin decimales (es la convención COP).
- **`formatDate(DateTime)`** y **`formatDateTime`** de `core/utils/dates.dart`
  para fechas legibles.
- **`DateFormat('d MMM', 'es_CO')`** para fechas cortas en charts.

## Trabajo con Firestore

- **Lectura**: a través del repositorio de la feature. Devolvé streams
  o futures de modelos, no `QuerySnapshot` crudos.
- **Escritura**:
  - Documentos individuales: `doc.set(map)` / `doc.update(patch)`.
  - Lotes (renombre, fusión): `_firestore.batch()` con chunks de **≤400**
    (límite Firestore es 500, dejamos margen).
  - Contadores: `_firestore.runTransaction` — único caso donde una
    operación necesita atomicidad estricta. Ver `SalesRepository.createSale`.
- **Timestamps**: siempre usá `AppClock.now()` y
  `Timestamp.fromDate(AppClock.toInstant(date))`. Centraliza el clock
  para que tests puedan fakearlo (no lo hacen aún, pero la API existe).

## Reglas de Firestore

- Cualquier cambio que afecte permisos requiere actualizar
  `firestore.rules` Y deployarlo:
  ```
  firebase deploy --only firestore:rules
  ```
- **Patrón**: helpers `isSignedIn()`, `isAdmin()`, `isSales()`,
  `isHours()`, `isAuditor()`, `userDoc()`, `role()`, `isActive()`.
- Si agregás un rol nuevo, sumá el helper + actualizá cada `match`
  relevante. Ver `docs/workflows.md` → "Agregar un rol nuevo".

## Tests

- **Solo para motores puros** sin dependencias de Firebase/Flutter:
  - `test/colombian_holidays_test.dart`
  - `test/hours_calculator_test.dart`
- **No agregues tests de widgets ni de integración** salvo pedido
  explícito — el costo/beneficio no compensa para una app interna de
  este tamaño. Validación es manual.

## Performance

- **ListenableBuilder** para subscribirte a controllers sin re-buildear
  toda la pantalla. Patrón en `sale_form_screen.dart > _TotalCard` y
  `_MixedAmountsRow`.
- **`select`** en Riverpod cuando solo te importa una parte del state:
  ```dart
  ref.watch(currentProfileProvider.select((a) => a.valueOrNull?.role));
  ```
- **Evitá `setState` global** cuando podés escuchar un controller
  específico.

## Web-specific gotchas

- **No imports directos de `dart:io`** desde código compartido.
- **No paquetes que no tengan soporte web** (`open_filex`, `dio` con
  features nativas, etc.) sin gatear con conditional imports.
- **`persistenceEnabled: true` de Firestore solo en `!kIsWeb`**.
- **Tree-shake de iconos** en release rompe iconos referenciados
  indirectamente. Si usás un icono nuevo y no aparece en web, probá
  `--no-tree-shake-icons` o cambiá a un icono más común.

## Commits

- Mensaje en imperativo, una línea de título corta (~60 chars), cuerpo
  opcional explicando el WHY:
  ```
  Pago dividido: efectivo + transferencia con destino configurable

  Una venta ahora puede pagarse 100% efectivo, 100% transferencia, o
  parte de cada uno. Tres campos nuevos en el modelo Sale...
  ```
- Un commit = un cambio coherente. Si tocaste 3 cosas no relacionadas,
  3 commits.
- **No incluyas `Co-authored-by: Claude` ni mensajes de tooling** salvo
  pedido explícito.

## Hoy e historial en vistas separadas

Una pantalla no apila "lo de hoy" (o un resumen) con el historial (o la lista):
buscar algo del historial no debe obligar a ver y bajar lo de hoy. Se divide
con un `SegmentedButton` de dos opciones, con la misma pantalla y sin
navegar a otra:

- Cierre de caja (pestaña "Cierre" de Caja): **Hoy** (día en curso, automático) | **Historial** (días anteriores).
- Material del admin y Auditor: **Resumen** | **Movimientos** / **Ventas**.

Cada vista abre con lo esencial a la vista, sin scroll. Si la lista es
la protagonista, abre directo en el buscador (`SearchFilterHeader`).

## Navegación, acciones y accesibilidad (auditoría 2026-12)

- **Barra inferior de módulos** (`ModuleBottomBar`): en cada pantalla de módulo
  (Ventas, Caja, Horas, Material, Gastos) para quien tiene varios y no es admin.
  El admin usa su menú lateral; Caja y Gastos viven dentro de su shell
  (`/admin/cashier`, `/admin/expenses`).
- **Barra superior**: título + a lo sumo una o dos acciones del módulo +
  `AccountMenuButton` (cuenta, tema y cerrar sesión en un solo icono).
- **Acción frecuente a un toque**: en la lista, no solo en el detalle (Cobrar,
  Marcar entrada/salida). La acción principal de un detalle va arriba.
- **Formularios**: obligatorios marcados con `*` y la leyenda "* Obligatorio";
  total y botón de guardar fijos abajo (`bottomNavigationBar`); lo opcional
  plegado ("Más datos"); la foto obligatoria antes que lo opcional.
- **Ancho**: `CenteredContent` (760 formularios y detalles, 960 listas) para
  pantallas anchas.
- **Letra grande**: probar siempre al 150 %. Nada de dos campos lado a lado con
  etiquetas largas (usa `_TwoFields`-style: apilar con letra grande), pestañas
  desplazables y cabeceras en `Wrap`.
- **Zonas táctiles**: mínimo 48 dp (chips y botones). **Contraste** de texto
  pequeño ≥ 4,5:1: usa `onSurface` con alpha ≥ 0,7 para texto secundario.

- **Lo principal a la vista, lo acumulado aparte.** Una pantalla muestra lo
  que importa ahora (p. ej. lo cobrado hoy). Los totales grandes o históricos
  (deudas, acumulados) van en una pantalla propia con botón de regreso, abierta
  desde un botón claro; no como aviso pegado a la cifra principal.
- **Batería antes de entregar UI nueva** (regla 13 de `CLAUDE.md`): ancho 360,
  420, 760 y escritorio; que no se corte ni se solape nada; zonas táctiles ≥ 48 dp;
  contraste; navegación con teclado (Tab/Enter); nombres de lector de pantalla
  completos; y recorrer el flujo real con datos inventados en el emulador.
- **Pantalla ancha (≥ 900 px):** no dejar listas largas y angostas con vacío a los lados.
  Las listas de tarjetas usan `AdaptiveCardList` / `SliverAdaptiveCards`
  (`shared/widgets/adaptive_cards.dart`: 1 columna en celular, 2 o 3 según el ancho); los
  selectores de vista usan `ViewSwitcher` (ancho cómodo, a la izquierda); las pantallas con
  resumen + detalle se parten en dos columnas con `LayoutBuilder`. El contenido de listas se
  limita a 1280 px y los formularios y detalles a 760 px (línea de lectura).
- **Menús laterales y lectores de pantalla:** en un `Row` con un `Scaffold` hijo, el menú debe
  pintarse después del contenido (`Stack`); si no, el Scaffold bloquea sus nodos de
  accesibilidad. Los menús compactos solo con iconos llevan `Tooltip` con el nombre.
- **Letra grande (150 %):** una cabecera fija con filtros y totales no puede ocupar media
  pantalla: va dentro del scroll (`AdaptiveCardList(header: …)` o un `CustomScrollView`). Dos campos
  lado a lado usan `TwoFields`; los selectores de vista usan `ViewSwitcher`, que pasa a fichas
  cuando el texto es grande; las filas etiqueta/valor se apilan. Nada de texto fijo menor a 12 px.
- **Fechas y filtros (regla de producto):** toda pantalla con fechas abre en **hoy**. El rango va en
  `RangeFilterBar` (una fila, abre una hoja con atajos y botón de cerrar) o, en las listas con
  buscador, dentro de la hoja de filtros (`RangeSection`) con un chip visible cuando no es hoy.
  Nada de filtros rápidos (chips) bajo el buscador: viven en la hoja de filtros. Las hojas de filtros
  llevan botón de cerrar (`FilterSheetScaffold`).
