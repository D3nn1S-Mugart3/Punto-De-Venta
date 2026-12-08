# Estado del proyecto Punto de Venta

Actualizado: 8 de diciembre de 2026

## Funciones realizadas

- Catálogo de productos con código de barras, nombre, precio, existencias, estado activo/inactivo y foto.
- Búsqueda de productos por nombre o código.
- Carrito de venta con escáner USB tipo teclado y escaneo con cámara.
- Sugerencias de productos al teclear el prefijo del código de barras; permite seleccionar una coincidencia y conserva el ingreso del código completo con Enter.
- Cálculo del total, monto recibido y cambio para ventas en efectivo.
- Registro transaccional de ventas y artículos, descuento de existencias y movimiento de efectivo.
- Control básico de caja: apertura, ingresos, retiros, saldo e historial de movimientos.
- Caja por turno: apertura protegida, ventas y movimientos asociados al turno, cierre con saldo esperado, efectivo contado y diferencia; el saldo queda en cero y permite abrir el siguiente turno.
- Las instalaciones existentes conservan el saldo como fondo inicial de un turno abierto al migrar; los respaldos v2 se pueden restaurar con un turno legado.
- Historial de ventas con detalle de artículos y generación/reimpresión de tickets PDF.
- Persistencia local en SQLite y migración del esquema de base de datos.
- Actualización segura de datos (esquema v11): antes de una migración se guarda
  una copia de la base y se conservan las cinco más recientes; si la base es de
  una versión más nueva, la app informa que no puede abrirla. Las fotos se
  guardan en la carpeta estable de datos con rutas relativas, y los respaldos
  incluyen las imágenes para restaurarlas junto con la base.
