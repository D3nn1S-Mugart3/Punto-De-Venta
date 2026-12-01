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
- `flutter test`: 57 pruebas en verde, incluyendo `test/product_pricing_test.dart`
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
- Persistencia local en SQLite con migración de esquema (`schemaVersion` 9).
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
- **Pago en dólares y tipo de cambio**: captura de moneda extranjera, tipo de
  cambio configurable y cálculo del cambio en moneda local.
- **Comisión de tarjeta**: porcentaje o monto fijo que se suma o descuenta en
  pagos con tarjeta.
- **Transferencias, cheque, vales y pagos mixtos**: una venta puede combinar
  varios métodos; se registra el desglose por método.
- **Crédito a clientes**: ventas a crédito con saldo pendiente, abonos y
  seguimiento por cliente.
- Conservar en el historial y en el ticket el desglose por forma de pago.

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
- Reportes de utilidad y valor del inventario a costo.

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
- Reportes de ventas por fecha y productos más vendidos.
- Cuentas por pagar a proveedores (pagos, saldo pendiente y vencimientos).
- **Sincronización entre equipos** y cajas cuando haya varios empleados.
- Gestión de permisos por rol más detallada (por ejemplo, restringir acciones
  sensibles solo a administradores).

---

## 3. Orden sugerido

1. Impresión de ticket desde Ajustes (automática / manual / desactivada).
2. Formas de pago detalladas (efectivo, dólares/tipo de cambio, tarjeta con
   comisión, transferencias/cheque/vales, pagos mixtos).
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
     costo 0), mayoreo y descuento de inventario, más la migración v1→v9.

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
