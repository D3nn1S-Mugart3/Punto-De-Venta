# Estado del proyecto Punto de Venta

Actualizado: 3 de noviembre de 2026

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
- Validación automatizada más reciente: 35 tests pasan y `flutter analyze` no reporta problemas.

## Pendientes para operar con mayor seguridad

### Operación diaria

- **Métodos de pago adicionales** y pagos combinados si el negocio los requiere.
- **Descuentos** por producto o por venta, conservando el detalle en el historial y el ticket.
- **Reportes** de ventas por fecha y productos más vendidos. Para reportar utilidad hace falta registrar el costo de compra.
- **Cuentas por pagar a proveedores.** Las entradas guardan proveedor y costo unitario, pero aún no registran pagos, saldo pendiente ni vencimientos.

### Prioridad según el negocio

- Agregar categorías y tipos de artículo. Para servicios, como copias o impresiones, se requiere permitir ventas que no descuenten inventario; para productos por peso, cantidades fraccionarias.
- Incorporar usuarios y permisos, y sincronización entre equipos, si habrá varios empleados o cajas.

## Límites actuales del respaldo

- El respaldo se crea manualmente desde la sección **Respaldo**; no hay programación automática.
- La aplicación no lo sube a la nube. Para protegerse contra daño o pérdida del equipo, hay que guardar el ZIP fuera de ese equipo y conservar copias periódicas.
- El archivo no está cifrado; debe guardarse en una ubicación protegida si contiene información sensible.
- Se probó la restauración en una base temporal mediante tests, pero todavía conviene hacer una prueba operativa restaurando una copia en otro equipo.

## Orden recomendado

1. Añadir pagos a proveedores/cuentas por pagar y reportes según las necesidades del negocio.
2. Añadir funciones específicas del rubro; dejar usuarios/sincronización para cuando se necesiten varias cajas o empleados.
