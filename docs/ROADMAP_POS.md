# Roadmap y pendientes — Punto de Venta

Actualizado: 2 de diciembre de 2026

Este documento registra lo que **ya está implementado** y lo que **aún falta por
implementar**. Sirve como punto de partida para el asistente (wizard) de
configuración avanzada y las funciones de operación que se irán agregando por
partes.

---

## 1. Ya implementado

### Venta y cobro
- Carrito de venta con escáner USB tipo teclado y escaneo con cámara.
- Sugerencias de productos al teclear el prefijo del código de barras.
- Cálculo de total, monto recibido y cambio para ventas en efectivo.
- Registro transaccional de ventas y artículos, descuento de existencias y
  movimiento de efectivo.
- Validación de existencias dentro de la transacción: una venta sin stock
  suficiente se revierte por completo.

### Formas de pago y confirmación post-cobro (Fase 2)
- **Método de pago por venta**: **Efectivo**, **Tarjeta** o **Transferencia**
  (`sales.payment_method`, esquema v10). Efectivo es el método por defecto y el
  **único** que suma al saldo del cajón y al "En caja"; tarjeta y transferencia
  se cobran fuera del POS y se registran como cobro exacto (sin cambio).
- **Referencia opcional** (`sales.payment_reference`) para anotar el folio o los
  últimos dígitos en tarjeta/transferencia (se guarda sin espacios sobrantes).
- **Cobro en Venta**: con Efectivo se muestran los billetes y el "Monto
  recibido"/cambio; con Tarjeta/Transferencia se ocultan esos controles y solo
  se captura la referencia, dejando COBRAR habilitado de inmediato.
- **Confirmación post-cobro**: resumen con Total, Forma de pago, Referencia,
  Recibido y Cambio (solo efectivo), con botones **Imprimir ticket** y **Nueva
  venta**.
- **Corte por forma de pago**: Caja y el cierre de turno muestran el desglose
  por método ("Ventas en …" + "Total vendido") y el "Efectivo esperado en
  cajón" por separado.
- El **ticket PDF** y el **Historial** muestran forma de pago y referencia.
- Las ventas anteriores migran como efectivo (sin perder datos).
- Sin integración con APIs de pago: el POS solo **registra** el método.

### Reportes (auditoría de ganancias)
- Apartado **Reportes** en la barra lateral (entre Historial y Respaldo).
- Selector de periodo **Hoy / Semana / Mes / Año / Personalizado**, con
  comparación contra el periodo anterior (p. ej. `+12%`).
- Cards: **Venta total**, **Utilidad**, **# de ventas** y **Ticket promedio**,
  cada una con su variación y el valor del periodo anterior.
- Gráficas (fl_chart): línea **Venta vs. Utilidad**, barras **Hora pico** (24 h),
  dona por **forma de pago** y ranking de **Más / Menos vendidos** y productos
  **con existencia sin movimiento**.
- **Tabla de comparación** (Actual / Anterior / Diferencia / Cambio %) para venta
  total, utilidad, ventas y ticket promedio.
- Card de **valor del inventario a costo** (existencia × costo), con desglose por
  producto y aviso de productos con existencia **sin costo** (no valorables).
  Es un dato **actual**, no depende del periodo seleccionado.
- **Utilidad = venta − costo** usando el costo histórico del artículo
  (`sale_items.unit_cost_cents`); el costo y la utilidad se muestran **solo**
  aquí, nunca en la pantalla de Venta.
- Las ventas **canceladas** se excluyen y las **devoluciones** se restan
  (`quantity - returned_quantity`).
- Las líneas **sin costo registrado** (productos antiguos) se separan y no
  inflan la utilidad: se avisan con una nota ("sin costo").
- Agregaciones en SQL (`GROUP BY`) para no cargar todas las ventas en memoria;
  todo el dinero se calcula en centavos enteros.

### Catálogo de productos
- CRUD de productos (agregar, actualizar, eliminar) con código de barras,
  nombre, precio, existencias, estado activo/inactivo y foto.
- Búsqueda por nombre o código, filtros por estado de stock (agotado / bajo /
  suficiente) y vistas de lista o cuadrícula.
- Edición segura de fotos: quitar una imagen solo cambia el borrador y el
  archivo anterior se borra al guardar.