- Exportación de un respaldo ZIP con la base de datos y las fotos de productos.
- Restauración desde ZIP con validación de formato e integridad, confirmación antes de reemplazar datos y actualización de las pantallas.
- README con instrucciones para ejecutar, respaldar y recuperar los datos en otro equipo.
- Paleta y estilos globales centralizados en `lib/ui/app_theme.dart`, aplicados a la navegación, campos, botones, paneles y estados de la interfaz.
- Iconografía renovada con Lucide (`lucide_icons_flutter` ^4.0.5): se reemplazaron los iconos Material por un conjunto lineal coherente en las pantallas de la aplicación.
- Validación de existencias al cobrar dentro de la transacción; una venta sin suficiente stock se revierte sin registrar venta, caja ni artículos.
- Rechazo de retiros superiores al saldo y de montos negativos; el diálogo muestra el error sin guardar un movimiento.
- Edición segura de fotos: quitar una imagen solo cambia el borrador; se borra el archivo anterior después de guardar el cambio.
- Caja, Productos e Historial se actualizan al confirmar cambios en la base de datos, sin pedir recarga manual.
- Indicadores de existencias: agotado en rojo (0), bajo en naranja (1–5), suficiente en verde (6 o más) y guía del umbral en azul.
- Filtros de catálogo por estado de stock, combinables con el buscador, y vistas de lista/cuadrícula; sin filtro activo se muestran todos los productos.
- Proveedores y auditoría de inventario para existencias iniciales, compras, ventas, devoluciones y ajustes con motivo.
- La eliminación de productos con stock registra también la baja de las existencias remanentes.
- Devoluciones parciales y cancelaciones totales desde el historial, con motivo, reembolso desde caja, reposición de stock y estado visible en la venta.
- Configuración del comercio: nombre y contacto, identificación fiscal, moneda, tasa/modo de impuesto y pie del ticket.
- Tickets con datos del comercio y desglose de subtotal/impuesto; ventas nuevas guardan el snapshot fiscal utilizado.
- Migración a esquema v5 y respaldos/restauraciones que incluyen auditoría y configuración.
- Arranque de turno con acceso de usuario: al abrir la aplicación aparece "Comenzar nuevo turno" con el texto "Por favor, ingresa tu usuario para continuar", los campos Usuario y Contraseña y los botones **Acceder** y **Salir** (Salir cierra la aplicación).
- Usuario administrador inicial `admin` con clave `12345`, indicado en pantalla para el primer ingreso. Las claves se guardan con hash SHA-256 en la tabla `users` (esquema v6) y los respaldos existentes migran creando ese usuario.
- Fondo inicial de caja: al validar el usuario la aplicación pregunta "¿Efectivo inicial en Caja?" y abre el turno con el monto indicado; si ya existe un turno abierto, se continúa con él sin volver a pedir el fondo.
- Confirmación al cerrar con turno abierto: al cerrar la ventana con un turno abierto se ofrece **cerrar turno** (pide el efectivo contado y calcula la diferencia antes de salir), **salir sin cerrar turno** o **cancelar**.
- Barra lateral colapsable: un botón de tres líneas en la parte superior la reduce a solo iconos (el nombre aparece como aviso al pasar el puntero) y la vuelve a expandir; **Ajustes** queda separado al pie de la barra.
- Configuración inicial del negocio (esquema v7): tabla/modelo con nombre, giro, contacto, identificación fiscal, moneda, impuesto, pie del ticket y bandera `isConfigured`.
- Asistente de primera ejecución: si el comercio no está configurado se pide configurarlo antes del login; las instalaciones existentes se marcan configuradas automáticamente al migrar.
- Gestión de usuarios y empleados desde **Ajustes**: alta, edición, activar/desactivar y roles **Administrador**/**Empleado**, con contraseñas hasheadas SHA-256 y la regla de conservar siempre al menos un administrador activo.
- Documento de roadmap en `docs/ROADMAP_POS.md` con el estado actual y los pendientes (apertura de caja, impresión de ticket y formas de pago avanzadas).
- Apertura de caja automática al cobrar: si no hay turno abierto, la caja se abre sola (con saldo en cero) al cobrar. Se activa o desactiva desde **Ajustes → Caja** con el interruptor "Abrir caja automáticamente al cobrar".
- La vista del catálogo (lista o cuadrícula) en **Productos** se recuerda entre sesiones; al cerrar y reabrir la aplicación se conserva la última vista elegida.
- Modelo de producto ampliado (esquema v9): costo de compra (`cost_cents`), porcentaje de ganancia sobre el costo (`profit_percent`, default 20), stock mínimo (`min_stock`), uso de inventario (`uses_inventory`), venta a granel (`sells_by_weight`), departamento (`department_id`) y mayoreo (`wholesale_price_cents`, `wholesale_min_quantity`). Los productos existentes migran con valores por defecto sin perder datos.
- Tabla `departments` (categorías) con CRUD mínimo (`DepartmentRepository`: alta, renombrar, activar/desactivar, borrar dejando sin departamento a sus productos), creada en el esquema v9.
- Cálculos de dinero centralizados en la clase pura `Pricing` (en `lib/models.dart`): precio a partir de costo y ganancia, porcentaje de ganancia a partir del precio, utilidad por pieza y aplicación automática del precio de mayoreo según la cantidad. Todo con enteros (centavos), sin `double`.
- Detalle de venta con costo unitario (`sale_items.unit_cost_cents`): cada venta guarda el costo vigente del producto **al momento de la venta**, para que la utilidad de ventas pasadas no cambie si el costo se edita después.
- El cobro (`completeSale`) solo descuenta existencias y registra el movimiento de inventario cuando el producto tiene `uses_inventory = true`; los servicios y los artículos "Varios" no afectan el inventario.
- **Formulario de producto ampliado (paso 2):** el diálogo de alta/edición ahora mide ~600 px de ancho, con costo, "Ganancia sobre costo (%)" y precio de venta conectados entre sí (cambiar el costo o la ganancia recalcula el precio; cambiar el precio recalcula la ganancia; sin bucles gracias a una bandera de sincronización). Bajo el precio se muestra "Ganas $X por pieza" o, si el precio no cubre el costo, un aviso rojo "El precio es menor o igual al costo: pierdes $X por pieza" (no bloquea el guardado).
- El formulario incluye: casilla "Usa inventario" (al desmarcarla se ocultan la existencia y el stock mínimo y el producto no descuenta ni valida existencias), campo "Stock mínimo", selector "Se vende" (Por pieza / A granel), dropdown "Departamento" con opción "＋ Crear departamento…" que da de alta el departamento al vuelo, sección colapsable "Precio de mayoreo (opcional)" con precio de mayoreo y cantidad mínima, y casilla "Producto activo".
- Al **editar** un producto, la existencia es de solo lectura y se cambia con el botón **Ajustar inventario**, que pide la existencia nueva y el motivo y lo registra como movimiento en el historial de inventario; al **crear** sí se captura la "Existencia inicial".
- Validaciones del formulario: código y nombre obligatorios, precio > 0, costo/stock/stock mínimo no negativos, mayoreo > 0 y cantidad mínima > 0; el código duplicado se rechaza indicando el nombre del producto que ya lo usa. Teclado: **Enter** guarda, **Esc** cancela (`CallbackShortcuts`) y el foco inicial va al código al crear.
- **Lista de Productos con ganancia % y filtros por stock mínimo/departamento (paso 3):** cada renglón (y cada tarjeta de la cuadrícula) muestra nombre, precio, existencia y la **ganancia %** (solo en esta pantalla). El estado de stock ahora se calcula por producto con su **stock mínimo** (`min_stock`): _agotado_ = existencia 0, _bajo_ = `0 < existencia ≤ stock mínimo`, _suficiente_ = por encima del mínimo; y los productos con `usa_inventario = false` aparecen como "Sin inventario" y **quedan fuera** de los filtros y de sus conteos.
- El catálogo suma un **filtro por departamento** (dropdown "Departamento", se muestra cuando ya hay departamentos) que se combina con el buscador y los chips "Agotados"/"Stock bajo"/"Suficiente"; los conteos de los chips respetan el departamento seleccionado.
- **Existencia visible en la venta y aviso de sobreventa (paso 4):** el autocompletado de **Venta** ya no muestra el costo ni la ganancia; cada producto que usa inventario aparece con su precio y "**· N disp.**". En cada línea del ticket, junto al "$X c/u", se agrega la existencia disponible con color: **gris** (normal), **naranja** cuando el restante quedaría en el stock mínimo o por debajo, y **rojo "Solo hay N"** (o "Sin existencia") cuando la cantidad pedida supera lo disponible.
- Al agregar o aumentar un producto cuya cantidad supera la existencia, la venta **avisa sin bloquear** (aviso naranja "Atención: … solo tiene N disponibles y se venderán M") y permite continuar; la existencia puede quedar en negativo. Con el interruptor **"Bloqueo estricto de existencias"** activado en **Ajustes → Inventario** (apagado por defecto), la venta sí impide cobrar más piezas que las disponibles.
- En el cobro (`completeSale`) el descuento de existencias ocurre solo si el producto tiene `uses_inventory = true`; con bloqueo estricto la venta falla y se revierte si no alcanza la existencia, y sin bloqueo se descuenta igual aunque la existencia quede negativa. El detalle de cada venta sigue guardando el `unit_cost_cents` vigente.
- Nota de alcance: las cantidades de los productos **a granel** siguen siendo enteras por ahora (se pospuso el granel decimal para evitar una migración amplia del esquema); el selector "Se vende: A granel" ya existe en el producto pero la venta todavía captura piezas enteras.
- **Formas de pago (esquema v10):** cada venta guarda su método — **Efectivo**, **Tarjeta** o **Transferencia** — en `sales.payment_method`, con una referencia opcional (`payment_reference`) para tarjeta/transferencia. **Solo el efectivo** suma al saldo del cajón y al "En caja"; tarjeta y transferencia se cobran fuera del POS y se registran como cobro exacto (sin cambio). Las ventas existentes migran como efectivo. No hay integración con APIs de pago: el POS solo registra el método.
- **Cobro por método (Venta):** con Efectivo se muestran los billetes y el "Monto recibido" (con el cambio); con Tarjeta/Transferencia se ocultan y solo se captura la "Referencia / últimos dígitos (opcional)", quedando COBRAR habilitado al instante (el recibido equivale al total).
- **Confirmación post-cobro:** al cobrar se abre un resumen con Total, Forma de pago, Referencia (si la hay), Recibido y Cambio (solo en efectivo) y los botones **Imprimir ticket** y **Nueva venta**.
- **Corte de caja por forma de pago:** la vista de **Caja** y el **cierre de turno** muestran las ventas desglosadas por método ("Ventas en Efectivo/Tarjeta/Transferencia" + "Total vendido") y el "Efectivo esperado en cajón" por separado.
- El **ticket PDF** y el **Historial** muestran la forma de pago y la referencia; en efectivo, además, el recibido y el cambio.
- **Reportes (auditoría de ganancias):** nuevo apartado en la barra lateral (entre Historial y Respaldo) con selector de periodo **Hoy / Semana / Mes / Año / Personalizado** y comparación contra el periodo anterior. Muestra cards de **Venta total**, **Utilidad**, **# de ventas** y **Ticket promedio**, y gráficas (fl_chart) de línea **Venta vs. Utilidad**, dona por **forma de pago**, barras de **Hora pico**, ranking de **Más/Menos vendidos** y productos **con existencia sin movimiento**.
- La **utilidad = venta − costo** se calcula con el costo histórico del artículo (`sale_items.unit_cost_cents`); el costo y la utilidad se muestran **solo** en Reportes, nunca en la pantalla de Venta. Se excluyen las ventas **canceladas** y se restan las **devoluciones** (`quantity - returned_quantity`).
- **Reportes** incluye además una **tabla de comparación** (Actual / Anterior / Diferencia / Cambio %) para venta total, utilidad, ventas y ticket promedio, y una card de **valor del inventario a costo** (existencia × costo, con desglose por producto y aviso de productos con existencia sin costo).
- Las ventas **sin costo registrado** (productos antiguos) se separan del cálculo y se avisan con una nota, para **no inflar** la utilidad. Las agregaciones se hacen en SQL (`GROUP BY`) y todo el dinero se maneja en centavos enteros.
- Validación automatizada más reciente: `flutter analyze --no-fatal-infos` no reporta errores (quedan avisos informativos de APIs obsoletas de Flutter) y las **86 pruebas** pasan (incluye precios/mayoreo/descuento de inventario y el aviso vs. bloqueo de existencias en `test/product_pricing_test.dart`, la migración v1→v10 y las formas de pago de la Fase 2 en `test/integration_test.dart`, los filtros de catálogo en `test/widget_test.dart` y `test/reports_test.dart` con la lógica de periodos y las agregaciones del apartado Reportes).

## Pasos de "costos, granel y departamentos": qué falta

Los pasos 1 (modelo y migración), 2 (formulario de producto), 3 (lista de Productos) y 4 (existencia y aviso de sobreventa en Venta) están terminados. Las siguientes tareas del plan aún **no** están hechas y se abordarán en pasos posteriores:

- **Granel decimal (parte del paso 4, pospuesta):** el selector "Se vende: A granel" ya existe en el producto, pero la venta todavía captura cantidades enteras. Habilitar cantidades fraccionarias requiere cambiar el tipo de `products.stock`, `inventory_movements.quantity_delta` y `sale_items.quantity` (hoy enteros), por lo que se decidió posponerlo.
- **Costo al resurtir (paso 5):** actualizar el costo del producto ("último costo") con el "Costo de esta compra" al registrar una entrada de inventario.

## Funciones realizadas anteriormente (documentadas tarde)

- Corrección del arnés de pruebas del escáner (`test/scan_bar_typing_test.dart`): se agregó el `Provider` de `SessionController` que faltaba; antes hacía fallar la prueba.
- Corrección de `ListTile` con `selectedTileColor` sin un ancestro `Material`: se envolvió en `Material(type: MaterialType.transparency)`, lo que resolvió el aviso/fallo de Flutter en las listas con selección.

## Pendientes para operar con mayor seguridad

### Operación diaria

- **Métodos de pago:** ya están **Efectivo**, **Tarjeta** y **Transferencia** (un solo método por venta, ver arriba). Quedan para después: **pagos mixtos** (varios métodos en una venta), **pago en dólares con tipo de cambio**, **comisión de tarjeta** y **crédito a clientes**.
- **Descuentos** por producto o por venta, conservando el detalle en el historial y el ticket.
- **Reportes** de ventas por fecha y productos más vendidos. El costo de compra ya se registra por producto y por venta (`unit_cost_cents`), pero todavía faltan los reportes de utilidad y valor del inventario.
- **Cuentas por pagar a proveedores.** Las entradas guardan proveedor y costo unitario, pero aún no registran pagos, saldo pendiente ni vencimientos.

### Prioridad según el negocio

- Categorías por **departamento** (paso 1: tabla `departments` con CRUD; paso 2: alta rápida desde el formulario de producto; paso 3: filtro por departamento en la lista de Productos). Las ventas que no descuentan inventario se configuran con "Usa inventario" y la venta ya muestra la existencia y avisa (o bloquea) la sobreventa; queda pendiente habilitar la venta con cantidades fraccionarias (granel decimal).
- Incorporar sincronización entre equipos si habrá varios empleados o cajas. Ya existe el acceso con usuario administrador inicial, el arranque de turno, la administración de usuarios desde **Ajustes** (alta, clave, activar/desactivar y roles **Administrador**/**Empleado**) y la regla de al menos un administrador activo; falta sincronizar equipos y detallar permisos por rol (por ejemplo, restringir acciones sensibles a administradores).

## Límites actuales del respaldo

- El respaldo se crea manualmente desde la sección **Respaldo**; no hay programación automática.
- La aplicación no lo sube a la nube. Para protegerse contra daño o pérdida del equipo, hay que guardar el ZIP fuera de ese equipo y conservar copias periódicas.
- El archivo no está cifrado; debe guardarse en una ubicación protegida si contiene información sensible.
- Se probó la restauración en una base temporal mediante tests, pero todavía conviene hacer una prueba operativa restaurando una copia en otro equipo.

## Orden recomendado

1. Añadir pagos a proveedores/cuentas por pagar y reportes según las necesidades del negocio.
2. Añadir funciones específicas del rubro; dejar usuarios/sincronización para cuando se necesiten varias cajas o empleados.
