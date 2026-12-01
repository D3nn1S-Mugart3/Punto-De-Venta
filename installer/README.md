# Instalador de Punto de Venta

Genera un instalador profesional para Windows con **Inno Setup 6** a partir del
build de release de Flutter.

## Requisitos (en el equipo de desarrollo)

- **Flutter SDK** con soporte Windows.
- **Visual Studio** con la carga de trabajo *Desktop development with C++*
  (aportan el compilador y las DLL de Visual C++).
- **Inno Setup 6** — <https://jrsoftware.org/isdl.php>
  (también sirve `winget install JRSoftware.InnoSetup`).
- **PowerShell 5.1** o superior.

En el equipo destino **no hace falta nada**: las DLL de Visual C++ viajan
junto al ejecutable (copia local, sin permisos de administrador para ellas).

## Compilar el instalador

Desde la raíz del repositorio:

```powershell
.\build_installer.ps1
```

El script hace esto:

1. Lee la versión de `pubspec.yaml` (por ejemplo `1.0.0+1`) y usa `1.0.0`.
2. Ejecuta `flutter build windows --release`.
3. Copia las DLL de Visual C++ (`vcruntime140.dll`, `vcruntime140_1.dll`,
   `msvcp140.dll`, `msvcp140_1.dll`, `msvcp140_2.dll`) desde la carpeta de
   Visual Studio hacia el build de release.
4. Compila `installer\setup.iss` con `ISCC.exe`, pasando la versión con
   `/DMyAppVersion=<version>`.
5. Muestra la ruta del instalador generado.

### Opciones

| Opción | Para qué sirve |
| --- | --- |
| `-Clean` | Ejecuta `flutter clean` antes de compilar. |
| `-SkipBuild` | No recompila con Flutter; reutiliza el build existente (útil al iterar solo el instalador). |
| `-SkipVCRuntime` | No copia las DLL de VC++ (solo si el equipo destino ya tiene el Redistributable). |

La salida queda en `installer\output\PuntoDeVenta-Setup-<version>.exe`.

## El script del instalador (`setup.iss`)

- **AppId GUID fijo**: es lo que permite que una versión nueva se instale
  **encima** de la anterior en vez de quedar como una app distinta.
- **Variables de marca** al inicio del archivo (`MyAppName`, `MyAppVersion`,
  `MyAppPublisher`, `MyAppExeName`, `MyAppId`). Se pueden sobrescribir sin
  editar el archivo, por ejemplo:

  ```powershell
  ISCC /DMyAppVersion=1.2.3 installer\setup.iss
  ```

- Instala en `C:\Program Files\Punto de Venta` (todos los usuarios; requiere
  administrador), en **idioma español**, con accesos en **Escritorio** y
  **Menú Inicio**.
- **Cierra la aplicación** si está en ejecución antes de copiar archivos.
- **No crea la base de datos**: eso lo hace la aplicación al abrirse, en
  `%APPDATA%\com.puntoventa\punto_venta`.

> El archivo `.iss` está guardado en **ASCII** para que Inno Setup lo lea
> igual en cualquier equipo. Si lo editas con tildes o el signo `¿`, guárdalo
> como **UTF-8 con BOM**.

## Cómo probar

**Instalación limpia**

1. En una PC/VM sin la app y sin `%APPDATA%\com.puntoventa\punto_venta`,
   ejecuta `PuntoDeVenta-Setup-<version>.exe` (UAC → Sí).
2. Al terminar, comprueba los accesos en Escritorio y Menú Inicio.
3. Abre la app: debe crear `%APPDATA%\com.puntoventa\punto_venta\`
   (`punto_venta.db`, `logs\`, `backups\`).

**Actualización con datos existentes**

1. Con la app instalada y con datos (ventas, productos), ciérrala.
2. Ejecuta el instalador de la versión nueva (mismo AppId).
3. Debe instalar encima, sin volver a pedir la ubicación, y **sin tocar**
   `%APPDATA%`.
4. Al abrir la app, las migraciones pendientes crean primero una copia en
   `%APPDATA%\com.puntoventa\punto_venta\backups\` (`pre_migracion_vN_*.db`)
   y conservan las cinco más recientes. La base, las fotos, los respaldos y
   los registros permanecen bajo `%APPDATA%\com.puntoventa\punto_venta\`,
   aunque cambie el nombre visible del ejecutable.
5. Si se intenta abrir una base creada por una versión más reciente, la app
   muestra un aviso y no la modifica. Hay que instalar la versión actual o
   más nueva; no se recomienda volver a una versión anterior sobre la misma
   base.

La migración v11 convierte las rutas absolutas de fotos guardadas en la base
al nombre relativo del archivo. Las fotos existentes se conservan en
`product_images\`; los respaldos y restauraciones guardan las imágenes junto
con la base para poder recuperarlas en otra instalación.

**Desinstalación**

1. Configuración → Aplicaciones → Punto de Venta → Desinstalar.
2. Aparece una casilla **desmarcada** "Borrar tambien mis ventas, productos y
   respaldos":
   - **Sin marcarla**: se elimina solo la instalación; los datos se conservan.
   - **Marcándola**: pide una segunda confirmación (No por defecto) y, si
     aceptas, borra también `%APPDATA%\com.puntoventa\punto_venta`.
3. En modo silencioso (`/VERYSILENT`) **nunca** se borran datos.

> El desinstalador se ejecuta con permisos de administrador, por lo que la
> opción de borrar datos apunta al perfil del usuario que desinstala. Si en el
> equipo hay varios usuarios de Windows, cada uno tiene sus propios datos.

## Problemas comunes

- **`flutter build` falla al crear enlaces** en
  `windows\flutter\ephemeral\.plugin_symlinks\`: activa el **Modo para
  desarrolladores** de Windows (Configuración → Sistema → Para
  programadores) y vuelve a intentarlo. Si persiste, ejecuta
  `flutter clean` y reintenta.
- **No se encuentra `ISCC.exe`**: instala Inno Setup 6 o define la variable de
  entorno `INNO_SETUP_ISCC` con la ruta completa a `ISCC.exe`.
- **No se encuentra la carpeta de VC++ Redist**: instala en Visual Studio la
  carga de trabajo *Desktop development with C++*.