- Proveedores y auditoría de inventario (existencias iniciales, compras, ventas,
  devoluciones y ajustes con motivo).

### Costos, granel, departamentos y mayoreo (paso 1: modelo y migración)
- Modelo de producto ampliado (esquema v9): costo (`cost_cents`), ganancia sobre
  costo (`profit_percent`), stock mínimo (`min_stock`), uso de inventario
  (`uses_inventory`), venta a granel (`sells_by_weight`), departamento
  (`department_id`) y mayoreo (`wholesale_price_cents`,
  `wholesale_min_quantity`), con valores por defecto para productos existentes.
- Tabla `departments` con CRUD mínimo (`DepartmentRepository`).
- Clase pura `Pricing` (en `lib/models.dart`) con los cálculos de precio,
  ganancia, utilidad y mayoreo, con enteros (centavos).
- `sale_items.unit_cost_cents`: la venta guarda el costo vigente **al momento de
  la venta**.
- `completeSale` solo descuenta inventario cuando `uses_inventory = true`.
- Pruebas nuevas en `test/product_pricing_test.dart` (precio/ganancia incluyendo
  costo 0, mayoreo y descuento de inventario) y aserciones de migración v1→v9
  en `test/integration_test.dart`.

### Costos, granel, departamentos y mayoreo (paso 2: formulario de producto)
- El diálogo de alta/edición de producto mide ~600 px y ya no trunca etiquetas.
- **Costo, "Ganancia sobre costo (%)" y precio conectados:** cambiar costo o
  ganancia recalcula el precio (`precio = costo × (1 + ganancia/100)`); cambiar
  el precio recalcula la ganancia (`(precio − costo)/costo × 100` si costo > 0);
  una bandera de sincronización evita bucles. Bajo el precio aparece
  "Ganas $X por pieza" o, si el precio ≤ costo, un aviso rojo (sin bloquear).
- Casilla **"Usa inventario"** (al desmarcarla se ocultan existencia y stock
  mínimo). Campo **Stock mínimo**. Selector **"Se vende"**: Por pieza / A granel.
- Dropdown **Departamento** con "＋ Crear departamento…" (alta al vuelo) y
  sección colapsable **"Precio de mayoreo (opcional)"** con precio y cantidad
  mínima.
- Al editar, la existencia es de solo lectura con el botón **Ajustar inventario**
  (existencia nueva + motivo → movimiento de inventario); al crear se captura la
  "Existencia inicial".
- Validaciones: código y nombre obligatorios, precio > 0, costo/stock/stock
  mínimo no negativos, mayoreo y cantidad mínima > 0, y código duplicado con el
  nombre del producto que lo usa. Teclado: **Enter** guarda, **Esc** cancela.

### Costos, granel, departamentos y mayoreo (paso 3: lista de Productos)
- Cada renglón (y cada tarjeta de la cuadrícula) muestra **nombre, precio,
  existencia y ganancia %** (la ganancia solo aparece en Productos).
- **Stock mínimo real por producto:** el estado se calcula con `min_stock`
  (*agotado* = 0, *bajo* = `0 < existencia ≤ min_stock`, *suficiente* = por
  encima). Los productos con `uses_inventory = false` se muestran como
  "Sin inventario" y **no** entran en los filtros ni en sus conteos.
- **Filtro por departamento** (dropdown) combinable con el buscador y los chips
  de stock; los conteos de los chips respetan el departamento elegido.

### Costos, granel, departamentos y mayoreo (paso 4: existencia y aviso en Venta)
- El autocompletado de **Venta** ya **no muestra costo ni ganancia**; cada
  producto que usa inventario aparece con su precio y "**· N disp.**".
