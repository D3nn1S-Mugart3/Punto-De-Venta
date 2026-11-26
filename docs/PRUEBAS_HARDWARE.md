# Guía de pruebas con hardware real

Documento de referencia para probar el Punto de Venta en un equipo real con
**escáner USB** y **cámara**, paso a paso, y para resolver los problemas más
comunes.

---

## 1. Antes de empezar

- La app ya compilada está en:
  `build\windows\x64\runner\Release\punto_venta.exe` (ejecutar el `.exe`
  junto con su carpeta `data` acompañante; no moverlo solo).
- En desarrollo se abre con `flutter run -d windows`.
- La app guarda sus datos localmente en:
  `%APPDATA%\com.puntoventa\punto_venta\punto_venta.db`
- Los tickets (PDF) se guardan en:
  `Documentos\Punto de Venta\tickets`

> Presupuesto de prueba: tener al menos 2 productos dados de alta en
> **Productos** (pestaña 3) con su código de barras, precio y existencias.

---

## 2. Probar el escáner USB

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

## 3. Probar la cámara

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

## 4. Prueba completa del flujo (recomendado)

1. Pestaña **Caja**: haz una **Apertura** (por ejemplo $500) y confirma que
   **En caja** muestra $500.00.
2. Pestaña **Productos**: da de alta 2 productos con código, precio y 10 de
   existencias.
3. Pestaña **Venta**: escanea uno dos veces y el otro una vez.
4. Ingresa $100.00 por los botones/teclado. Verifica el **cambio**.
5. **Cobrar**: confirma cartel de cambio, ticket PDF y saldo de caja.
6. Pestaña **Historial**: ve la venta, expande y presiona el icono de
   **impresora** para reimprimir el ticket.
7. Pestaña **Productos**: confirma que las existencias bajaron (10 → 7).

---

## 5. Solución de problemas

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| El escáner no hace nada al escanear | Modo de trabajo equivocado (RS-232/oem) o sin sufijo Enter | Configurar modo HID/teclado y sufijo Enter (sección 2). Probar primero tecleando un código manualmente |
| El código se escribe pero no agrega el producto | El escáner no manda Enter (o manda doble Enter) | Configurar sufijo CR/LF; si manda doble, el primer Enter agrega y el segundo puede vaciar el stock del código en el campo — probar con un solo sufijo |
| Se agrega el producto "solo" al escribir normal | El campo de monto o búsqueda tiene el foco y el escáner no está conectado | Verificar conexión; el escaneo global se ignora cuando un campo de texto tiene el foco (comportamiento intencional) |
| Las letras del teclado normal no agregan productos | Correcto: solo se agrega con Enter (tecleo manual) | Teclear el código y presionar "Agregar" o Enter |
| La cámara muestra pantalla negra o error | Webcam en uso por otra app / permisos / cámara sin soporte del plugin experimental | Cerrar otras apps con cámara; reiniciar la app; probar con otra webcam; usar el escáner USB como método principal |
| La cámara no lee (lenta o nunca) | Baja resolución, reflejos, código lejos | Iluminar el código, acercar la cámara, pantalla plana, desactivar fotografía automática y usar "Escanear" manual |
| No se abre el ticket al cobrar | Visor de PDF predeterminado no instalado | Instalar un visor de PDF (Edge, Adobe). El PDF siempre se guarda en Documentos\Punto de Venta\tickets |
| El ticket se abre pero no imprime | Configuración de impresora | Abrir el PDF e imprimir desde el visor; se puede configurar impresión en 80mm en la impresora |
| La app no abre (.exe solito) | Falta la carpeta `data` junto al exe | Mantener `punto_venta.exe` y su carpeta `data` juntos al copiar |
| El saldo de caja no coincide | Varias cajas/concurrentes o edición manual de la BD | El sistema es de una sola caja; verificar movimientos en la pestaña Caja |
| Cuadro "En caja" no se actualiza tras cobrar | Caso raro | Cambiar de pestaña y volver; al iniciar la app el saldo se lee de la BD |

### Dónde ver los datos

- Base de datos: `%APPDATA%\com.puntoventa\punto_venta\punto_venta.db`
- Tickets: `Documentos\Punto de Venta\tickets`
- Registros de la venta en curso: pestaña **Historial**

---

## 6. Checklist final

- [ ] Escáner USB escribe el código en campos de texto.
- [ ] Escanear en **Venta** agrega productos y cantidades.
- [ ] Código desconocido muestra aviso.
- [ ] Botones de billetes y teclado numérico fijan el monto recibido.
- [ ] El **cambio** se calcula bien con montos exactos y con billetes.
- [ ] **Cobrar** muestra el cartel de cambio, genera el PDF y suma a "En caja".
- [ ] **Caja**: apertura da saldo; ingreso/retiro lo modifican.
- [ ] **Productos**: crear/editar/desactivar/eliminar; el stock baja al vender.
- [ ] **Historial** muestra la venta y reimprime el ticket.
- [ ] **Cámara**: la vista previa se abre y lee un código correctamente.
- [ ] La app queda instalada junto con su carpeta `data`.