# Guía de pruebas con hardware real

Documento de referencia para probar el Punto de Venta en un equipo real con
**escáner USB** y **cámara**, paso a paso, y para resolver los problemas más
comunes.

---

## 1. Antes de empezar

- La app ya compilada está en:
  `build\windows\x64\runner\Release\PuntoDeVenta.exe` (ejecutar el `.exe`
  junto con su carpeta `data` acompañante; no moverlo solo).
- En desarrollo se abre con `flutter run -d windows`.
- La app guarda sus datos localmente en:
  `%APPDATA%\com.puntoventa\punto_venta\punto_venta.db`
- Los tickets (PDF) se guardan en:
  `Documentos\Punto de Venta\tickets`

> Presupuesto de prueba: tener al menos 2 productos dados de alta en
> **Productos** (pestaña 3) con su código de barras, precio y existencias.

---

## 2. Arranque de turno, usuario y fondo de caja

Al abrir la aplicación lo primero es identificarse y abrir el turno.

1. Abre la app (`flutter run -d windows` o el `.exe`).
2. **Esperado:** aparece la pantalla **"Comenzar nuevo turno"** con el texto
   "Por favor, ingresa tu usuario para continuar", los campos **Usuario** y
   **Contraseña** y los botones **Acceder** y **Salir**.
3. **Primer ingreso:** escribe el usuario `admin` y la clave `12345` (la propia
   pantalla lo recuerda en un aviso) y presiona **Acceder**.
4. **Esperado:** aparece **"¿Efectivo inicial en Caja?"** con el campo de monto.
   Escribe el fondo con el que inicia el turno (por ejemplo `500`) y presiona
   **Comenzar turno**.
5. **Esperado:** entras al sistema y el cuadro **En caja** muestra el monto
   indicado.
6. Con credenciales incorrectas debe aparecer "Usuario o contraseña incorrectos."
   y no dejar entrar.

> **Salir** cierra la aplicación. Si la cierras con el turno todavía abierto
> aparece un cuadro que ofrece **cerrar turno** (pide el efectivo contado y
> calcula la diferencia antes de salir), **salir sin cerrar turno** o
> **cancelar**.

### Barra lateral colapsable

- En la parte superior izquierda hay un botón de **tres líneas**: al presionarlo
  la barra se reduce a solo iconos y el nombre de cada apartado aparece como
  aviso al pasar el puntero por encima.
- Al presionarlo de nuevo vuelve a mostrar los nombres.
- **Ajustes** queda separado al pie de la barra, debajo de las demás secciones.

---

## 3. Probar el escáner USB

El escáner USB debe estar en modo **teclado (HID)**. Esa es la configuración
de fábrica: el escáner "escribe" los dígitos del código y termina con **Enter**.

### Configuración del escáner (una sola vez)

1. Conecta el escáner por USB. Windows instalará controladores automáticamente.
2. Abre la app.
3. **En un campo de texto** (ej. buscar producto en la pestaña Productos),
   escanea un código. Deben aparecer **dígitos** (el código del producto)
   automáticamente.
4. Si el código aparece **sin Enter al final** (no se agrega al presionar
   "Agregar"), configura el escáner para agregar el sufijo "Enter" (CR). Cada
   marca usa un código de barras de configuración diferente; busca en el
   manual de tu escáner "sufijo CR/LF" o "enter suffix". Ejemplos habituales:
   - Honeywell/Codigo: agregar sufijo CR.
   - Zebra/Symbol: código `%SA` (CR) o `%SA01`.
   Usa el manual de tu modelo.

### Prueba 1 — Escanear y agregar producto

1. En la pestaña **Venta**, haz clic en el campo superior (o deja el foco ahí).
2. Escanea el código de un producto que ya exista.
3. **Esperado:** el artículo aparece en el carrito, con su nombre, precio y
   cantidad 1. Si hay un código desconocido, aparece el aviso
   "Producto no encontrado: …".
4. Escanea el **mismo** producto dos veces: la cantidad sube a 2.

### Prueba 2 — Cobrar con cambio

1. Con artículos en el carrito, ingresa el monto recibido:
   - Con el **teclado físico** en el campo "Monto recibido", o
   - con los **botones de billetes** ($20–$1000) o "Exacto", o
   - con el **teclado numérico en pantalla** (0–9, punto, borrar).
2. Revisa que **CAMBIO** muestre la cantidad correcta.
3. Presiona **COBRAR (F2)**.
4. **Esperado:** aparece un cartel con el cambio a entregar, se abre el ticket
   PDF, y el saldo **En caja** (arriba a la derecha) aumenta con el total.

