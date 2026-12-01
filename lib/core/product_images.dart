import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_paths.dart';

/// Copia una imagen seleccionada por el usuario a la carpeta interna de fotos
/// y devuelve SOLO el nombre del archivo (ruta relativa a esa carpeta), o
/// `null` si falló.
///
/// Se guarda el nombre, no la ruta completa, para que mover la carpeta de
/// datos en el futuro no rompa las fotos.
Future<String?> storeProductImage(
  String sourcePath, {
  Directory? imagesDir,
}) async {
  try {
    final source = File(sourcePath);
    if (!source.existsSync()) return null;

    final dir = imagesDir ?? await AppPaths.productImagesDir();
    await dir.create(recursive: true);

    final ext = p.extension(source.path).toLowerCase();
    final name = '${DateTime.now().microsecondsSinceEpoch}$ext';
    await source.copy(p.join(dir.path, name));
    return name;
  } catch (_) {
    return null;
  }
}

/// Ruta absoluta de la foto indicada, o `null` si no se puede resolver o el
/// archivo no existe.
///
/// Acepta tanto el nombre de archivo (formato actual) como una ruta absoluta
/// (formato antiguo) por compatibilidad con datos ya guardados.
String? resolveProductImagePath(String? stored, {Directory? imagesDir}) {
  if (stored == null || stored.isEmpty) return null;

  final File file;
  if (p.isAbsolute(stored)) {
    file = File(stored);
  } else {
    final base = imagesDir?.path ?? AppPaths.productImagesPath();
    if (base == null) return null;
    file = File(p.join(base, stored));
  }
  return file.existsSync() ? file.path : null;
}

/// Elimina el archivo de imagen de un producto (mejor esfuerzo; nunca lanza).
/// Acepta un nombre de archivo o una ruta absoluta antigua.
Future<void> deleteProductImage(String? stored, {Directory? imagesDir}) async {
  if (stored == null || stored.isEmpty) return;
  try {
    final String path;
    if (p.isAbsolute(stored)) {
      path = stored;
    } else {
      final base = imagesDir?.path ?? AppPaths.productImagesPath();
      if (base == null) return;
      path = p.join(base, stored);
    }
    final file = File(path);
    if (file.existsSync()) await file.delete();
  } catch (_) {
    // La imagen puede no existir; no es un error relevante.
  }
}

/// Copia, UNA sola vez, las fotos que quedaron en la carpeta antigua (la que
/// deriva del nombre del ejecutable) hacia la carpeta de datos definitiva.
///
/// Nunca sobrescribe archivos que ya existan en el destino ni borra los
/// originales. Devuelve cuántas fotos se copiaron.
Future<int> copyLegacyProductImages() async {
  final targetPath = AppPaths.productImagesPath();
  if (targetPath == null) return 0;

  final Directory legacy;
  try {
    legacy = Directory(
      p.join(
        (await getApplicationSupportDirectory()).path,
        AppPaths.productImagesFolderName,
      ),
    );
  } catch (_) {
    return 0;
  }
  if (!legacy.existsSync()) return 0;
  if (p.equals(p.normalize(legacy.path), p.normalize(targetPath))) return 0;

  final target = Directory(targetPath);
  await target.create(recursive: true);

  var copied = 0;
  for (final entity in legacy.listSync()) {
    if (entity is! File) continue;
    final destination = File(p.join(target.path, p.basename(entity.path)));
    if (destination.existsSync()) continue; // No sobrescribir.
    await entity.copy(destination.path); // El original NO se borra.
    copied++;
  }
  return copied;
}
