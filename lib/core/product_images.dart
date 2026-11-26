import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Copia una imagen seleccionada por el usuario a la carpeta interna de la
/// app y devuelve la ruta donde quedó guardada (o null si falló).
Future<String?> storeProductImage(String sourcePath) async {
  try {
    final source = File(sourcePath);
    if (!source.existsSync()) return null;

    final dir = Directory(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'product_images',
      ),
    );
    await dir.create(recursive: true);

    final ext = p.extension(source.path).toLowerCase();
    final target = p.join(
      dir.path,
      '${DateTime.now().millisecondsSinceEpoch}$ext',
    );
    await source.copy(target);
    return target;
  } catch (_) {
    return null;
  }
}

/// Elimina el archivo de imagen de un producto (mejor esfuerzo; nunca lanza).
Future<void> deleteProductImage(String? storedPath) async {
  if (storedPath == null || storedPath.isEmpty) return;
  try {
    final file = File(storedPath);
    if (file.existsSync()) await file.delete();
  } catch (_) {
    // La imagen puede no existir; no es un error relevante.
  }
}