- En cada línea del ticket, junto al "$X c/u", se muestra la existencia
  disponible con color: **gris** (normal), **naranja** cuando el restante
  quedaría en el stock mínimo o por debajo, y **rojo "Solo hay N"** ("Sin
  existencia" si es 0) cuando la cantidad pedida supera lo disponible.
- Al agregar/aumentar por encima de la existencia, la venta **avisa sin
  bloquear** (aviso naranja) y permite continuar; con el interruptor
  **"Bloqueo estricto de existencias"** en **Ajustes → Inventario** (apagado por
  defecto) sí impide cobrar más de lo disponible.
- El cobro descuenta existencias solo si `uses_inventory = true`; con bloqueo
  estricto falla y revierte si no alcanza, y sin bloqueo descuenta igual (la
  existencia puede quedar negativa). La venta sigue guardando `unit_cost_cents`.
- Los productos **sin inventario** nunca se limitan por existencia.
- `flutter test`: 62 pruebas en verde, incluyendo `test/product_pricing_test.dart`
  (aviso vs. bloqueo de existencias y sobreventa con existencia negativa).

> **Pendiente de este conjunto (paso 5):** actualización del costo del producto
> al registrar una entrada de inventario ("último costo"). El **granel decimal**
> (cantidades fraccionarias en Venta) quedó **pospuesto**: hoy `stock`,
> `quantity_delta` y `sale_items.quantity` son enteros.

### Caja
- Control de caja por turno: apertura protegida, ingresos, retiros, saldo e
  historial de movimientos.
- **Apertura de caja manual** desde la sección Caja (con captura del fondo
  inicial) y **apertura automática al cobrar** cuando no hay turno abierto.
- La apertura automática se **activa o desactiva desde Ajustes** (interruptor
  "Abrir caja automáticamente al cobrar"); al abrirse sola usa saldo en cero y
  la venta suma el efectivo.
- Cierre de turno con saldo esperado, efectivo contado y diferencia; el saldo
  queda en cero y permite abrir el siguiente turno.
- Rechazo de retiros superiores al saldo y de montos negativos.

### Historial y tickets
- Historial de ventas con detalle de artículos y generación/reimpresión de
  tickets PDF.
- Devoluciones parciales y cancelaciones totales con motivo, reembolso desde
  caja, reposición de stock y estado visible en la venta.
- Tickets con datos del comercio y desglose de subtotal/impuesto; las ventas
  nuevas guardan un snapshot fiscal.

### Arranque de turno, login y usuarios
- Pantalla "Comenzar nuevo turno" con usuario y contraseña (botones **Acceder**
  y **Salir**).
- Usuario administrador inicial `admin` con clave `12345`; las claves se guardan
  con hash SHA-256 en la tabla `users`.
- "¿Efectivo inicial en Caja?" al validar el usuario, con continuidad si ya hay
  un turno abierto.
- Confirmación al cerrar con turno abierto (cerrar turno, salir sin cerrar o
  cancelar).

### Configuración del negocio (nuevo)
- Tabla/modelo de configuración del comercio con nombre, **giro**, dirección,
  teléfono, correo, identificación fiscal (RFC), moneda, impuesto y pie del
  ticket, más la bandera **`isConfigured`**.
- **Asistente de primera ejecución** (`SetupWizardScreen`): si el negocio no está
  configurado, se pide configurarlo antes del login.
- **Gestión de usuarios y empleados** (`UsersScreen`): alta, edición,
  activar/desactivar, con roles **Administrador** y **Empleado**.
- Contraseñas hasheadas con SHA-256 (`lib/core/password.dart`).
- Guarda de seguridad: el sistema siempre conserva **al menos un administrador
  activo**.

### Respaldo e infraestructura
- Persistencia local en SQLite con migración de esquema (`schemaVersion` 10).
- Exportación de respaldo ZIP con la base de datos y las fotos de productos;
  restauración con validación, confirmación y actualización de pantallas.
- Paleta y estilos globales centralizados en `lib/ui/app_theme.dart`.
- Barra lateral colapsable con Ajustes separado al pie.

---

## 2. Aún falta por implementar

> La **apertura de caja manual y automática al cobrar** ya quedó implementada
> (ver sección 1). Lo siguiente sigue pendiente.

### 2.1 Impresión de ticket
- **Opción de impresión desde Ajustes** con tres modos:
  - **Automática**: imprime el ticket al cerrar la venta.
  - **Manual**: el usuario decide cuándo imprimir (botón actual).
  - **Desactivada / No usar**: nunca imprime; solo se genera el PDF/registro.
- Guardar el modo elegido en la configuración del negocio.
- (Deseable) Elegir impresora y tamaño de papel; envío a impresora del sistema.

### 2.2 Formas de pago detalladas
- *Hecho (Fase 2):* **Efectivo, Tarjeta y Transferencia** (un solo método por
  venta), referencia opcional, solo el efectivo suma al cajón, corte con
  desglose por método, confirmación post-cobro con **Imprimir** y **Nueva
  venta**, y forma de pago visible en historial y ticket.
- **Pago en dólares y tipo de cambio**: captura de moneda extranjera, tipo de
  cambio configurable y cálculo del cambio en moneda local.
- **Comisión de tarjeta**: porcentaje o monto fijo que se suma o descuenta en
  pagos con tarjeta.
- **Pagos mixtos (varios métodos en una venta)**: combinar efectivo + tarjeta +
  transferencia en un mismo cobro, registrando el desglose por método.
- **Cheque y vales** como métodos adicionales.
- **Crédito a clientes**: ventas a crédito con saldo pendiente, abonos y
  seguimiento por cliente.

### 2.3 Producto común (venta rápida)
- **Producto común / genérico**: cobrar un monto libre sin seleccionar un
  artículo del catálogo (por ejemplo, ventas rápidas o servicios).
- Permitir cantidad y precio manuales, sin descuento de inventario.

### 2.4 Costeo de inventario
- Registrar **costo de compra** por producto y por entrada.
  - *Hecho (paso 1):* el producto guarda `cost_cents` y cada venta guarda el
    costo vigente (`sale_items.unit_cost_cents`). *Pendiente (paso 5):* al
    registrar una entrada, actualizar automáticamente el costo del producto con
    el valor de esa compra ("último costo").
  - *Pendiente:* costo por lote/entrada y métodos de costeo (promedio ponderado
    o PEPS).
- *Hecho:* el apartado **Reportes** muestra la **utilidad = venta − costo** por
  periodo (con el costo histórico `sale_items.unit_cost_cents`) y el **valor del
  inventario a costo** (existencia × costo, con desglose por producto).

### 2.5 Personalización completa del ticket
- Encabezado, logo, datos fiscales y leyendas configurables.
- Pie de ticket con mensajes personalizados (ya hay uno básico).
- Campos opcionales: nombre y dirección del cliente, RFC, folio, cajero, fecha,
  hora, desglose de impuesto y notas.
- Plantillas de ticket seleccionables.

### 2.6 Otras opciones avanzadas del wizard
- Selección guiada de **giro del negocio** con ajustes sugeridos por tipo.
- Configuración de impuesto, moneda y formato de fecha/números en el asistente.
- Descuentos por producto o por venta, con detalle en historial y ticket.
- *Hecho:* los **Reportes** ya cubren las ventas por fecha
  (Hoy/Semana/Mes/Año/Personalizado) y los productos más/menos vendidos.
- Cuentas por pagar a proveedores (pagos, saldo pendiente y vencimientos).
- **Sincronización entre equipos** y cajas cuando haya varios empleados.
- Gestión de permisos por rol más detallada (por ejemplo, restringir acciones
  sensibles solo a administradores).

---

## 3. Orden sugerido

1. Impresión de ticket desde Ajustes (automática / manual / desactivada).
2. Formas de pago detalladas: *hecho* efectivo/tarjeta/transferencia; *pendiente*
   dólares/tipo de cambio, comisión de tarjeta, cheque/vales y pagos mixtos.
3. Producto común y crédito a clientes.
4. Costeo de inventario y reportes de utilidad.
5. Personalización completa del ticket.
6. Sincronización entre equipos y permisos avanzados por rol.

---

## 4. Cómo probar lo implementado en este turno (configuración y usuarios)

1. **Primera ejecución / negocio sin configurar**
   - Inicia la app: debe aparecer el asistente "Configura tu negocio".
   - Paso 1: captura nombre del comercio (obligatorio) y giro; continúa.
   - Paso 2: crea la cuenta de administrador (nombre, usuario y contraseña con
     confirmación).
   - Al guardar, la app pasa al login de turno.

2. **Login con el administrador**
   - Usa el usuario y contraseña recién creados → debe entrar y pedir el
     efectivo inicial en caja.

3. **Gestión de usuarios/empleados**
   - Entra con el admin → **Ajustes → Usuarios y empleados**.
   - Da de alta un empleado con rol **Empleado**, cierra sesión y verifica que
     puede entrar con sus credenciales.
   - Intenta desactivar/cambiar el rol del único administrador activo: debe
     bloquearse con el mensaje "Debe quedar al menos un administrador activo en
     el sistema.".

4. **Datos del negocio**
   - **Ajustes → Datos del negocio**: edita nombre, giro, contacto y RFC y
     guarda; verifica que los cambios persisten tras reiniciar la app.

5. **Compatibilidad**
   - En una instalación ya existente (con configuración guardada) la app debe
     marcar `isConfigured = true` automáticamente y **no** mostrar el asistente.

---

## 5. Cómo probar la apertura de caja y la vista del catálogo

1. **Apertura manual de caja**
   - **Caja → Apertura** o el botón **Abrir caja** en **Venta** (aparece junto
     al panel de cobro cuando no hay turno abierto): captura el fondo inicial;
     el saldo y el turno se registran como antes.

2. **Apertura automática al cobrar (activada)**
   - **Ajustes → Caja**: activa "Abrir caja automáticamente al cobrar" y guarda.
   - Sin turno abierto, en **Venta** el botón COBRAR queda habilitado y muestra
     el aviso "La caja se abrirá automáticamente al cobrar.".
   - Al cobrar, se abre un turno con saldo en cero y la venta suma el efectivo.

3. **Apertura automática desactivada**
   - Ajustes → Caja: desactiva el interruptor y guarda.
   - Sin turno abierto, COBRAR queda deshabilitado y aparece "Abre un turno en
     Caja antes de cobrar." (comportamiento original).

4. **Vista de catálogo persistente**
   - **Productos**: cambia de vista de lista a cuadrícula.
   - Cierra y vuelve a abrir la aplicación → la vista de cuadrícula se conserva.

---

## 6. Cómo probar el paso 1 (modelo de datos y migración)

Este paso no cambia el usuario todavía salvo por la migración; se prueba con
pruebas automatizadas y revisando que una base existente siga funcionando.

1. **Pruebas automatizadas**
   - Ejecuta `flutter test` (o
     `flutter test test/product_pricing_test.dart test/integration_test.dart`).
   - **Esperado:** todas pasan. Incluye los casos de precio/ganancia (con
     costo 0), mayoreo y descuento de inventario, más la migración v1→v10.

2. **Migración sin perder datos**
   - Abre la app con una base ya existente (o su respaldo).
   - **Esperado:** los productos anteriores se conservan y quedan con costo $0,
     ganancia 20%, inventario activado y "por pieza"; la base queda en el
     esquema v9. No aparece ningún error al iniciar.

3. **Servicios que no usan inventario (base técnica)**
   - Al cobrar un artículo "Varios" (o un producto con `uses_inventory = false`)
     ya **no** se descuenta existencia ni se registra movimiento de inventario.
   - La interfaz para marcar "Usa inventario" en el formulario llega en el paso 2.

---

## 7. Cómo probar el paso 2 (formulario de producto)

Abre **Productos** y usa **Nuevo producto** (o edita uno existente). El diálogo
debe verse ancho (~600 px) sin etiquetas truncadas.

1. **Costo ↔ ganancia ↔ precio conectados**
   - Captura costo `4.00` y ganancia `50` → el precio debe quedar `6.00`.
   - Cambia el precio a `8.00` → la ganancia debe recalcularse a `100`.
   - Bajo el precio debe leerse "Ganas $4.00 por pieza".
   - Con precio `3.00` y costo `4.00` aparece el aviso rojo "El precio es menor o
     igual al costo: pierdes $1.00 por pieza" y **sí** permite guardar.

2. **Usa inventario / stock mínimo**
   - Desmarca "Usa inventario": se ocultan existencia y stock mínimo.
   - Un producto sin inventario no debe descontar ni validar existencia al
     venderlo (útil para copias e impresiones).
   - Marca "Usa inventario", escribe "Existencia inicial" (solo al crear) y
     "Stock mínimo".

3. **Se vende: pieza o granel**
   - El selector "Se vende" permite elegir **Por pieza** o **A granel**.

4. **Departamento (con alta rápida)**
   - En "Departamento" elige "＋ Crear departamento…", escribe un nombre y
     créalo: queda seleccionado de inmediato.

5. **Mayoreo**
   - Abre "Precio de mayoreo (opcional)", captura el precio de mayoreo y la
     cantidad mínima; con cantidad menor al mínimo se usa el precio normal.

6. **Editar existencia (solo lectura)**
   - Edita un producto: "Existencia actual" está en solo lectura y a su lado
     aparece **Ajustar inventario**; captura la existencia nueva y el motivo, y
     verifica el movimiento en **Inventario → Movimientos**.

7. **Validaciones y teclado**
   - Sin código o sin nombre no debe guardar; precio `0` no debe guardar.
   - Intenta usar un código ya existente en otro producto: debe avisar
     `El código "…" ya lo usa el producto "…".`
   - **Enter** guarda, **Esc** cierra sin guardar; al crear, el foco inicia en
     el código.

---

## 8. Cómo probar el paso 3 (lista de Productos)

En **Productos**, lista o cuadrícula.

1. **Ganancia % visible solo aquí**
   - Cada renglón/tarjeta muestra el nombre, el precio, la existencia y la
     **ganancia %**. En **Venta** esa información no aparece.

2. **Stock bajo según el stock mínimo**
   - Crea un producto con "Stock mínimo" `3` y existencia `3` → aparece como
     **"Bajo: 3"** (naranja). Con existencia `4` → **"Stock: 4"** (verde); con
     existencia `0` → **"Agotado"** (rojo).
   - El chip **"Stock bajo"** debe listar ese producto.

3. **Productos sin inventario**
   - Un producto con "Usa inventario" desmarcado aparece como
     **"Sin inventario"** y **no** cuenta en "Agotados", "Stock bajo" ni
     "Suficiente", aunque su existencia sea 0.

4. **Filtro por departamento**
   - Con departamentos creados, el dropdown **Departamento** aparece junto a los
     chips; elige uno y verifica que la lista y los conteos de los chips se
     limitan a ese departamento; vuelve a "Todos los departamentos" para ver
     todo.
   - Combínalo con la búsqueda y con un chip de stock.

---

## 9. Cómo probar el paso 4 (existencia y aviso en Venta)

En **Venta**, con la caja abierta.

1. **Existencia en el autocompletado**
   - Teclea el prefijo de un código de un producto que **usa inventario**: en la
     lista de sugerencias debe verse `$X.XX · N disp.` (sin costo ni ganancia).
   - Un producto **sin inventario** (por ejemplo, copias) muestra solo el precio.

2. **Existencia en la línea del ticket**
   - Agrega varias piezas de un producto con existencia. Junto al "$X c/u"
     aparece "· N disp." en **gris**; baja hasta el stock mínimo y se pone
     **naranja**; pide más de lo disponible y se pone **rojo "Solo hay N"**.
   - Si la existencia es 0, debe verse "Sin existencia".

3. **Aviso sin bloquear (por defecto)**
   - Con **Ajustes → Inventario → "Bloqueo estricto de existencias"** apagado,
     agrega más piezas que las existencias: aparece un aviso **naranja**
     ("Atención: … solo tiene N disponibles y se venderán M") y **sí** permite
     continuar.
   - Al cobrar, la venta se registra y la existencia queda en **negativo**
     (puedes verlo en **Productos**).

4. **Bloqueo estricto (opcional)**
   - Activa **"Bloqueo estricto de existencias"** en **Ajustes → Inventario** y
     guarda.
   - Intenta agregar/vender más piezas que la existencia: se muestra un aviso
     **rojo** y **no** deja subir la cantidad; si intentas cobrar, la venta se
     rechaza y no queda registrada.

5. **Productos sin inventario**
   - Un producto con "Usa inventario" desmarcado nunca se limita: puedes vender
     cualquier cantidad aunque su existencia sea 0.

6. **Pruebas automatizadas**
   - `flutter test test/product_pricing_test.dart`: incluye la sobreventa con
     existencia negativa (sin bloqueo), el bloqueo estricto y el grupo
     "Venta: aviso frente a bloqueo de existencias".

---

## 10. Cómo probar las formas de pago y la confirmación post-cobro (Fase 2)

Con la caja abierta, en la pestaña **Venta**.

1. **Efectivo (por defecto)**
   - Agrega un producto y cobra como siempre: se muestran los billetes, el
     "Monto recibido" y el **CAMBIO**.
   - Al cobrar aparece el resumen con **Forma de pago: Efectivo**, el
     **Recibido** y el **Cambio a entregar**. El saldo **En caja** sube con el
     total.

2. **Tarjeta / Transferencia**
   - En "Forma de pago" elige **Tarjeta** (o **Transferencia**): desaparecen los
     billetes y el "Monto recibido"; aparece **"Referencia / últimos dígitos
     (opcional)"** y **COBRAR** queda habilitado de inmediato.
   - Anota una referencia (por ejemplo `AUTH-9931`) y cobra: el resumen muestra
     la forma de pago y la referencia, **sin cambio**, y **el saldo En caja NO
     cambia** (el cobro fue con la terminal/el banco, fuera del POS).

3. **Confirmación post-cobro**
   - El resumen ofrece **Imprimir ticket** (genera/abre el PDF) y **Nueva
     venta** (cierra el resumen y deja el carrito listo para la siguiente).
   - **Esc** o **Nueva venta** cierran el resumen.

4. **Corte de caja por método**
   - **Caja**: bajo el saldo aparece el "Efectivo esperado en cajón" y el
     desglose ("Ventas en Efectivo/Tarjeta/Transferencia" + "Total vendido").
   - Al **cerrar turno**, el resumen muestra el desglose por método, el efectivo
     esperado, el efectivo contado y la diferencia.

5. **Historial y ticket**
   - **Historial**: la venta con tarjeta/transferencia muestra el método (y la
     referencia); en efectivo, además el recibido y el cambio. Reimprime el
     ticket y verifica que la forma de pago aparece en el PDF.

6. **Validación automatizada**
   - `flutter test`: las 62 pruebas pasan, incluyendo el grupo "Formas de pago
     (Fase 2)" en `test/integration_test.dart` (efectivo suma al cajón; tarjeta
     no lo toca; transferencia guarda la referencia sin espacios; desglose del
     corte por método; `PosController` cobra con tarjeta sin monto recibido y
     vuelve a efectivo).

