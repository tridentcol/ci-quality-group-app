# Changelog

Todos los cambios importantes de CI Quality Group quedan documentados aquí.

El formato sigue [Keep a Changelog](https://keepachangelog.com/es/1.1.0/) y el
versionado [SemVer](https://semver.org/spec/v2.0.0.html). El número entre `+`
es el `versionCode` de Android — cada release se sube en uno para que los
celulares acepten la actualización sobre la versión anterior.

## [1.19.0+37] — 2026-12-23

- **Remisiones para más usuarios:** pasa a ser un módulo con permisos (Usuarios → Remisiones: sin acceso, ver u operar). Quien opera genera remisiones, descarga el PDF y las edita durante 24 h; quien solo ve, las consulta. Borrar sigue siendo del administrador. Aparece en el menú y en la barra de módulos. Reglas de Firestore ajustadas (hay que desplegar `firestore:rules`).

## [1.18.1+36] — 2026-12-23

- **Material nuevo sin duplicados:** al escribir un material o un cliente nuevo y confirmar con el teclado, ya no se guarda dos veces en la lista.
- **Material nuevo, más claro:** el campo Material de la venta y de las salidas/ingresos de material dice "Si no está en la lista, escríbelo y queda agregado" (solo si la lista deja escribir). Así cada quien puede agregar un material sencillo sin pedirlo.

## [1.18.0+35] — 2026-12-23

- **Entregas pendientes (en bodega):** una salida de material se puede dejar **pendiente de entrega**: en "Registrar salida" se elige "Queda en bodega" (la foto es opcional por ahora). Cuando el material sale, se abre la salida, se toca "Marcar como entregada" y se pone la fecha de entrega y la foto. Mientras está pendiente no suma en los totales de material ni en el informe del día; al entregarla cuenta ese día y avisa a gerencia. Cualquiera que opere material puede entregarla, aunque pasen días. Reglas de Firestore ajustadas (hay que desplegar `firestore:rules`).
- **Aviso de pendientes:** arriba de la lista de Material y de Ventas aparece "N salidas / ventas pendientes de entrega"; un toque las muestra todas, sin importar la fecha. En Material hay además el filtro "Pendientes de entrega".
- **Ventas:** la entrega pendiente ahora dice "en bodega" en la tarjeta, el detalle y el formulario ("Queda en bodega" / "Entregada"), con una explicación de qué hacer cuando el material salga. Los textos de "pendiente" tienen más contraste.

## [1.17.0+34] — 2026-12-23

- **Remisiones (solo admin):** módulo nuevo en el menú del administrador para generar la remisión de transporte que lleva el conductor, con el mismo formato que usan en papel (CI Quality Group SAS, NIT 901.361.037-9). Pide fecha, cliente (nombre, NIT, DV, dirección y ciudad de destino), ciudad de origen, tipo de vehículo, hasta 12 renglones de mercancía (descripción, pacas, unidad, peso vacío y lleno, con el neto y el total calculados), conductor (nombre, cédula, teléfono) y placa. Tiene consecutivo propio desde 001 y se descarga o se comparte como PDF en hoja carta, con cuadros en blanco para firmar. Quedan guardadas con buscador y filtro por fechas, y se pueden editar o borrar. Recuerda ciudad de origen, clientes, conductores y descripciones ya usados y los sugiere al escribir. Es independiente de ventas e inventario. Reglas de Firestore: nueva colección `remissions` (hay que desplegar `firestore:rules`).

## [1.16.1+33] — 2026-12-22

- **Gastos y pagos:** "De dónde sale la plata" ahora es obligatorio, para la trazabilidad; la nota sigue siendo opcional.

## [1.16.0+32] — 2026-12-22

### Cierre de caja automático
- **Sin abrir ni cerrar la caja:** cada día es un informe que se arma solo con lo cobrado, gastado y pagado ese día (hora de Colombia). A la medianoche empieza otro día en cero, así que un cierre olvidado ya no arrastra el día anterior a "Hoy".
- **Hoy siempre es el día en curso:** muestra lo registrado hasta este momento y se actualiza con cada venta, gasto o pago. Se puede consultar el informe y descargarlo en PDF a cualquier hora.
- **Contar la caja es opcional:** botón "Contar la caja" (cualquier hora, también de días anteriores desde su informe). Guarda efectivo contado, diferencia, razón y retiro. La base de cada día es cero.
- **Historial por días:** cada día anterior con movimiento aparece con lo cobrado y las salidas, y queda "Sin conteo de caja" (pendiente) si nadie contó. Filtros: Todos, Sin conteo, Con diferencias, Cuadran. Los cierres antiguos siguen visibles.
- Reglas de Firestore: nueva colección `cash_days` (hay que desplegar `firestore:rules`).

### Corregir la caja de días anteriores (solo admin)
- **Corregir la caja de este día:** desde el informe de un día (hasta 3 días después) el admin ve ventas, abonos, gastos y material de ese día, abre o edita cada uno con sus pantallas y agrega lo que faltó (ventas, abonos, gastos, pagos, material, entregas) con los mismos formularios, ya fechados en ese día. Pasados 3 días la caja queda cerrada y los selectores de fecha ya no ofrecen días más antiguos.
- **Fotos:** siguen obligatorias el mismo día; en cargas tardías (día anterior) son opcionales.
- **Gastos:** el descriptivo pasa a ser "Motivo: en qué se gasta", "Quién pagó" pasa a "Quién lo hizo" (lista maestra, ahora con Anyely) y se agrega "De dónde sale la plata" (texto libre). El informe y su PDF muestran motivo, quién lo hizo, de dónde salió la plata, categoría y quién lo registró.

## [1.15.0+31] — 2026-12-21

### Utilidad más simple
- **Cálculo general:** utilidad = ventas − compras de material − gastos − pagos − pérdidas de cartera. Ya no se asocia un costo a cada venta o material, así que desaparecen "sin costo cargado", el porcentaje de cobertura y las vistas por material, cliente, venta y existencias.
- **Abre en este mes:** es la única pantalla que no abre en hoy.

## [1.14.0+30] — 2026-12-21

### Filtros más simples: todo arranca en hoy
- **Fechas:** Métricas, Ventas, Gastos y Pagos, Material y Utilidad abren filtrados por hoy. El rango (semana, mes, 30 días o fechas a mano) está en un botón compacto de una sola fila o dentro de los filtros, en vez de ocupar varios renglones.
- **Sin filtros rápidos:** se quitaron "Todas, Pendientes, Entregadas, En caja" (Ventas), "Todos, Ingresos, Salidas" (Material) y "Sin foto" (Gastos). Todo eso está en el botón de filtros junto al buscador, que ahora tiene botón para cerrar.
- **Métricas:** Gastos y Pagos ya son dos cifras más junto a las de arriba (cobrado, por cobrar, pérdidas…), no una tarjeta aparte.
- **Material:** "Entró" y "Salió" son ahora el selector (la elegida se resalta), sin segundo interruptor igual al primero; cada unidad va en su propia línea en vez de encogerse.
- **Utilidad:** si no hay costos cargados dice "Sin calcular" en lugar de un negativo engañoso, y separa las ventas con costo de las que no lo tienen.
- **Caja:** las fotos de la venta se ven también en el detalle de cobro; se quitaron los contadores de las pestañas.

## [1.13.0+29] — 2026-12-21

### Pulido de diseño en celular (tanda 1)
- **Deudas:** tarjeta arriba con el total por cobrar y lo vencido.
- **Tarjeta de venta:** el saldo es lo principal (grande), con Cobrar al lado; Total y Pagado en una línea debajo.
- **Más compacto:** cabeceras de totales más bajas y filtros de fecha en una sola fila (Hoy, Semana, Mes, 30 días).
- **Buscador de Caja:** a todo el ancho en celular; el rango de fechas pasa a un icono.
- **Legibilidad:** textos de apoyo y etiquetas de la barra inferior más grandes.

### Letra grande y detalles (tanda 3)
- **Letra al 150 %:** se probó pantalla por pantalla. Los contadores de Horas bajan de renglón en vez de cortarse, el selector de forma de pago (Efectivo, Transferencia, Mixto) pasa a fichas legibles, y los campos Cantidad / Unidad y Efectivo / Transferencia se apilan.
- **Listas con cabecera que se desplaza:** Gastos y Pagos, y la pestaña Deudas, ya no dejan media pantalla fija con filtros y totales: la cabecera sube junto con la lista.
- **Tarjetas:** los nombres largos ocupan hasta dos renglones; en Ventas, el total ya no parte "60.000 $" en dos líneas.
- **Detalle de venta y de proceso de caja:** con letra grande las etiquetas (p. ej. "Comisionista") se apilan sobre el dato en lugar de partirse.
- **Etiquetas de estado:** texto de 12 px (antes 10) y más claro en modo oscuro.

### Pantalla ancha (tanda 2)
- **Listas en columnas:** Caja, Ventas, Gastos, Material, Horas, Usuarios, Trabajadores y Listas maestras reparten las tarjetas en 2 o 3 columnas según el ancho.
- **Cierre de caja:** "Hoy" con lo de hoy a un lado y las acciones al otro; el detalle del cierre con el resumen fijo a un lado y las secciones al otro; el acumulado con el resumen y la lista de deudas lado a lado.
- **Alineación:** buscador, pestañas y selectores (Hoy | Historial, Gastos | Pagos, Resumen | Movimientos…) alineados con el contenido y con ancho cómodo en vez de estirarse.
- **Administración:** Configuración en dos columnas y Material con "Por proveedor" y "Por material" lado a lado.
- **Menú lateral accesible:** el menú del administrador no aparecía para el lector de pantalla ni el teclado; ahora sí, con el elemento activo marcado y nombres también cuando está compacto.
- **Pagos separados en Utilidad y Métricas:** Utilidad muestra "Gastos de bodega" y "Pagos" por separado, y Métricas "Gastos y pagos del rango" con cada total. Se quitó el "-0 $".
- **Zonas táctiles:** el menú lateral (Tema, Cerrar sesión) pasa a 48 px; los renglones en cero de Horas se leen mejor.

## [1.12.0+28] — 2026-12-21

### Pagos, cierre más claro y acumulado aparte
- **Pagos:** nueva pestaña dentro de Gastos (Gastos | Pagos) con los mismos campos que un gasto de bodega, para llevar esas salidas de plata por separado.
- **Cierre de caja:** el informe y el detalle separan Gastos y Pagos, y el resultado del día resta ambos. La tarjeta de la caja abierta muestra solo lo de hoy: lo cobrado de las ventas del día y los gastos y pagos de hoy.
- **Acumulado y deudas:** el botón "Ver acumulado y deudas" abre una pantalla aparte (con botón de regreso) con el total por cobrar, la lista de deudas con buscador y de qué se compone lo que debe haber en la caja (base, cobrado hoy y abonos de deudas o días anteriores). Ya no sale ese número grande junto al cierre del día.

## [1.11.0+27] — 2026-12-19

### Mejoras de navegación y accesibilidad (auditoría de UX)
- **Barra inferior de módulos** (Ventas, Caja, Horas, Material, Gastos) para quien tiene varios; ya no hay que volver al menú de módulos para cambiar.
- **Barras superiores más limpias:** Tema y Cerrar sesión pasan a un solo menú de cuenta; los títulos ya no se cortan.
- **Acciones a un toque:** botón **Cobrar** en cada tarjeta de Caja; **Marcar entrada / salida** directo en la lista de Horas; la tarjeta de entrega va arriba en el detalle de la venta.
- **Administrador:** Caja y Gastos viven dentro del menú lateral (sin la flecha "volver al panel").
- **Letra grande:** pestañas de Caja que se desplazan en vez de montarse, fechas y chips que ya no se cortan, cantidad y valor unitario apilados.
- **Zonas táctiles de 48 dp** en los chips de rango y mejor contraste en etiquetas y textos de ayuda.
- **Formularios:** obligatorios marcados con *; el total y el botón de guardar quedan fijos abajo; en el ingreso de material la foto obligatoria va arriba y lo opcional plegado en "Más datos".
- **Web ancha:** formularios, detalles y listas con ancho máximo centrado.
- El cobro muestra lo que falta por cobrar (sin repetir el total) y las tarjetas de Caja solo muestran el estado de pago desde que se procesan.

### Cierre de caja y hora de la venta

#### Agregado
- **Cierre de caja con detalle.** Cada cierre del historial abre su detalle: resultado del día (vendido − gastos − compras de material), ventas con pago, dinero de ventas de otros días (abono de venta anterior / abono de deuda) en un bloque aparte, cuadre, gastos, material y la actividad completa con quién y a qué hora.
- **Informe en PDF detallado** (varias páginas) con esas mismas secciones; se descarga desde el detalle o el historial.
- **Historial de cierres con buscador y filtros** (fecha, persona, nota, cuadre y rango de fechas).
- **Hora de la venta** bajo la fecha en las listas de ventas y de caja, tomada al registrarla en horario de Colombia.

#### Cambiado
- En el cierre solo cuentan las ventas del día con pago total o parcial; las sin pago se informan aparte.
- **El cierre de caja ahora es una pestaña de la propia pantalla de Caja** ("Cierre"), ya no está en Configuración.
- **El informe del cierre ya no se envía por correo**: solo se descarga (desde el detalle o el historial). Se quitaron la pantalla "Resumen del cierre" de Configuración y el registro de envío.
- **Hoy e historial en vistas separadas.** El cierre de caja se divide en "Hoy" (estado de la caja y acción, sin scroll) e "Historial" (abre directo en el buscador). Lo mismo en Material del admin ("Resumen" | "Movimientos") y en el panel del auditor ("Resumen" | "Ventas").
- Detalle del cierre más simple: resultado y dinero recibido (hoy vs. otros días) arriba, y el resto en secciones plegables con su total.

## [1.10.1+26] — 2026-12-15

### Corregido
- Costo de compra del ingreso: cuando lo anotaba bodega (sin ser admin) no se guardaba porque la app intentaba leer primero un dato que las reglas no le permiten. Ahora se escribe directo.
- Los formularios (inicio de sesión, gasto, usuario, trabajador) ya no muestran errores en rojo antes de salir del campo.

## [1.10.0+25] — 2026-12-15

### Agregado
- **Teléfono del cliente** en la venta; se guarda y se autocompleta con el
  de su última venta, igual que la cédula. Aparece en el detalle, en caja y
  en el Excel (columna nueva al final).
- **Estado de entrega** de cada venta: Pendiente o Entregada. Al marcarla
  entregada se toma la foto, la fecha y hora se llenan con el momento y se
  pueden corregir (por si se carga después). Se puede hacer al crear la venta
  o luego desde su detalle, sin límite de 24 h.
- **Control de material sincronizado con ventas**: al entregar una venta se
  genera sola la salida de material de cada ítem; si se edita la venta o su
  entrega, la salida se actualiza; si se desmarca o se anula la venta, se
  borra. Las salidas de una venta indican de qué venta vienen.
- **Costo de compra** en los ingresos de material (opcional al registrar;
  solo la gerencia lo ve).
- **Utilidad** (administrador): ventas procesadas − costo de lo vendido
  (costo promedio de lo que ha entrado) − gastos − pérdidas, por material,
  por cliente y por venta, más las existencias de cada material. Avisa qué
  parte de las ventas no tiene costo cargado y permite cargarlo rápido.

### Cambiado
- **Caja en una sola pantalla**: se eliminó el paso de "iniciar proceso". Desde
  la venta se cobra (o se procesa sin cobrar) y el primer abono la procesa
  automáticamente; el historial de abonos, el plazo y la pérdida están en la
  misma pantalla.
  Nuevo botón "Cobrar saldo completo" para no teclear el monto.
- **Búsqueda y filtros en las listas** de ventas, gastos y material: se
  escribe lo que se busca y se afina con filtros (estado, entrega, cobro,
  cliente, material, fechas, valor, orden…), con chips de lo aplicado y un
  resumen de cuántos resultados hay y cuánto suman. Al buscar a un cliente
  aparece su resumen e historial completo. Lo más reciente siempre va arriba.
- Estado de entrega visible en cada venta con etiqueta de texto, y mejoras de
  accesibilidad (lectura de tarjetas, filtros y fotos con lector de pantalla).

## [1.10.1+26] — 2026-12-15

## [1.9.1+24] — 2026-11-19

### Corregido
- **Caja en web: error ilegible al mover una solicitud.** Al tocar
  *Iniciar proceso*, *Procesar*, *Devolver* o *Cancelar* desde el
  navegador, cualquier falla salía como "Dart exception thrown from
  converted Future…". Ahora se muestra el motivo real en español (por
  ejemplo, que la solicitud ya no está pendiente).
- **Doble toque en las acciones de caja.** Los botones se desactivan
  mientras la acción está en curso; antes un doble toque lanzaba la
  operación dos veces y la segunda fallaba.
- **Caja en modo *Ver*.** Quien solo tiene permiso de ver en caja ya no ve
  botones de acción que las reglas le iban a rechazar.

## [1.9.0+23] — 2026-11-14

### Agregado
- **Permisos por módulo.** Un usuario puede tener acceso a varios módulos
  (ventas, caja, cierre de caja, gastos, horas y turnos, material,
  auditoría), cada uno en nivel *Ver* u *Operar*. El administrador los
  asigna desde Usuarios con una matriz y plantillas (Ventas, Horas y
  material, Caja, Auditor) que se pueden ajustar módulo por módulo. Quien
  tiene más de un módulo entra por un menú de **Inicio** y tiene un botón
  para volver a él desde cada módulo.
- **Fotos en las ventas.** Cada venta admite hasta 5 fotos opcionales
  (cámara o galería), que se pueden agregar o quitar mientras la venta es
  editable (24 h). Se ven en el detalle con visor y zoom, y las tarjetas de
  ventas y de caja muestran cuántas tiene.
- **Resumen del día en PDF.** Al cerrar la caja, la app arma un PDF de una
  página con lo vendido, a quién se le entregó el dinero (por quien lo
  recibió y por banco), el cuadre de caja, los gastos y los ingresos y
  salidas de material, y lo envía por correo. Los destinatarios los
  configura el administrador en Configuración › Resumen del cierre
  (no se envía nada hasta guardar). Cada cierre en "Cierres recientes" muestra si el resumen se
  envió y permite **descargar el PDF** o **reenviarlo**.
- El cajero (y cualquier usuario con el módulo de cierre) puede abrir y
  cerrar la caja desde su propia pantalla (`/cashier/cierre`).

### Cambiado
- Los usuarios existentes **no cambian de comportamiento**: sin permisos
  guardados heredan los de su rol de siempre, tanto en la app como en las
  reglas de seguridad.
- Quien opera el cierre de caja ahora también puede **leer** los
  movimientos de material (los necesita el resumen). Los cajeros de
  siempre lo reciben automáticamente.
- Los avisos (campanita) llegan por cada módulo que el usuario opera, no
  solo por un rol.
- Para demos y pruebas, la app puede conectarse a los emuladores de
  Firebase con `--dart-define=USE_EMULATOR=true` (apagado por defecto).

## [1.8.0+22] — 2026-11-05

### Agregado
- **Gastos de bodega** (`/expenses`). Admin, cajero y encargado de horas
  pueden registrar gastos del día (por ejemplo, un arreglo de llantas)
  con descripción, valor, categoría, quién puso la plata y una foto
  opcional de la factura o soporte. Se puede editar el propio gasto
  durante 24 horas; el administrador edita y borra cualquiera.
- Acceso desde el menú lateral del admin ("Gastos") y desde el ícono de
  recibo en la barra de Horas y de Caja.
- El administrador puede exportar los gastos del rango a Excel, con fila
  de total.
- Métricas del admin: tarjeta "Gastos del rango" con total y cantidad,
  que abre la lista de gastos.
- Dos listas maestras nuevas: "Categorías de gastos" y "Quién pagó
  gastos".

## [1.7.0+21] — 2026-10-02

### Agregado
- **Turnos configurables** (`/hours/shifts`). El administrador y el
  encargado de horas pueden crear turnos (ej. mañana 6:00–1:00, tarde
  1:00–7:00), definir almuerzo y horario propio de sábado o
  domingo/festivo, y asignar trabajadores a cada uno, sin depender de
  una actualización de la app. Las horas ordinarias de cada trabajador
  se calculan con su turno; lo trabajado fuera cuenta como extra.
- Cambio de turno por día: desde el registro del trabajador se puede
  elegir otro turno solo para esa fecha (alguien que cubre el otro
  turno) y el desglose se recalcula.
- La entrada manual del admin permite elegir el turno y propone el
  horario del turno del trabajador.
- Dos categorías nuevas de horas: **ordinaria nocturna** y **dominical
  nocturna ordinaria**, para turnos cuya jornada pasa a la franja
  nocturna (después de las 7:00 PM). Antes esa hora se habría contado
  como ordinaria simple.
- Export de horas a Excel: columnas "Hora ordinaria nocturna", "Hora
  dominical nocturna ord." y "Turno", agregadas **al final** para no
  correr las columnas existentes.

### Cambiado
- El rol "Control de horas" ahora se llama **"Horas y material"**: ya
  podía registrar ingresos y salidas de material, y el nombre no lo
  reflejaba.
- Los trabajadores sin turno siguen usando la jornada general de
  siempre; nada cambia hasta que se cree y asigne un turno.

## [1.6.2+20] — 2026-08-17

### Corregido
- En desktop web, la foto del detalle de un movimiento (`/material/:id`)
  se veía gigante porque el `Row` con `Expanded` + `AspectRatio` crecía
  con el ancho de la ventana. El contenido del detalle ahora va dentro
  de un `ConstrainedBox` de 640px centrado, igual que un form/detail
  típico.
- Correo de notificación de material confirmado funcionando en
  producción: el intento real del usuario había caído con
  `PERMISSION_DENIED` porque el permiso IAM otorgado a la extensión
  (`roles/datastore.user` sobre `ext-firestore-send-email@...`) aún no
  había propagado. Se verificó con un envío de prueba real
  (`delivery.state: SUCCESS` en Firestore + log de Cloud Run
  confirmando la entrega SMTP) y se limpió el doc de `mail/` huérfano
  que quedó del intento fallido.

### Cambiado
- Dashboard de admin (`/admin/material`) reorganizado: arriba un
  comparativo siempre visible "Entró vs. Salió" (tap en cualquiera
  cambia la vista de abajo), y un `SegmentedButton` — mismo patrón que
  `AdminMetricsScreen` para Ventas/Horas — para ver el detalle
  (desglose por empresa, por material, feed de movimientos) de
  ingresos o salidas de a uno, en vez de los dos bloques completos
  apilados verticalmente.
- `MaterialMetrics` ahora acumula cantidad por unidad
  (`quantityByUnit`) en vez de un solo número con una "unidad común"
  global. Antes, si algún movimiento del rango tenía una unidad
  distinta al resto, el dashboard entero perdía el sufijo de unidad
  (o peor: el total, el desglose por empresa y por material sumaban
  cantidades de unidades distintas como si fueran una sola). Hoy solo
  existe una unidad ("Kilogramos"), así que no era visible en
  producción, pero quedaba mal si el admin agrega otra. Cada unidad
  ahora se acumula y se muestra por separado (ej. "100 kg + 5
  unidades").

## [1.6.1+19] — 2026-08-17

Serie de correcciones sobre el control de material (1.6.0+18) después
de probarlo con datos y usuarios reales. Bump de versionCode porque
en la sesión anterior se distribuyeron varios APK de prueba bajo el
mismo +18 — no volver a hacer eso, Android rechaza instalar un
versionCode igual o menor al ya instalado.

### Corregido
- Cámara/galería no abrían nada en Web (`MissingPluginException` por
  falta de `flutter clean` tras agregar `image_picker`/`firebase_storage`).
- Subida de fotos tiraba `[firebase_storage/unauthorized]` (`storage.rules`
  dependía de una función cross-service a Firestore que no funciona en
  runtime para este proyecto).
- Las fotos no cargaban en el detalle / el visor a pantalla completa se
  quedaba cargando para siempre (faltaba configurar CORS en el bucket
  de Storage — no es parte de ningún `firebase deploy`).
- Compresión de fotos más agresiva (1600px/q70 → 1280px/q60).

### Agregado
- Dashboard de admin (`/admin/material`) ahora también lista los
  movimientos individuales con su foto, no solo los totales agregados
  por empresa/material — admin puede entrar al detalle de cualquier
  ingreso/salida igual que hours, con la ventaja de que puede
  editarlo/borrarlo sin límite de 24h. La card se extrajo a un widget
  compartido (`MaterialEntryCard`) para que `/material` (hours) y
  `/admin/material` se vean idénticos.

## [1.6.0+18] — 2026-08-16

### Agregado
- **Control de ingreso y salida de material.** Nuevo módulo,
  totalmente independiente de `sales` (decisión explícita de Carlos),
  para registrar cada movimiento físico de bodega: foto del
  material/vagón (obligatoria), foto de procedencia/destino (opcional),
  material y cantidad (reusa las listas maestras de ventas), y la
  empresa contraparte — proveedor en ingreso (lista maestra nueva
  `Proveedores de material`) o cliente en salida (reusa la lista
  "Clientes" que ya usa Ventas, para no duplicar el catálogo). Cada
  movimiento genera un consecutivo atómico propio (`ING-XXX` o
  `SAL-XXX`). Lo maneja el mismo rol `hours` (control de horas) — gana
  una pantalla nueva `/material` con acceso directo desde `/hours` —
  más admin, que además tiene un dashboard (`/admin/material`) con
  ingresos y salidas por separado: totales del rango y desglose por
  empresa y por material en cada uno. Cada movimiento nuevo dispara una
  notificación in-app (campanita) al rol admin y, si hay destinatarios
  configurados en `Configuración → Notificaciones de material`, un
  correo con el resumen y las fotos vía la extensión de Firebase
  `firestore-send-email` (no requiere Cloud Functions propias).
  Primera vez que la app sube archivos: se habilitó Cloud Storage for
  Firebase (`storage.rules` nuevo) y se sumaron los paquetes
  `image_picker` + `firebase_storage`. Admin puede editar o borrar
  cualquier movimiento sin límite de tiempo (hours solo el suyo, dentro
  de 24h); borrar limpia también las fotos en Storage. Las reglas de
  Firestore/Storage validan que las fotos sean URLs reales de Storage,
  bloquean cambiar `type`/`consecutive` después de creado, y el correo
  a gerencia solo puede mandarse a los destinatarios configurados (no a
  direcciones arbitrarias).

(Los bugs encontrados al probar esto con datos reales — cámara/Web,
Storage, CORS — están en la entrada 1.6.1+19 de arriba.)

## [1.5.0+17] — 2026-07-26

### Agregado
- **Comisionistas: campo en la venta + análisis "quién vende más".** La
  venta tiene un campo opcional de comisionista, elegible de una lista
  maestra `Comisionistas` que solo el admin gestiona (estricta, sin
  captura libre, para que el conteo no se ensucie con variantes del mismo
  nombre). Una venta sin comisionista cuenta como venta directa de
  **bodega**. En el panel admin aparece una nueva sección "Por
  comisionista" (card en el dashboard + pantalla de detalle con KPIs,
  ranking y filtro de rango) que muestra cuánto vende cada comisionista y
  cuánto es venta directa de bodega, para comparar y poder manejar precios
  diferenciados. El campo se refleja en el detalle de la venta y en el
  export a Excel. Renombrar un comisionista en la lista maestra propaga a
  sus ventas históricas. Retrocompatible: las ventas anteriores quedan sin
  comisionista (bodega), sin migración.

## [1.4.1+16] — 2026-07-12

### Agregado
- **Autocompletado de la cédula al elegir un cliente conocido.** En el
  formulario de venta, al seleccionar (o escribir) un cliente que ya
  tiene ventas registradas, el número de documento se rellena solo con
  el de su venta más reciente. Funciona de forma retroactiva: la primera
  vez que se le carga la cédula a un cliente ya existente, queda
  disponible para autocompletarse en las siguientes ventas. El
  autocompletado es "sticky": si el usuario escribió el documento a
  mano, no se sobrescribe al cambiar de cliente; solo se reemplaza el
  valor que la app había autocompletado. El match del cliente tolera
  diferencias de mayúsculas/acentos/espacios en nombres históricos
  (mismo criterio con que se deduplican clientes). No requiere cambios
  de schema ni de reglas — la cédula se deriva del historial de ventas
  (`Sale.documentNumber`).

## [1.4.0+14] — 2026-05-25

### Agregado
- **Modo "delegación caja" — excepción on-demand para que sales cobre.**
  El admin puede activar un toggle en `Configuración → Delegación caja`
  con duración opcional (preset 2h/hoy hasta 18:00/sin vencimiento o
  programación personalizada con date+time picker). Mientras esté
  vigente, un banner naranja persistente arriba del Navigator avisa a
  todos los roles autenticados, y el form de venta del rol `sales`
  muestra una sección extra para registrar el pago (efectivo /
  transferencia / mixto + destino + "quién recibe") en el mismo
  submit. Si sales llena los campos, el repo crea venta + payment en
  una sola `runTransaction` con el payment marcado
  `createdViaDelegation: true` y los agregados financieros
  (`paidAmount`, `outstandingBalance`, `financialStatus`) ya cuadrados.
  Si los deja vacíos, la venta se crea como una solicitud normal sin
  payment y caja la cobra después como siempre. El history de
  activaciones/desactivaciones queda persistido como subcolección
  append-only visible en la misma pantalla del admin.
- **Caja "verifica" en vez de "procesar" cuando la venta llegó
  pre-cobrada por sales.** El detalle del cajero detecta esa
  combinación (`isDelegationPrepaid`) y reetiqueta los botones:
  *Iniciar proceso* → *Verificar pago*, *Procesar* → *Confirmar
  recibido*, *Devolver* → *Reportar discrepancia* (con motivo
  obligatorio). Una card naranja *"Pago a verificar"* muestra el
  monto, método, desglose mixto, destino de transferencia, "quién
  recibe" y "Sales · nombre" del payment para que el cajero
  confirme que el dinero efectivamente entró antes de finalizar;
  después del cierre la misma card queda como *"Pago recibido
  (delegación)"* en gris para preservar la trazabilidad.
- **Trazabilidad visual en cards y listas.** Las cards del cajero
  llevan un chip naranja *"Bajo delegación · Pagado [parcial]"* en
  la tab Pendientes; las cards de sales un badge *"Con abono"*
  cuando la venta nació con pago de delegación. El timeline de
  abonos marca cada payment de delegación con el mismo chip y
  prefija el actor con *"Sales · "* para distinguirlo del flujo
  normal del cajero.
- **KPI "Delegación caja" en el dashboard del admin con drill-down.**
  Aparece solo cuando hubo pagos de delegación en el rango — naranja,
  con count + monto cobrado, tap para abrir `/admin/delegation/payments`
  con la lista filtrada (rango configurable) y link al detalle de
  cada venta.
- **Tres notificaciones nuevas:** `delegation_activated`,
  `delegation_deactivated`, `payment_delegation_recorded`. Las dos
  primeras se emiten al rol `cajero` + `admin` cuando el admin
  cambia el toggle. La tercera se emite cuando sales registra un
  pago de delegación.
- **Recibo de pago bajo delegación en el detalle de sales.** El
  vendedor que pre-cobró ahora ve su propio cobro en
  `SaleDetailScreen` con monto, método, payer y timestamp — antes
  solo podía verlo abriendo la pantalla de pagos del cajero (donde
  tampoco tenía permisos de lectura).

### Cambiado
- **Rules de Firestore:** sales ahora puede leer payments con
  `registeredBy == auth.uid` (necesario para que el detalle muestre
  su propio cobro de delegación). El history de delegación exige
  `keys().hasAll(['action','actorUid','actorName','at'])` como
  defensa contra entries malformadas vía API directa.
- **Métrica admin "Pendientes en caja"** ahora suma
  `outstandingBalance` en vez de `totalValue` para no double-counter
  el dinero ya cobrado vía delegación (antes una venta pre-cobrada
  parcial inflaba el KPI con el doble de plata).
- **Export xlsx de ventas:** ahora hidrata las columnas *Método*,
  *Efectivo*, *Transferencia*, *Destino transferencia* y *Quién
  recibe* desde la subcolección de payments cuando
  `Sale.paymentMethod` viene vacío (caso del flujo nuevo y
  delegación). Antes esas ventas exportaban esas columnas en blanco
  a pesar de tener dinero cobrado.
- **`DetailsCard` del cajero:** la fila "Quién recibe" ahora cae al
  payer del payment más reciente cuando `Sale.payerName` está vacío,
  y se oculta si tampoco hay payments — antes mostraba la fila
  siempre con valor en blanco para ventas del flujo nuevo.
- **Notif de `voidPayment`:** si el payment anulado era de
  delegación, también se notifica al rol cajero para que el cierre
  de caja refleje el cambio.
- **Notif de `cancelRequest`:** si la venta cancelada tiene
  `paidAmount > 0`, el body incluye el monto a verificar para
  devolución.

### Corregido
- **`SalesDelegationRepository.deactivate`** ya no falla con error
  opaco de servidor cuando el singleton `settings/sales_delegation`
  no existe todavía — devuelve `StateError` claro para que
  `friendlyError` muestre un mensaje útil.

## [1.3.0+13] — 2026-05-15

### Agregado
- **Múltiples materiales por venta.** El formulario de venta soporta
  uno o varios items de material por solicitud. El primer material es
  obligatorio; los adicionales se agregan con el botón "Agregar otro
  material" y se pueden quitar individualmente. Cada item lleva su
  propia cantidad, valor unitario, unidad y subtotal. El total de la
  venta es la suma de los subtotales. Las ventas históricas (1 solo
  material) se siguen viendo igual; el cambio aplica al ingresar la
  segunda referencia. Toda la app (detalle de venta, card de lista,
  caja, exportación Excel, métricas "Por material") refleja el
  desglose: en métricas, una venta con $300k de CHATARRA + $700k de
  LAMINA cobra parcialmente y aporta proporcionalmente a cada bucket.
- **Métrica "Por método de pago" desde abonos reales.** El donut del
  dashboard del admin ahora suma los `cashAmount`/`transferAmount` de
  cada `SalePayment` registrado en el rango (collection group query),
  no del campo legacy de la venta. Esto captura correctamente las
  ventas del flujo nuevo donde el método se decide al registrar cada
  abono. Para ventas legacy (admin viejo con `paymentMethod` en la
  venta y sin abonos en la subcolección) se mantiene el fallback
  proporcional. La leyenda muestra ahora el monto en pesos como dato
  primario y el porcentaje como hint pequeño debajo. Requiere índice
  `collectionGroup: payments` sobre `registeredAt`.

### Corregido
- **Payer vacío en "Por quién recibe".** Cuando se procesaba una venta
  del flujo nuevo sin registrar ningún abono (entrega contra acuerdo
  de palabra), su `payerName == ''` se sumaba como una fila en blanco
  al tope del breakdown. Ahora el agregado ignora payers vacíos en la
  fuente (`SalesMetrics.compute`) y el payer real del flujo nuevo se
  toma de cada `SalePayment.payerName`.
- **`Sale.fromSnapshot` resiliente a docs viejos.** El cast directo
  `data['totalValue'] as num` y los campos legacy de material/unit/
  quantity/unitPrice podían crashear la app entera al toparse con un
  doc histórico parcialmente migrado. Ahora todos esos reads usan
  null-coalescing y `totalValue` se deriva de los items[] si el campo
  no está en el doc.
- **Consistencia `total` vs `byMethod` en ventas canceladas.** El KPI
  "Cobrado" siempre sumó `paidAmount` de canceladas (la plata entró);
  pero el donut "Por método de pago" las saltaba, dejando ambos
  números desalineados. El fallback legacy ahora corre antes del
  filtro por `procesada` y los abonos de canceladas también
  contribuyen al donut.
- **Validación client-side de ventana 24 h al guardar.** Si la ventana
  expiraba entre que sales abría el form y guardaba, Firestore
  rebotaba con `permission-denied` opaco. Ahora antes de llamar a
  `updateSale` el form valida `editableUntil` contra el reloj actual y
  muestra "La ventana de edición de 24 h ya expiró. Solo el admin
  puede modificar esta venta."
- **`_DonutCard` filtra secciones de valor 0.** `fl_chart` renderea
  secciones con `value: 0` como un pixel invisible que ensucia la
  dona; ahora filtramos esas entradas antes del render.
- **Bounds guard en `_removeItem`.** Protección defensiva contra
  doble-tap o rebuilds concurrentes al quitar un item del formulario.
- **`updateSale` recomputa agregados financieros al cambiar `items`.**
  Bug: al editar una venta procesada (ej. agregar otro material), el
  `totalValue` se actualizaba pero `outstandingBalance` y
  `financialStatus` quedaban stale hasta que se registrara el siguiente
  abono. La consecuencia visible: el "Saldo" en la pantalla de pagos
  seguía mostrando el valor viejo. Ahora `updateSale` corre dentro de
  una transacción cuando recibe `items`: lee `paidAmount`/`lossAmount`
  del doc actual, recomputa el saldo y el status, y persiste todo
  junto. Mismo patrón que ya usaba `registerPayment` en
  `CashierRepository`.
- **`deleteSale` borra en cascada los abonos.** Antes, borrar una venta
  dejaba huérfanos los docs de `sales/{id}/payments/{paymentId}` en
  Firestore — el `collectionGroup('payments')` del dashboard los seguía
  viendo como data fantasma y `doc.reference.parent.parent` podía
  retornar null. Ahora un `WriteBatch` borra primero la subcolección y
  después el padre.
- **`hours_repository.updateEntry` siempre recompute `breakdown`.** Mismo
  patrón del bug de items[] en sales: editar solo `checkIn` (sin pasar
  `checkOut`) dejaba el desglose stale aunque el rango efectivo
  cambiara. Ahora se recompute siempre que tengamos ambos extremos del
  día. Además, todo el método corre en `runTransaction` para evitar
  race conditions cuando dos sesiones cierran el mismo día casi
  simultáneo (la invariante "editableUntil se fija en el primer
  cierre" estaba expuesta sin ello).
- **Propagación de renames a workers y a la subcolección de payments.**
  La tabla `_saleFieldByListId` solo sabía propagar a `sales` —
  renombrar un item de `worker_roles` no tocaba `workers.role` (quedaba
  huérfano del catálogo), y renombrar `transfer_destinations`/
  `payment_methods`/`payers` no propagaba a los abonos registrados
  (subcolección `sales/{saleId}/payments`). Refactor: nueva tabla
  `_propagationByListId` con primary + secondaries por listId, y un
  helper `propagateValueChange` compartido por `renameItem` y
  `applyMerges`. `findClusters` y `syncCatalogFromSales` ahora también
  funcionan para `worker_roles` (cuenta refs en `workers`, no en
  `sales`).
- **`outstandingBalance` clampeado a `>= 0` en sobrepagos.** Si un abono
  empuja `paidAmount > totalValue`, el saldo se mostraba como número
  negativo confuso. Nuevo helper `Sale.computeOutstandingBalance` que
  clampea a 0 y se usa consistentemente en `registerPayment`,
  `voidPayment`, `updateSale` y el fallback de `Sale.fromSnapshot`. El
  crédito a favor del cliente (caso raro) queda implícito: la diferencia
  `paidAmount - totalValue` se calcula en UI si se necesita.

### Cambiado
- **Ventana de edición de venta: 24 h fijas y única.** La ventana se
  fija al crear (`createdAt + 24 h`) y JAMÁS se reasigna al editar.
  Además, ya no se requiere que la solicitud siga en estado
  `generada` para que sales la edite: mientras esté dentro de las
  24 h y haya sido creada por el mismo user, puede tocar los campos
  del formulario sin importar si caja ya la tomó (excepto los campos
  financieros, que siguen siendo del dominio cajero). El mensaje en
  el detalle ahora dice "Editable hasta {hora} (24 h desde el
  registro, no se reinicia al editar)".

### Eliminado
- **Constructor de formularios.** Se removió la feature completa de
  `form_builder` (módulo `/admin/form-builder`, entrada del menú
  lateral, colección `form_schemas` en Firestore, motor de fórmulas
  y renderer dinámico). El formulario de ventas ahora es estático
  con la estructura canónica de la app (fecha, documento, cliente,
  materiales, valores). Esto reduce significativamente la
  complejidad — la feature aportaba más riesgo de romper la app que
  valor real, y el flujo unificado de caja ya cubre las necesidades
  reales del producto. El campo `customFields` se preserva en
  Firestore para ventas viejas que lo tengan, pero ya no se lee ni
  se escribe desde el cliente. La regla `match /form_schemas` se
  removió de `firestore.rules`.

## [1.2.1+11] — 2026-05-14

### Cambiado
- **KPI cards en mobile: tiles horizontales apilados.** En pantallas
  `< 600 dp` (cualquier teléfono en vertical, sea APK o web mobile)
  cada `KpiCard` se renderea como tile horizontal — icono en un
  cuadrado tintado a la izquierda, label + subtítulo en columna al
  medio, valor a la derecha — y los tiles se apilan verticalmente con
  separación de 8 dp. En tablets y desktop (`≥ 600 dp`) el layout
  vertical en grid de N columnas (Row con `IntrinsicHeight`) sigue
  igual. La razón del cambio: como cada tile mobile tiene todo el
  ancho del scroll para el valor, el `FittedBox` rara vez tiene que
  escalarlo abajo, así que la fuente del valor se ve uniforme entre
  todas las tarjetas (antes "Cobrado: $1.234.567" salía más chico que
  "Procesadas: 3" por ser más largo). La decisión se inyecta vía
  `_CompactKpiScope` interno — los call-sites no cambian.

## [1.2.0+10] — 2026-05-14

### Corregido
- **Revert del umbral de `KpiRow`** (1.2.0+9). El cambio anterior subió
  el threshold a 600 dp asumiendo que se necesitaba modo Wrap (2 cards
  + 1 orphan) en todo teléfono. Pero eso le rompió la simulación web
  de teléfono al user, que se veía bien con threshold 380. Vuelvo a
  380. La diferencia visual web-vs-app que el user reporta requiere
  más diagnóstico antes de tocar este widget de nuevo.

## [1.2.0+8] — 2026-05-14

### Agregado
- **Notificación: solicitud devuelta a sales** (`saleReturnedToSales`).
  Cierra el único loop colaborativo bidireccional del workflow: cuando
  cajero devuelve una solicitud `enProceso → generada` para corrección,
  el creador (sales) recibe notif con la razón. Tap navega al form de
  edición de la venta. Sin esto la solicitud reaparecía en la lista de
  sales sin pista de por qué cajero la rechazó.
- **Notificación: abono anulado** (`paymentVoided`). Cuando admin
  ejecuta `voidPayment`, el cajero que registró el abono recibe la
  notif con el monto y la razón. Evita el bug clásico de re-registrar
  el mismo pago creyendo que se perdió. Tap navega al ledger de pagos
  de la venta para que vea el estado actualizado.
- **`PayersBreakdownScreen`** (`/admin/metrics/payers`). Pantalla
  detallada con KPIs (# personas distintas, top quien recibe, total
  recibido), distribución completa con barras + % del total y filtro
  de rango propio. Misma estructura que `MaterialsBreakdownScreen` y
  `ClientsBreakdownScreen` para que el patrón sea predecible.
- **Campo `byPayer` en `SalesMetrics`** (mapa completo). `topPayers`
  ahora se deriva de acá; el detalle nuevo consume el mapa entero.

### Cambiado
- **Form de venta unificado para sales + admin.** Hasta esta versión
  admin tenía un branch propio en `SaleFormScreen` que pedía
  `paymentMethod`, monto efectivo/transferencia, destino y `payerName`
  para crear ventas `state=procesada` directamente. Eso rompía el
  workflow: las ventas de admin no pasaban por caja, no aparecían en
  el tab "Pendientes" y no se notificaban. Ahora cualquier rol
  (sales o admin) crea solicitudes `state=generada` con solo los
  datos comerciales — cajero las procesa y registra los abonos. Se
  removió el `_PaymentSection`, el modo Mixto y la sección de pago
  del form (código muerto en el archivo, queda para una pasada de
  limpieza posterior).
- **"Top quien recibe" → "Por quién recibe"** en el dashboard. Card
  ahora tappable con chevron, igual que "Por material" y "Clientes".
  Tap navega a la pantalla de detalle nueva.
- **Alineación del dashboard de métricas.** Espaciado consistente
  entre módulos: cuando una sección no se renderea (ej. línea de
  cobrado por día con menos de 2 días, breakdown por material vacío),
  no queda un gap fantasma. Antes el `SizedBox(height: 16)` previo
  vivía afuera del `if`, dejando aire entre módulos sin razón.

### Routing nuevo
- `/admin/metrics/payers` → `PayersBreakdownScreen`.

## [1.1.2+7] — 2026-05-14

### Corregido
- **Íconos web (segundo intento).** El deploy de 1.1.1+6 todavía no
  mostraba íconos. Causa: declarar `family: MaterialIcons` en
  `pubspec.yaml` con `uses-material-design: true` deja DOS entries para
  la misma familia en `FontManifest.json` (la auto-inyectada del SDK
  más la nuestra). Flutter Web no las combina como fallback chain en
  release — sólo carga la primera (la del SDK, atrapada en cache vieja
  e incompleta). Fix: `uses-material-design: false` en pubspec. Ahora
  el manifest tiene **una sola** entry de `MaterialIcons`, apuntando a
  `assets/fonts/cqg_material_icons.otf`. El font del SDK ni siquiera se
  bundlea en `build/web/`. No afecta widgets de Material — sólo evita
  la auto-inclusión del font.

## [1.1.1+6] — 2026-05-14

### Corregido
- **Íconos rotos en web (definitivo).** Hasta esta versión la app servía
  el font `MaterialIcons` del SDK directamente desde la URL fija
  `/assets/fonts/MaterialIcons-Regular.otf`. Un deploy temprano (antes de
  agregar `--no-tree-shake-icons`) sirvió ahí un OTF subseteado, y como
  Firebase Hosting tenía `Cache-Control: max-age=2592000` (30 días) para
  fonts, navegadores y CDN siguieron entregando el font incompleto a los
  usuarios. Tres rondas de reemplazos en Dart (`call_merge`, `compress`,
  `checklist_outlined`, `notifications_none`, etc.) no podían arreglarlo
  porque el binario que llegaba al cliente era el viejo. Fix:
  - Se bundlea el OTF completo (1.6 MB) bajo
    `assets/fonts/cqg_material_icons.otf` y se declara en
    `pubspec.yaml` con `family: MaterialIcons`. URL nueva =
    cache miss garantizado para todos.
  - `firebase.json` baja el TTL de `*.otf|woff|woff2|ttf` de 30 días a
    **1 hora con `must-revalidate`**, para que esto no se repita.
  - Los íconos canónicos que se habían degradado a sus variantes "sin
    sufijo" vuelven a sus versiones originales: `notifications_outlined`,
    `hourglass_top_outlined`, `account_balance_wallet_outlined`,
    `report_gmailerrorred_outlined`, `warning_amber_outlined`,
    `calculate_outlined`, `timer_outlined`, `lock_open_outlined`,
    `play_arrow_outlined`, `undo_outlined`, `cancel_outlined`,
    `notes_outlined`, `event_outlined`, `point_of_sale_outlined`,
    `call_merge`. Mobile y web ahora se ven idénticos.

## [1.1.0+5] — 2026-05-13

### Agregado
- **Workflow de estado de venta.** Las solicitudes que crea ventas
  arrancan en `generada` y solo caja puede llevarlas a `en_proceso` →
  `procesada` o `cancelada`. Ventas viejas (sin `state` en backend) se
  interpretan como `procesada` retro-compat. Trazas en el doc
  (`processedBy`, `canceledBy`, `markedAsLossBy` + razones).
- **Rol cajero** (color `#E6A100`). Toma solicitudes, las procesa,
  registra abonos, anula pagos (solo admin), marca pérdidas. Único rol
  con acceso a `/cashier/*`.
- **Pagos parciales con timeline.** Subcolección
  `sales/{id}/payments` con un doc por abono. Pantalla
  `SalePaymentsScreen` con header (total / pagado / saldo / pérdida +
  pill de `financialStatus` + plazo editable inline), timeline
  cronológico y FAB con bottom sheet para registrar pago.
- **payerName por abono.** Cada `SalePayment` lleva su propio campo
  opcional `payerName` (lista maestra `payers`). El form de sales ya
  no lo pide al crear: lo elige cajero al recibir cada abono.
- **Pérdidas con razón obligatoria.** Marca el saldo pendiente como
  `lost` (absorbente: `financialStatus` queda en `lost` aunque se cobre
  después). Solo admin puede revertir.
- **Plazo de pago** (`creditDueDate`) editable inline en
  `SalePaymentsScreen`. Si queda en el pasado, la deuda aparece como
  vencida en el tab `Deudas` del cajero (banner ámbar + chip "Solo
  vencidas").
- **Home de caja con 3 tabs** (Pendientes / Deudas / Cerradas), badges
  numéricos, búsqueda por consecutivo o cliente, rango de fecha y sort
  por antigüedad o saldo en Deudas.
- **Notificaciones in-app** con campana en el AppBar y badge de no
  leídas. Bottom sheet con filtro Todas/No leídas, marcar todas,
  agrupación visual por hora y navegación al recurso. Triggers:
  solicitud creada (→ cajero+admin), procesada (→ creador),
  cancelada (→ creador), pérdida (→ admin). Sin push del SO ni Cloud
  Functions — todo cliente.
- **Modo de fusión manual de listas maestras.** Desde el detalle de una
  lista que mapea a sales (clientes, materiales, etc.), botón
  "Fusionar manualmente" entra a modo selección por checkbox y permite
  juntar N items en uno canónico. Usa el mismo motor
  (`DuplicateService.applyMerges`) que el detector automático.
- **KPIs nuevos en admin.** Por cobrar, Pendientes en caja y Pérdidas
  como tarjetas separadas en el dashboard de ventas, derivados de los
  agregados denormalizados del doc Sale.

### Cambiado
- **Métricas de ventas** atribuyen `paidAmount` (no `totalValue`) y
  solo cuentan ventas con `state == procesada`. KPIs y gráficas
  reflejan lo realmente cobrado, no lo facturado. El auditor también
  aplica este filtro.
- **Form de sales** oculta `paymentMethod`, `transferDestination` y
  `payerName` — esos campos los completa cajero al procesar.
- **`SaleDetailScreen`** muestra pill de estado prominente + caption
  con trazas (`Procesada por X · fecha`). Oculta breakdown de pago y
  payer cuando el usuario es sales.

### Reglas Firestore
- Bloque nuevo `match /notifications/{id}` con target por uid o rol.
- Subcolección `match /sales/{sid}/payments/{pid}` con `amount > 0`
  exigido al crear; update prohibido; delete solo admin.
- Sales solo puede update sobre sus ventas mientras sigan en `generada`
  y dentro de la ventana de 24 h. Cajero puede update siempre. Admin
  todo.

## [1.0.3+4] — 2026-05-07

### Agregado
- **Pago dividido en ventas.** Una venta puede pagarse 100 % en efectivo,
  100 % por transferencia, o parte en cada uno (modo Mixto). Tres campos
  nuevos en el modelo: `cashAmount`, `transferAmount`, `transferDestination`.
- **Lista maestra `Destinos de transferencia`** con seed de Bancolombia,
  Nequi, Daviplata y Bancolombia Ahorro a la Mano. El admin puede agregar
  destinos nuevos sin tocar código y los cambios propagan a ventas históricas.
- **Módulo de desglose en detalle de venta.** Donut chart + texto con la
  partición efectivo/transferencia y porcentajes. Aparece solo cuando aporta
  info (pago mixto o transferencia con destino).
- **Filtro de auditor por destino de transferencia.** Permite crear auditores
  que solo ven ventas con cierto destino bancario.

### Cambiado
- **Métricas por método de pago** (admin) ahora reparten los montos reales
  entre Efectivo y Transferencia en pagos mixtos, en lugar de inflar una
  sola categoría. Las métricas son más precisas.
- **Gráfica de tendencia diaria del auditor** migrada de `BarChart` a
  `LineChart` para que respete el intervalo de etiquetas del eje X. Antes
  las fechas se solapaban en rangos largos.
- **SegmentedButton de modo de pago** sin íconos para que "Transferencia"
  entre completo en pantallas estrechas.
- **Export xlsx de ventas** ahora incluye 3 columnas nuevas: Efectivo,
  Transferencia y Destino transferencia.

### Corregido
- **MasterListField** vuelve a captura libre cuando la metadata de la lista
  todavía no existe en Firestore. Antes, un usuario de ventas se quedaba
  con un dropdown vacío que no dejaba escribir.

## [1.0.2+3] — 2026-05-07

### Agregado
- **Web deploy.** Primera versión de la app desplegada en Firebase Hosting
  (`https://quality-group-app.web.app`).

### Cambiado
- **Persistencia offline de Firestore** ahora está activa solo en native
  (Android/iOS). En web se deshabilitó porque IndexedDB puede fallar en
  modo incógnito o cuando hay otras pestañas abiertas.

### Eliminado
- **In-app updater.** El feature que descargaba e instalaba el APK desde
  dentro de la app se removió porque rompía el bundle web (incompatibilidad
  de `dio` y `open_filex` con `dart2js` en release). La distribución del APK
  vuelve a ser manual por WhatsApp / Drive.

### Corregido
- `Icons.merge_type` reemplazado por `Icons.call_merge` para que el ícono
  del botón de fusión renderice correctamente en el bundle web.

## [1.0.1+2] — 2026-05-06

### Agregado
- **Rol Auditor / Inversor.** Nuevo rol pensado para socios e inversores
  como Pedro: solo ven el subset de ventas que matchea un filtro
  configurable (ej. `materialVariant = PEDRO`). Dashboard dedicado con
  KPIs (total facturado, # ventas, ticket promedio, cantidad por unidad,
  mejor día histórico), tendencia diaria y lista cronológica.
- **Desglose de clientes** (nuevos vs recurrentes) en métricas de admin,
  con tap-to-expand a una pantalla con KPIs, distribución y recomendación.
- **Desglose de materiales más vendidos** con bar chart por material y
  porcentaje del total.
- **Tipos de materiales generalizado.** Antes "Tipos de lámina" estaba
  hardcoded para el material LAMINA. Ahora cualquier material puede tener
  subtipos (varilla 3/8, chatarra de tubería, etc.) con dropdown padre→hijo
  en el formulario.
- **Edición en lista maestra propaga a ventas.** Renombrar un cliente,
  material, vendedor, etc. en el catálogo actualiza todas las ventas
  históricas que lo referenciaban — sin huérfanos.
- **Anti-duplicados con normalización fonética.** Tres capas de defensa:
  autocomplete fuzzy en vivo, snap silencioso al canónico al salir del
  campo, y modal de confirmación al guardar si detecta similitud.
- **Herramienta de fusión de duplicados** en cada lista maestra. El admin
  elige el nombre canónico, los demás se eliminan, y todas las ventas se
  reescriben en una transacción.

### Corregido
- DuplicateReviewScreen rediseñada (era ilegible).
- Overflows en clients_breakdown, master_list_detail y chart del auditor.
- Migración a Flutter 3.32+ (`RadioGroup`, `FormField.value`).

## [1.0.0+1] — 2026-05-04

### Agregado
- Primera versión release del APK con keystore propio (`cqg-release.jks`).
- Iconos nativos del launcher + splash screen branded para Android e iOS.
- Branding del login y drawer.
- Paleta de neutros 100 % grises (sin tinte azul).
- `/admin` abre directamente en métricas.

### Eliminado
- App Check / reCAPTCHA — daba más problemas que valor en producción.