> El escáner debe poder usarse en **toda la app**, no solo en Venta. Pruébalo
> escaneando en la pestaña Productos (busca) y en Caja (nota).

---

## 4. Probar la cámara

1. En la pestaña **Venta**, oprime el botón de cámara (o **F4**).
2. Permite el acceso a la cámara si Windows lo pide.
3. **Esperado:** aparece la vista previa con un marco rectangular.
4. Sostén un código de barras frente al cuadro (imagen bien iluminada, sin
   reflejos, enfocada).
   - Con "Automático" activado se captura solo cada ~1.3 segundos.
   - También puedes presionar **Escanear** manualmente.
5. **Esperado:** al leerlo, regresa a la venta con el producto agregado.

> La cámara en Windows depende del modelo de webcam. Si la cámara no logra
> leer por ser de baja resolución, agranda la impresión del código o acércate.

---

## 5. Prueba completa del flujo (recomendado)

1. Al abrir la app, inicia turno con el usuario `admin` y la clave `12345`, y
   registra el fondo inicial (por ejemplo `500`). Confirma que **En caja**
   muestra $500.00.
2. Pestaña **Productos**: da de alta 2 productos con código, precio y 10 de
   existencias.
3. Pestaña **Venta**: escanea uno dos veces y el otro una vez.
4. Ingresa $100.00 por los botones/teclado. Verifica el **cambio**.
5. **Cobrar**: confirma cartel de cambio, ticket PDF y saldo de caja.
6. Pestaña **Historial**: ve la venta, expande y presiona el icono de
   **impresora** para reimprimir el ticket.
7. Pestaña **Productos**: confirma que las existencias bajaron (10 → 7).

---

## 6. Verificar la migración del catálogo (paso 1: costos, granel y departamentos)

El paso 1 amplía el modelo de producto y migra la base al esquema v9; todavía no
cambia pantallas. Para comprobarlo con hardware real:

1. **Con una base existente** (por ejemplo, tu base de trabajo o un respaldo):
   abre la app normalmente.
2. **Esperado:** los productos anteriores siguen apareciendo en **Productos** con
   su precio y existencias; la migración no borra datos. En Venta se cobra igual
   que antes.
3. **Artículos "Varios"** (copias, impresiones): al cobrarlos ya **no** se
   descuenta inventario (igual que antes), y tampoco se registra un movimiento de
   inventario asociado.
4. Las etiquetas de costo, ganancia, stock mínimo, "Usa inventario", granel,
   departamento y mayoreo **aparecerán en el formulario de producto en el paso 2**;
   por ahora no se editan desde la interfaz.

> La validación principal de este paso es automatizada: `flutter test` debe pasar
> todas las pruebas (precio/ganancia, mayoreo, descuento de inventario y
> migración v1→v10).

---

## 7. Probar el formulario de producto (paso 2: costos, granel, departamentos)

En **Productos → Nuevo producto** (o editando uno existente) el diálogo ahora es
más ancho (~600 px) y con más campos.

1. **Costo, ganancia y precio conectados**
   - Costo `4.00` + ganancia `50` → precio `6.00` y el texto "Ganas $4.00 por
     pieza".
   - Cambia el precio a `8.00` → la ganancia sube a `100`.
   - Con precio `3.00` y costo `4.00` aparece el aviso rojo "El precio es menor o
     igual al costo…" y **aun así** se puede guardar.

2. **Usa inventario y stock mínimo**
   - Desmarca "Usa inventario" → desaparecen "Existencia" y "Stock mínimo".
   - Marca "Usa inventario" y captura "Existencia inicial" (al crear) y el
     "Stock mínimo" que alimentará el filtro "Stock bajo".

3. **Se vende (pieza / granel)**
   - El selector "Se vende" permite elegir **Por pieza** o **A granel**; por
     ahora la venta captura cantidades enteras en ambos casos (el granel decimal
     quedó pospuesto).

4. **Departamento y mayoreo**
   - "Departamento → ＋ Crear departamento…" da de alta uno y lo deja
     seleccionado.
   - "Precio de mayoreo (opcional)" guarda precio y cantidad mínima.

5. **Ajustar inventario al editar**
   - Edita un producto: "Existencia actual" es de solo lectura; usa **Ajustar
     inventario** (existencia nueva + motivo) y verifica el movimiento en
     **Inventario → Movimientos**.

6. **Validaciones y teclado**
   - Código y nombre son obligatorios; precio `0` no guarda.
   - Código repetido avisa `El código "…" ya lo usa el producto "…".`
   - **Enter** guarda, **Esc** cancela y el foco inicia en el código al crear.