---

## 11. Estado de las tareas del plan de mejoras (Fases 1–4)

Auditoría del 2 de diciembre de 2026 sobre el plan de Fases 1–4. Marca lo ya
hecho, lo parcial y lo que falta; **no** duplica trabajo existente.

### Fase 1 — Flujo de venta y teclado — COMPLETA
1. Foco persistente del campo de código — hecho (`pos_screen.dart`: `_scanFocus`
   + `_requestScanFocus()` al iniciar, agregar, cobrar, limpiar, con `Esc` y tras
   pulsar botones).
2. Atajos de teclado — hecho (`CallbackShortcuts`): ↑/↓ (línea o sugerencias),
   `+`/`-` (cantidad), `Supr` (quitar), `F2`/`F3`/`F8`, `Enter` en "Monto
   recibido" cobra y `Esc` limpia el campo activo. (`F4` abre la cámara.)
3. Autocompletado por nombre/código (máx. 8, ↑/↓ + `Enter`, prioriza código
   exacto → prefijo → nombre) — hecho (`ProductRepository.search`).
4. Artículo "Varios" (`Ctrl+P` / `Ins`) — hecho.
5. Duplicado incrementa la cantidad de la línea — hecho (`PosController._addProduct`).

### Fase 2 — Validación del cobro
6. **Parcial.** Hecho: con el recibido menor al total, CAMBIO se muestra en rojo
   y aparece "Faltan $X" y COBRAR queda deshabilitado; con el recibido ≥ total,
   CAMBIO en verde; los botones de billetes **establecen** el monto (consistente
   con "Exacto"). **Falta:** el campo "Monto recibido" no restringe a solo
   números ni muestra el `$` (`lib/ui/widgets.dart`, `AmountField` usa
   `inputFormatters: const []`).
