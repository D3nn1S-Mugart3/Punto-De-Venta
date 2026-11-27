# Estado del proyecto Punto de Venta

Actualizado: 27 de noviembre de 2026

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
- Exportación de un respaldo ZIP con la base de datos y las fotos de productos.
- Restauración desde ZIP con validación de formato e integridad, confirmación antes de reemplazar datos y actualización de las pantallas.
- README con instrucciones para ejecutar, respaldar y recuperar los datos en otro equipo.
- Paleta y estilos globales centralizados en `lib/ui/app_theme.dart`, aplicados a la navegación, campos, botones, paneles y estados de la interfaz.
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
- Validación automatizada más reciente: `flutter analyze` no reporta errores (solo el aviso de deprecación de `package:flutter/material.dart` presente en todo el proyecto) y 34 de 35 tests pasan; el test del buscador de venta falla por una aserción de Flutter sobre `ListTile` ajena a estos cambios.

## Pendientes para operar con mayor seguridad

### Operación diaria

- **Métodos de pago adicionales** y pagos combinados si el negocio los requiere.
- **Descuentos** por producto o por venta, conservando el detalle en el historial y el ticket.
- **Reportes** de ventas por fecha y productos más vendidos. Para reportar utilidad hace falta registrar el costo de compra.
- **Cuentas por pagar a proveedores.** Las entradas guardan proveedor y costo unitario, pero aún no registran pagos, saldo pendiente ni vencimientos.

### Prioridad según el negocio

- Agregar categorías y tipos de artículo. Para servicios, como copias o impresiones, se requiere permitir ventas que no descuenten inventario; para productos por peso, cantidades fraccionarias.
- Incorporar sincronización entre equipos si habrá varios empleados o cajas. Ya existe el acceso con usuario administrador inicial, el arranque de turno, la administración de usuarios desde **Ajustes** (alta, clave, activar/desactivar y roles **Administrador**/**Empleado**) y la regla de al menos un administrador activo; falta sincronizar equipos y detallar permisos por rol (por ejemplo, restringir acciones sensibles a administradores).

## Límites actuales del respaldo

- El respaldo se crea manualmente desde la sección **Respaldo**; no hay programación automática.
- La aplicación no lo sube a la nube. Para protegerse contra daño o pérdida del equipo, hay que guardar el ZIP fuera de ese equipo y conservar copias periódicas.
- El archivo no está cifrado; debe guardarse en una ubicación protegida si contiene información sensible.
- Se probó la restauración en una base temporal mediante tests, pero todavía conviene hacer una prueba operativa restaurando una copia en otro equipo.

## Orden recomendado

1. Añadir pagos a proveedores/cuentas por pagar y reportes según las necesidades del negocio.
2. Añadir funciones específicas del rubro; dejar usuarios/sincronización para cuando se necesiten varias cajas o empleados.