---

## 8. Probar la lista de Productos (paso 3: ganancia % y filtros)

En **Productos**, tanto en vista de lista como de cuadrícula.

1. **Ganancia % (solo en Productos)**
   - Cada renglón/tarjeta muestra el nombre, el precio, la existencia y la
     **ganancia %**. En **Venta** esa información no se muestra.

2. **Stock bajo con el stock mínimo real**
   - Producto con "Stock mínimo" `3` y existencia `3` → **"Bajo: 3"** (naranja);
     existencia `4` → **"Stock: 4"** (verde); existencia `0` → **"Agotado"**.
   - El chip **"Stock bajo"** incluye ese producto; "Agotados" y "Suficiente"
     agrupan a los demás.

3. **Productos sin inventario**
   - Con "Usa inventario" desmarcado, el producto aparece como
     **"Sin inventario"** y **no** cuenta en ningún chip de stock (aunque su
     existencia sea 0).

4. **Filtro por departamento**
   - Con departamentos creados aparece el dropdown **Departamento** junto a los
     chips; elige uno y la lista y los conteos se limitan a él. Combínalo con la
     búsqueda y con un chip de stock.

---

## 9. Probar la existencia y el aviso en Venta (paso 4)

Con la caja abierta, en la pestaña **Venta**.

1. **Existencia en el autocompletado**
   - Teclea el prefijo del código de un producto que **usa inventario**: la
     sugerencia muestra `$X.XX · N disp.` (nunca el costo ni la ganancia).
   - Un producto **sin inventario** (ej. copias) muestra solo el precio.

2. **Existencia en la línea del ticket**
   - Junto al "$X c/u" aparece "· N disp.": **gris** normal, **naranja** al
     quedar en el stock mínimo o por debajo, y **rojo "Solo hay N"** ("Sin
     existencia" si es 0) cuando pides más de lo disponible.

3. **Aviso sin bloquear (por defecto)**
   - Con **Ajustes → Inventario → "Bloqueo estricto de existencias"** apagado,
     agrega más piezas que la existencia: aparece un aviso **naranja** y **sí**
     se permite continuar; al cobrar, la existencia queda en **negativo**.

4. **Bloqueo estricto (opcional)**
   - Activa el interruptor y guarda: la cantidad **no** sube más allá de la
     existencia (aviso **rojo**) y, si intentas cobrar de más, la venta se
     rechaza y no queda registrada.

5. **Productos sin inventario**
   - Con "Usa inventario" desmarcado, puedes vender cualquier cantidad aunque la
     existencia sea 0.

> Validación automatizada: `flutter test test/product_pricing_test.dart` incluye
> la sobreventa con existencia negativa, el bloqueo estricto y el grupo
> "Venta: aviso frente a bloqueo de existencias".

---

## 10. Probar las formas de pago y la confirmación post-cobro (Fase 2)

Con la caja abierta, en la pestaña **Venta**.

1. **Efectivo (método por defecto)**
   - Cobra un producto como siempre: verás los billetes, el "Monto recibido" y
     el **CAMBIO**.
   - Al cobrar aparece el resumen con **Forma de pago: Efectivo**, el
     **Recibido**, el **Cambio a entregar** y los botones **Imprimir ticket** y
     **Nueva venta**. El saldo **En caja** sube con el total.

2. **Tarjeta / Transferencia (cobro fuera del POS)**
   - Elige **Tarjeta** (o **Transferencia**) en "Forma de pago": desaparecen los
     billetes y el monto recibido; aparece **"Referencia / últimos dígitos
     (opcional)"** y **COBRAR** queda habilitado al instante.
   - Anota una referencia (por ejemplo `AUTH-9931`) y cobra.
   - **Esperado:** el resumen muestra la forma de pago y la referencia, **sin
     cambio**, y el saldo **En caja NO cambia** (el dinero se cobró con la
     terminal o el banco, no entró al cajón).

3. **Confirmación post-cobro**
   - **Imprimir ticket** genera/abre el PDF; **Nueva venta** cierra el resumen y
     deja el carrito listo. También puedes cerrar con **Esc**.

4. **Corte por forma de pago**
   - **Caja**: bajo el saldo aparecen el **"Efectivo esperado en cajón"** y el
     desglose **"Ventas en Efectivo/Tarjeta/Transferencia"** con el "Total
     vendido".
   - Al **cerrar turno** el resumen muestra el desglose por método, el efectivo
     esperado, el efectivo contado y la diferencia.

5. **Historial y ticket**
   - **Historial**: la venta muestra la forma de pago (y la referencia); en
     efectivo, además, el recibido y el cambio. Reimprime el ticket y comprueba
     que la forma de pago aparece en el PDF.

> Validación automatizada: `flutter test` corre el grupo "Formas de pago (Fase
> 2)" en `test/integration_test.dart` (efectivo suma al cajón; tarjeta no lo
> toca; transferencia guarda la referencia; desglose del corte por método y
> cobro con tarjeta desde el controlador).

