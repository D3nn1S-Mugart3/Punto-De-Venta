import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_paths.dart';
import 'database.dart';
import 'product_images.dart';

class BackupService {
  BackupService({required AppDatabase database, Directory? productImagesDir})
    : _database = database,
      _productImagesDirOverride = productImagesDir;

  static const _format = 'punto_venta_backup';
  static const _formatVersion = 1;
  static const _requiredTables = [
    'products',
    'sales',
    'sale_items',
    'cash_transactions',
    'meta',
  ];
  static const _auditTables = [
    'suppliers',
    'inventory_movements',
    'sale_returns',
    'sale_return_items',
  ];

  final AppDatabase _database;
  final Directory? _productImagesDirOverride;

  Future<Uint8List> createBackup() async {
    final temporary = await Directory.systemTemp.createTemp('pv_backup_');
    final snapshotPath = p.join(temporary.path, 'database.sqlite');
    try {
      await _database.createSnapshot(snapshotPath);
      final snapshot = await _openAndValidateDatabase(snapshotPath);
      final archive = Archive();
      final snapshotBytes = await File(snapshotPath).readAsBytes();
      archive.addFile(
        ArchiveFile('database.sqlite', snapshotBytes.length, snapshotBytes),
      );

      final imageEntries = <String, String>{};
      try {
        final products = await snapshot.query(
          'products',
          columns: ['id', 'image_path'],
        );
        for (final product in products) {
          final stored = product['image_path'] as String?;
          if (stored == null || stored.isEmpty) continue;

          final resolved = resolveProductImagePath(
            stored,
            imagesDir: _productImagesDirOverride,
          );
          if (resolved == null) {
            throw FileSystemException(
              'Falta una imagen de producto; no se creó el respaldo.',
              stored,
            );
          }

          final productId = product['id'] as int;
          final extension = _safeExtension(resolved);
          final entryName = 'product_images/product_$productId$extension';
          final imageBytes = await File(resolved).readAsBytes();
          archive.addFile(
            ArchiveFile(entryName, imageBytes.length, imageBytes),
          );
          imageEntries['$productId'] = entryName;
        }
      } finally {
        await snapshot.close();
      }

      final manifest = {
        'format': _format,
        'formatVersion': _formatVersion,
        'schemaVersion': AppDatabase.schemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'images': imageEntries,
      };
      final manifestBytes = utf8.encode(jsonEncode(manifest));
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );

      final bytes = ZipEncoder().encode(archive);
      return Uint8List.fromList(bytes);
    } finally {
      await temporary.delete(recursive: true);
    }
  }

  Future<void> restoreBackup(Uint8List bytes) async {
    final decoded = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = <String, ArchiveFile>{
      for (final file in decoded.files)
        if (file.isFile) file.name: file,
    };
    final manifestFile = files['manifest.json'];
    final databaseFile = files['database.sqlite'];
    if (manifestFile == null || databaseFile == null) {
      throw const FormatException('El archivo no contiene un respaldo válido.');
    }

    final manifest = jsonDecode(utf8.decode(_fileBytes(manifestFile)));
    if (manifest is! Map<String, dynamic> ||
        manifest['format'] != _format ||
        manifest['formatVersion'] != _formatVersion ||
        manifest['schemaVersion'] is! int ||
        (manifest['schemaVersion'] as int) < 2 ||
        (manifest['schemaVersion'] as int) > AppDatabase.schemaVersion) {
      throw const FormatException(
        'El respaldo no es compatible con esta versión del sistema.',
      );
    }

    final rawImages = manifest['images'];
    if (rawImages is! Map<String, dynamic>) {
      throw const FormatException('El manifiesto de imágenes no es válido.');
    }

    final temporary = await Directory.systemTemp.createTemp('pv_restore_');
    final databasePath = p.join(temporary.path, 'database.sqlite');
    final createdImages = <File>[];
    var restored = false;
    try {
      await File(databasePath).writeAsBytes(_fileBytes(databaseFile));
      final source = await _openAndValidateDatabase(databasePath);
      late final Map<String, List<Map<String, Object?>>> tableRows;
      late final Map<String, String> restoredImagePaths;
      try {
        final availableTables = await source.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        );
        final tableNames = availableTables.map((row) => row['name']).toSet();
        tableRows = {
          for (final table in _requiredTables) table: await source.query(table),
          'cash_sessions': tableNames.contains('cash_sessions')
              ? await source.query('cash_sessions')
              : <Map<String, Object?>>[],
          for (final table in _auditTables)
            table: tableNames.contains(table)
                ? await source.query(table)
                : <Map<String, Object?>>[],
        };
        restoredImagePaths = await _restoreImages(
          rawImages,
          files,
          tableRows['products']!,
          createdImages,
        );
      } finally {
        await source.close();
      }

      final current = await _database.database;
      await current.transaction((transaction) async {
        await transaction.delete('sale_items');
        await transaction.delete('sale_return_items');
        await transaction.delete('sale_returns');
        await transaction.delete('sales');
        await transaction.delete('cash_transactions');
        await transaction.delete('cash_sessions');
        await transaction.delete('inventory_movements');
        await transaction.delete('suppliers');
        await transaction.delete('products');
        await transaction.delete('meta');

        for (final row in tableRows['products']!) {
          final product = Map<String, Object?>.of(row);
          final imagePath = restoredImagePaths['${product['id']}'];
          if (imagePath != null) product['image_path'] = imagePath;
          await transaction.insert('products', product);
        }
        for (final table in [
          'sales',
          'sale_items',
          'cash_transactions',
          'cash_sessions',
          'suppliers',
          'inventory_movements',
          'sale_returns',
          'sale_return_items',
          'meta',
        ]) {
          for (final row in tableRows[table]!) {
            await transaction.insert(table, row);
          }
        }
        if (tableRows['cash_sessions']!.isEmpty) {
          final balanceRows = await transaction.query(
            'meta',
            columns: ['value'],
            where: 'key = ?',
            whereArgs: ['cash_balance'],
            limit: 1,
          );
          final balance = balanceRows.isEmpty
              ? 0
              : int.tryParse(balanceRows.first['value'] as String) ?? 0;
          await transaction.insert('cash_sessions', {
            'opened_at': DateTime.now().toIso8601String(),
            'opening_cents': balance,
          });
        }
      });
      _database.notifyDataChanged();
      restored = true;
    } finally {
      if (!restored) {
        for (final image in createdImages) {
          if (await image.exists()) await image.delete();
        }
      }
      await temporary.delete(recursive: true);
    }
  }

  Future<Database> _openAndValidateDatabase(String path) async {
    final database = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final integrity = await database.rawQuery('PRAGMA integrity_check');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw const FormatException(
          'La base de datos del respaldo está dañada.',
        );
      }

      final versionRows = await database.rawQuery('PRAGMA user_version');
      final version = versionRows.first.values.first as int;
      if (version < 2 || version > AppDatabase.schemaVersion) {
        throw const FormatException(
          'La versión de la base de datos del respaldo no es compatible.',
        );
      }

      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = tables.map((row) => row['name']).toSet();
      if (!_requiredTables.every(names.contains)) {
        throw const FormatException(
          'Al respaldo le faltan tablas necesarias para restaurar los datos.',
        );
      }
      if (version >= 3 && !names.contains('cash_sessions')) {
        throw const FormatException(
          'Al respaldo le faltan sesiones de caja necesarias para restaurar.',
        );
      }
      if (version >= 4 && !_auditTables.every(names.contains)) {
        throw const FormatException(
          'Al respaldo le faltan tablas de auditoría necesarias para restaurar.',
        );
      }
      return database;
    } on Object {
      await database.close();
      rethrow;
    }
  }

  Future<Map<String, String>> _restoreImages(
    Map<String, dynamic> imageEntries,
    Map<String, ArchiveFile> files,
    List<Map<String, Object?>> products,
    List<File> createdImages,
  ) async {
    final productIds = products.map((product) => '${product['id']}').toSet();
    final result = <String, String>{};
    final targetDirectory = await _productImagesDirectory();
    await targetDirectory.create(recursive: true);

    for (final entry in imageEntries.entries) {
      if (!productIds.contains(entry.key) ||
          entry.value is! String ||
          !files.containsKey(entry.value)) {
        throw const FormatException('El respaldo tiene imágenes no válidas.');
      }
    }

    for (final product in products) {
      final productId = '${product['id']}';
      final originalPath = product['image_path'] as String?;
      final entryName = imageEntries[productId];
      if (originalPath == null || originalPath.isEmpty) {
        if (entryName != null) {
          throw const FormatException('El respaldo tiene imágenes huérfanas.');
        }
        continue;
      }
      if (!productIds.contains(productId) ||
          entryName is! String ||
          !entryName.startsWith('product_images/') ||
          p.basename(entryName) !=
              entryName.substring('product_images/'.length)) {
        throw const FormatException(
          'Falta una imagen referenciada por el respaldo.',
        );
      }
      final imageFile = files[entryName];
      if (imageFile == null) {
        throw const FormatException(
          'Falta una imagen referenciada por el respaldo.',
        );
      }

      final extension = _safeExtension(entryName);
      var target = File(
        p.join(
          targetDirectory.path,
          'restored_${DateTime.now().microsecondsSinceEpoch}_$productId$extension',
        ),
      );
      var suffix = 1;
      while (await target.exists()) {
        target = File(
          p.join(
            targetDirectory.path,
            'restored_${DateTime.now().microsecondsSinceEpoch}_${productId}_$suffix$extension',
          ),
        );
        suffix++;
      }
      await target.writeAsBytes(_fileBytes(imageFile));
      createdImages.add(target);
      // Se guarda solo el nombre del archivo, relativo a la carpeta de fotos.
      result[productId] = p.basename(target.path);
    }

    return result;
  }

  Future<Directory> _productImagesDirectory() async =>
      _productImagesDirOverride ?? await AppPaths.productImagesDir();

  static List<int> _fileBytes(ArchiveFile file) => file.content as List<int>;

  static String _safeExtension(String path) {
    final extension = p.extension(path).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension) ? extension : '';
  }
}