7. Método de pago Efectivo/Tarjeta/Transferencia (oculta billetes y cambio, y
   deja COBRAR directo) — **hecho**.
8. **Parcial.** Hecho: el resumen post-cobro muestra el "CAMBIO A ENTREGAR" en
   grande y se cierra con `Enter` (botón "Nueva venta" con autofocus) o `Esc`;
   el foco vuelve al campo de código. **Falta:** el cierre automático a los 3
   segundos (la especificación lo plantea como alternativa a `Enter`).
9. Deshacer al eliminar (SnackBar con "Deshacer") — **hecho**.

### Fase 3 — Funciones de "elevanta"
10. Ventas pendientes / varios tickets en pestañas (`F6`, persistencia) — **falta**.
11. **Parcial.** El aviso de existencia con color ya está dentro de cada línea
    ("· N disp.", naranja / rojo "Solo hay N" / "Sin existencia"); **falta** una
    columna dedicada.
12. Reimprimir último ticket / Ventas del día / Devoluciones desde Venta —
    **falta** (hoy viven en **Historial**: reimpresión, devoluciones y
    cancelaciones).
13. Asignar cliente (fiados/créditos) — **falta** (no existe modelo de clientes).

### Fase 4 — Diseño y legibilidad
14. **Parcial.** Hecho: `ListView.builder`, línea seleccionada resaltada,
    cantidad con stepper e importe alineado a la derecha. **Falta:** filas más
    altas, tamaños explícitos de 16–18 px y el código de barras en gris bajo el
    nombre.