---

## 11. Probar el apartado Reportes (auditoría de ganancias)

Necesitas ventas registradas (idealmente con productos que tengan **costo** y, si
es posible, alguna venta antigua **sin costo** para ver la nota).

1. **Abrir el apartado**
   - En la barra lateral, entra a **Reportes** (entre Historial y Respaldo).

2. **Selector de periodo y comparación**
   - Cambia entre **Hoy / Semana / Mes / Año** y observa cómo se recalculan las
     cards y las gráficas. Arriba se muestra el rango y el periodo "antes".
   - Elige **Personalizado** y usa **Elegir fechas** para abrir el calendario.

3. **Cards**
   - **Venta total**, **Utilidad**, **Ventas** y **Ticket promedio** con su
     variación (`+12%`/`-3%`); sin base previa muestra "sin base previa".

4. **Gráficas**
   - **Venta vs. utilidad** (pasa el puntero para el tooltip), **Formas de pago**
     (dona con %), **Hora pico** (24 barras) y los rankings **Más/Menos
     vendidos** y **Con existencia sin movimiento**.

5. **Tabla de comparación**
   - Bajo las cards, la tabla **"Comparación con el periodo anterior"** muestra
     Actual / Anterior / Diferencia / Cambio % (verde si sube, rojo si baja).

6. **Valor del inventario a costo**
   - Al final, la card muestra el **valor total** del inventario (existencia ×
     costo) y el **desglose** de los productos de mayor valor. Si hay productos
     con existencia **sin costo**, avisa que no se pueden valorar. Este dato es
     **actual** y no cambia con el periodo.

7. **Reglas contables**
   - Una venta **cancelada** no aparece; una **devolución** reduce el importe.
   - Si hay ventas **sin costo**, aparece una **nota** con el importe, y ese
     monto **no** se suma a la Utilidad.

> Validación automatizada: `flutter test` corre `test/reports_test.dart` (lógica
> pura de periodos/tendencia/hora pico y las agregaciones de `ReportRepository`:
> exclusión de canceladas, devoluciones, separación de líneas sin costo y valor
> del inventario a costo).
> Total de la suite: **83 pruebas**.

---

## 12. Solución de problemas

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| El escáner no hace nada al escanear | Modo de trabajo equivocado (RS-232/oem) o sin sufijo Enter | Configurar modo HID/teclado y sufijo Enter (sección 3). Probar primero tecleando un código manualmente |
| El código se escribe pero no agrega el producto | El escáner no manda Enter (o manda doble Enter) | Configurar sufijo CR/LF; si manda doble, el primer Enter agrega y el segundo puede vaciar el stock del código en el campo — probar con un solo sufijo |
| Se agrega el producto "solo" al escribir normal | El campo de monto o búsqueda tiene el foco y el escáner no está conectado | Verificar conexión; el escaneo global se ignora cuando un campo de texto tiene el foco (comportamiento intencional) |
| Las letras del teclado normal no agregan productos | Correcto: solo se agrega con Enter (tecleo manual) | Teclear el código y presionar "Agregar" o Enter |
| La cámara muestra pantalla negra o error | Webcam en uso por otra app / permisos / cámara sin soporte del plugin experimental | Cerrar otras apps con cámara; reiniciar la app; probar con otra webcam; usar el escáner USB como método principal |
| La cámara no lee (lenta o nunca) | Baja resolución, reflejos, código lejos | Iluminar el código, acercar la cámara, pantalla plana, desactivar fotografía automática y usar "Escanear" manual |
| No se abre el ticket al cobrar | Visor de PDF predeterminado no instalado | Instalar un visor de PDF (Edge, Adobe). El PDF siempre se guarda en Documentos\Punto de Venta\tickets |
| El ticket se abre pero no imprime | Configuración de impresora | Abrir el PDF e imprimir desde el visor; se puede configurar impresión en 80mm en la impresora |
| La app no abre (.exe solito) | Falta la carpeta `data` junto al exe | Mantener `PuntoDeVenta.exe` y su carpeta `data` juntos al copiar |
| El saldo de caja no coincide | Varias cajas/concurrentes o edición manual de la BD | El sistema es de una sola caja; verificar movimientos en la pestaña Caja |
| Cuadro "En caja" no se actualiza tras cobrar | Caso raro | Cambiar de pestaña y volver; al iniciar la app el saldo se lee de la BD |
| No puedo entrar con `admin` / `12345` | La base ya tiene usuarios (se cambió la clave o se creó otro administrador antes) | Pedir las credenciales vigentes al encargado; el usuario `admin`/`12345` solo se crea cuando todavía no existe ningún usuario |
| Al cerrar la ventana no aparece el cuadro del turno abierto | El turno ya está cerrado | Sin turno abierto la app cierra de inmediato; verificar en la pestaña **Caja** que exista un turno abierto |
| El cuadro de cierre no deja salir tras "Cerrar turno" | El efectivo contado tenía un formato inválido | Escribir el monto solo con números y punto decimal (ej. `1520.50`) y volver a intentar |

