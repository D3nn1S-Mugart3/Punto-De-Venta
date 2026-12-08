# punto_venta

# Punto de Venta

Aplicación de escritorio Flutter para administrar productos, vender con
escáner USB o cámara, controlar efectivo y consultar el historial de ventas.

## Ejecutar

```powershell
flutter pub get
flutter run -d windows
```

La base de datos se guarda localmente en
`%APPDATA%\com.puntoventa\punto_venta\punto_venta.db`.

Caja, Productos e Historial se actualizan automáticamente después de guardar
cambios. En Productos, el stock en rojo indica agotado; en naranja, de 1 a 5
unidades; y en verde, más de 5. El umbral actual está definido en el modelo de
producto.

En **Productos**, los filtros bajo el buscador muestran agotados, stock bajo o
suficiente; al desactivar el filtro se vuelve a mostrar todo el catálogo. El
selector permite cambiar entre lista y cuadrícula.

## Apertura y cierre de caja

1. En **Caja**, selecciona **Apertura** e ingresa el fondo inicial del turno.
2. Mientras el turno esté abierto, el sistema suma ventas e ingresos y resta
   retiros para calcular el saldo esperado. No se puede iniciar otra apertura.
3. Selecciona **Cerrar turno**, cuenta el efectivo físico e ingresa el monto.
   El diálogo compara el saldo esperado, lo contado y la diferencia.
4. Al confirmar, el cierre queda registrado y el saldo del cajón queda en cero;
   ya se puede abrir el turno siguiente.

Las ventas, ingresos y retiros requieren un turno abierto. Al actualizar desde
una versión anterior, el saldo existente se conserva como fondo de un turno
abierto para permitir cerrarlo sin perder efectivo registrado.

## Inventario, devoluciones y cancelaciones

En **Productos**, abre **Inventario** para registrar proveedores, entradas de
compra y ajustes por conteo. Las entradas guardan proveedor, cantidad, costo
unitario, motivo o factura y stock resultante. Los ajustes requieren motivo;
las ventas y devoluciones también aparecen en el historial de movimientos.

En **Historial**, abre una venta para devolver cantidades específicas o
cancelarla completa. Ambas acciones requieren motivo, reembolsan desde la caja
del turno abierto y reponen las existencias devueltas. No se puede devolver
más de lo vendido ni cancelar una venta que ya tenga devoluciones parciales.

Las entradas de compra actualizan inventario y costo registrado, pero todavía
no administran pagos a proveedores ni cuentas por pagar.

## Configuración del comercio

En **Configuración** puedes editar nombre, dirección, teléfono, correo,
identificación fiscal, moneda, tasa de impuesto y mensaje al pie del ticket.
El impuesto se puede marcar como incluido en los precios o sumarse al cobrar;
la tasa inicial es 0% y se aplica a ventas nuevas. Cada venta conserva su
subtotal e impuesto para que cambiar la configuración no altere las anteriores.

Las monedas disponibles incluyen MXN, USD, EUR, COP, ARS y CLP. Revisa la
moneda y el tratamiento fiscal aplicables a tu negocio antes de operar.

## Tema visual

La paleta, los colores semánticos y los radios de bordes están centralizados en
`lib/ui/app_theme.dart`. El verde identifica las acciones principales; azul,
ámbar y rojo se reservan para información, advertencias y errores. Los campos,
botones y paneles usan esquinas de 8 px.

La iconografía de la interfaz usa Lucide mediante el paquete
`lucide_icons_flutter` (`^4.0.5`), con un estilo lineal coherente en navegación,
ventas, caja, inventario, reportes y formularios. Para agregar iconos, importa
`package:lucide_icons_flutter/lucide_icons.dart` y utiliza `LucideIcons`.

## Respaldar y recuperar

1. Abre **Respaldo** y selecciona **Exportar respaldo**.
2. Guarda el archivo `.zip` en una memoria USB o una ubicación segura fuera del
   equipo. La copia contiene la base de datos y las fotos de los productos.
3. Para recuperar los datos, ejecuta la aplicación en el equipo nuevo, abre
   **Respaldo**, elige **Restaurar desde archivo** y selecciona ese `.zip`.
4. Confirma la operación. El respaldo reemplaza los productos, ventas y
   movimientos de caja existentes en esa instalación.

Haz copias periódicas y conserva más de una copia. Un respaldo guardado solo en
el mismo disco no protege frente a la pérdida o daño del equipo. La aplicación
no sube copias automáticamente a Internet.

Los respaldos se validan antes de restaurar. Si el archivo está dañado o no es
compatible, la restauración se cancela sin reemplazar los datos actuales.

## Pruebas

```powershell
flutter test
flutter analyze
```