15. Contraste ≥ 4.5:1 (botón "Agregar", botones deshabilitados, textos
    secundarios) — **falta** (sin ajustes explícitos; el tema usa
    `AppColors.muted`).
16. Menú lateral colapsado por defecto y recordar la preferencia — **falta**
    (hoy inicia extendido y no se guarda).
17. Iniciales/ícono cuando el producto no tiene foto — **falta** (la fila solo
    muestra la imagen si existe).
18. Ocultar el botón de cámara en escritorio (con opción en Ajustes) — **falta**
    (siempre visible).
19. Chip "En caja" clickeable para ir a Caja — **falta** (el `Chip` no tiene
    `onTap`).
20. Botón flotante circular de debug — **no aplica**: no hay FAB en Venta; el
    único `FloatingActionButton` es "Nuevo usuario" en Usuarios (funcional).

---

## 12. Cómo probar el apartado Reportes (auditoría de ganancias)

Conviene tener ventas registradas con **costo** (productos con costo capturado)
y alguna venta antigua **sin costo** para ver la nota.

1. **Abrir el apartado**
   - En la barra lateral, entra a **Reportes** (entre Historial y Respaldo).

2. **Selector de periodo**
   - Cambia entre **Hoy, Semana, Mes y Año**: las cards y las gráficas se
     recalculan. La leyenda superior muestra el rango y el periodo "antes".
   - Elige **Personalizado** y pulsa **Elegir fechas** para abrir el
     calendario de rango.