### Dónde ver los datos

- Base de datos: `%APPDATA%\com.puntoventa\punto_venta\punto_venta.db`
- Tickets: `Documentos\Punto de Venta\tickets`
- Registros de la venta en curso: pestaña **Historial**

---

## 13. Checklist final

- [ ] Al abrir la app aparece **"Comenzar nuevo turno"** pidiendo usuario.
- [ ] Se entra con `admin` / `12345` y se registra el **efectivo inicial**.
- [ ] Credenciales incorrectas muestran el aviso y no dejan entrar.
- [ ] El botón **Salir** cierra la aplicación.
- [ ] Al cerrar con turno abierto aparece el cuadro (cerrar turno / salir sin cerrar / cancelar).
- [ ] El botón de **tres líneas** colapsa la barra a solo iconos y **Ajustes** queda al pie.
- [ ] Escáner USB escribe el código en campos de texto.
- [ ] Escanear en **Venta** agrega productos y cantidades.
- [ ] Código desconocido muestra aviso.
- [ ] Botones de billetes y teclado numérico fijan el monto recibido.
- [ ] El **cambio** se calcula bien con montos exactos y con billetes.
- [ ] **Cobrar** muestra el resumen post-cobro, genera el PDF y suma a "En caja".
- [ ] Con **Tarjeta/Transferencia** se ocultan billetes y monto recibido, y el cajón **no** cambia.
- [ ] El resumen post-cobro ofrece **Imprimir ticket** y **Nueva venta**.
- [ ] **Caja** muestra el desglose por forma de pago y el efectivo esperado en cajón.
- [ ] **Historial** y ticket muestran la forma de pago (y la referencia).
- [ ] **Caja**: apertura da saldo; ingreso/retiro lo modifican.
- [ ] **Productos**: crear/editar/desactivar/eliminar; el stock baja al vender.
- [ ] Formulario de producto ancho, con costo/ganancia/precio conectados y "Ganas $X por pieza".
- [ ] "Usa inventario" oculta existencia/stock mínimo y el producto no descuenta inventario al vender.
- [ ] Crear departamento desde el formulario y guardar precio de mayoreo/cantidad mínima.
- [ ] Al editar, **Ajustar inventario** registra el movimiento con su motivo.
- [ ] El catálogo muestra la **ganancia %** (solo en Productos) y el estado de stock usa el **stock mínimo**.
- [ ] Los productos **sin inventario** no cuentan en los chips "Agotados"/"Stock bajo"/"Suficiente".
- [ ] El **filtro por departamento** acota la lista y los conteos.
- [ ] En **Venta**, el autocompletado muestra "· N disp." (sin costo ni ganancia).
- [ ] La línea del ticket colorea la existencia (gris/naranja/rojo "Solo hay N").
- [ ] Sin bloqueo estricto, vender de más **avisa** (naranja) y deja la existencia en negativo.
- [ ] Con "Bloqueo estricto de existencias" activado, no se puede vender de más.
- [ ] Los productos **sin inventario** nunca se limitan por existencia.
- [ ] **Historial** muestra la venta y reimprime el ticket.
- [ ] **Reportes**: el selector Hoy/Semana/Mes/Año/Personalizado recalcula cards y gráficas.
- [ ] **Reportes**: las cards muestran la comparación contra el periodo anterior.
- [ ] **Reportes**: con ventas sin costo aparece la nota y ese monto no infla la Utilidad.
- [ ] **Reportes**: la tabla de comparación muestra Actual / Anterior / Diferencia / Cambio %.
- [ ] **Reportes**: la card de valor del inventario a costo muestra el total y el desglose.
- [ ] **Cámara**: la vista previa se abre y lee un código correctamente.
- [ ] La app queda instalada junto con su carpeta `data`.