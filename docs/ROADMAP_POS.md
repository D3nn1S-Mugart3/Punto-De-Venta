# Roadmap y pendientes — Punto de Venta

Actualizado: 27 de noviembre de 2026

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
- Persistencia local en SQLite con migración de esquema (`schemaVersion` 7).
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
- Registrar **costo de compra** por producto (y por lote/entrada) para calcular
  **utilidad**.
- Métodos de costeo (por ejemplo costo promedio ponderado o PEPS).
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