3. **Cards (con comparación)**
   - **Venta total**, **Utilidad**, **Ventas** y **Ticket promedio** muestran el
     valor del periodo y su variación (`+12%`/`-3%`) frente al periodo anterior;
     si no hay base previa, dice **"sin base previa"**.

4. **Gráficas**
   - **Venta vs. utilidad**: pasa el puntero por la línea para ver el tooltip;
     en Hoy se agrupa por hora, en Semana/Mes/Personalizado por día y en Año por
     mes.
   - **Formas de pago**: dona con porcentajes; al pasar el puntero se realza la
     sección y la leyenda muestra el importe y el %.
   - **Hora pico**: barras de las 24 horas del día.
   - **Más vendidos / Menos vendidos**: barras horizontales por unidades.
   - **Con existencia sin movimiento**: productos activos que usan inventario,
     tienen existencia y no vendieron en el periodo.

5. **Tabla de comparación**
   - La tabla **"Comparación con el periodo anterior"** muestra Actual / Anterior
     / Diferencia / Cambio % para venta total, utilidad, ventas y ticket promedio;
     la diferencia y el cambio se pintan en verde (sube) o rojo (baja).

6. **Valor del inventario a costo**
   - Al final aparece la card con el **valor total** (existencia × costo) y el
     **desglose por producto** de mayor valor. Si hay productos con existencia
     **sin costo**, se avisa que no se pueden valorar. Este dato es **actual** y
     no cambia al cambiar de periodo.

7. **Reglas contables**
   - Verifica que las ventas **canceladas** no aparecen y que una **devolución**
     reduce el importe de ese periodo.
   - Si hay ventas **sin costo** en el periodo, aparece una **nota** avisando el
     importe, y ese monto **no** se cuenta en la Utilidad.

8. **Validación automatizada**
   - `flutter test`: las 83 pruebas pasan, incluyendo el grupo `ReportRepository`
     y la lógica pura en `test/reports_test.dart` (rangos, tendencia, hora pico,
     ticket promedio, exclusión de canceladas, devoluciones, separación de líneas
     sin costo y valor del inventario a costo).
   - `flutter analyze`: sin errores ni advertencias nuevas (solo el aviso
     preexistente de `package:flutter/material.dart`).
