import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:punto_venta/core/database.dart';
import 'package:punto_venta/core/product_images.dart';
import 'package:sqlite3/sqlite3.dart';

/// Crea una base de datos con el esquema mínimo de una versión anterior a la
/// actual, para probar la migración sin depender de la app.
void _createLegacyDatabase(String path, int version, {String? imagePath}) {
  final raw = sqlite3.open(path);
  raw.execute('''
    CREATE TABLE products (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      barcode TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      price_cents INTEGER NOT NULL,
      stock INTEGER NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1,
      image_path TEXT,
      created_at TEXT NOT NULL
    )
  ''');
  raw.execute(
    'INSERT INTO products (barcode, name, price_cents, stock, active, '
    'image_path, created_at) VALUES (?, ?, ?, ?, 1, ?, ?)',
    ['P1', 'Con foto', 1000, 5, imagePath, '2026-01-01T00:00:00.000'],
  );
  raw.execute(
    'INSERT INTO products (barcode, name, price_cents, stock, active, '
    'image_path, created_at) VALUES (?, ?, ?, ?, 1, NULL, ?)',
    ['P2', 'Sin foto', 2000, 3, '2026-01-01T00:00:00.000'],
  );
  raw.execute('PRAGMA user_version = $version');
  raw.close();
}

void main() {
  test('migrar una base antigua respalda, conserva datos y vuelve relativa '
      'la ruta de la foto', () async {
    final dir = await Directory.systemTemp.createTemp('pv_mig_');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'old.db');
    final images = Directory(p.join(dir.path, 'product_images'));
    await images.create();
    final legacyImagePath = p.join(images.path, 'foto.webp');
    await File(legacyImagePath).writeAsBytes([1, 2, 3]);
    _createLegacyDatabase(path, 10, imagePath: legacyImagePath);

    final backups = Directory(p.join(dir.path, 'backups'));
    final db = AppDatabase.openAt(path, backupsDir: backups);
    await db.init();
    try {
      // Se creó un respaldo ANTES de migrar.
      final backupFiles = backups
          .listSync()
          .whereType<File>()
          .where((f) => p.basename(f.path).startsWith('pre_migracion_v10_'))
          .toList();
      expect(backupFiles, hasLength(1));

      final version = (await (await db.database).rawQuery(
        'PRAGMA user_version',
      )).first.values.first;
      expect(version, AppDatabase.schemaVersion);

      final rows = await (await db.database).rawQuery(
        'SELECT barcode, name, stock, image_path FROM products '
        'ORDER BY barcode',
      );
      expect(rows, hasLength(2)); // Los datos se conservan.
      expect(rows[0]['name'], 'Con foto');
      expect(rows[0]['stock'], 5);
      // La ruta absoluta se reduce al nombre del archivo.
      expect(rows[0]['image_path'], 'foto.webp');
      expect(
        resolveProductImagePath(
          rows[0]['image_path'] as String?,
          imagesDir: images,
        ),
        legacyImagePath,
      );
      expect(rows[1]['image_path'], isNull);
    } finally {
      await db.close();
    }
  });

  test('una base de una versión más nueva no se abre y avisa', () async {
    final dir = await Directory.systemTemp.createTemp('pv_mig_newer_');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'newer.db');
    _createLegacyDatabase(path, 99);

    final db = AppDatabase.openAt(
      path,
      backupsDir: Directory(p.join(dir.path, 'backups')),
    );
    await expectLater(
      db.init(),
      throwsA(
        predicate<Object>(
          (error) =>
              error is StateError && error.message.contains('más reciente'),
        ),
      ),
    );
  });

  test(
    'la foto se guarda como nombre y se resuelve sin lanzar error',
    () async {
      final dir = await Directory.systemTemp.createTemp('pv_img_');
      addTearDown(() => dir.delete(recursive: true));
      final source = File(p.join(dir.path, 'original.jpg'));
      await source.writeAsBytes([1, 2, 3, 4]);
      final images = Directory(p.join(dir.path, 'images'));

      final stored = await storeProductImage(source.path, imagesDir: images);
      expect(stored, isNotNull);
      expect(p.isAbsolute(stored!), isFalse);
      expect(p.basename(stored), stored);

      // El nombre se resuelve a la ruta real dentro de la carpeta de fotos.
      expect(resolveProductImagePath(stored, imagesDir: images), isNotNull);
      // Una ruta absoluta antigua sigue siendo válida.
      expect(
        resolveProductImagePath(source.path, imagesDir: images),
        isNotNull,
      );
      // Si la foto no existe, se devuelve null (la app muestra el ícono).
      expect(
        resolveProductImagePath('no_existe.jpg', imagesDir: images),
        isNull,
      );

      await deleteProductImage(stored, imagesDir: images);
      expect(File(p.join(images.path, stored)).existsSync(), isFalse);
    },
  );
}
