import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Rutas de los datos de la aplicación.
///
/// Todo lo que el usuario genera (base de datos, fotos, respaldos y registros)
/// vive en `%APPDATA%\com.puntoventa\punto_venta` y **nunca** junto al
/// ejecutable ni dentro de la carpeta de instalación, para que sobreviva a las
/// actualizaciones.
///
/// La carpeta se calcula de forma explícita (no con el sufijo que agrega
/// [getApplicationSupportDirectory], que depende del resource del `.exe`) para
/// que cambiar el nombre del producto en `Runner.rc` no mueva ni pierda datos.
class AppPaths {
  AppPaths._();

  /// Carpeta de compañía dentro de `%APPDATA%`.
  static const companyFolder = 'com.puntoventa';

  /// Carpeta de producto dentro de `%APPDATA%`.
  static const productFolder = 'punto_venta';

  /// Nombre del archivo de base de datos en la ubicación definitiva.
  static const databaseFileName = 'punto_venta.db';

  /// Nombre del archivo que dejaban las versiones antiguas junto al ejecutable.
  static const legacyDatabaseFileName = 'punto_venta.db';

  /// Carpeta de respaldos automáticos creados antes de migrar.
  static const backupsFolderName = 'backups';

  /// Carpeta de registros (logs).
  static const logsFolderName = 'logs';

  /// Carpeta de fotos de productos.
  static const productImagesFolderName = 'product_images';

  /// Ruta raíz de datos (sincrónica, sin crear carpetas). Devuelve `null`
  /// fuera de Windows o si falta `APPDATA`.
  static String? rootPath() {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) return null;
    return p.join(appData, companyFolder, productFolder);
  }

  /// Ruta de la carpeta de fotos (sincrónica, sin crear carpetas). `null` si
  /// no hay carpeta de datos.
  static String? productImagesPath() {
    final root = rootPath();
    return root == null ? null : p.join(root, productImagesFolderName);
  }

  /// Carpeta raíz de datos; se crea si no existe.
  static Future<Directory> root() async {
    final path = rootPath();
    final Directory dir;
    if (path != null) {
      dir = Directory(path);
    } else {
      // Fuera de Windows (o sin la variable): se usa el directorio estándar.
      dir = await getApplicationSupportDirectory();
    }
    await dir.create(recursive: true);
    return dir;
  }

  /// Ruta completa del archivo de base de datos.
  static Future<String> databaseFile() async =>
      p.join((await root()).path, databaseFileName);

  /// Carpeta de respaldos automáticos previos a migraciones.
  static Future<Directory> backupsDir() async => _ensure(backupsFolderName);

  /// Carpeta de registros.
  static Future<Directory> logsDir() async => _ensure(logsFolderName);

  /// Carpeta de fotos de productos.
  static Future<Directory> productImagesDir() async =>
      _ensure(productImagesFolderName);

  static Future<Directory> _ensure(String folder) async {
    final dir = Directory(p.join((await root()).path, folder));
    await dir.create(recursive: true);
    return dir;
  }
}
