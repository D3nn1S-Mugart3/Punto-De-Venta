import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

void main() {
  final home = Platform.environment['APPDATA']!;
  final dbPath = '$home\\com.puntoventa\\punto_venta\\punto_venta.db';
  final db = sqlite3.open(dbPath);
  try {
    final version = db.select('PRAGMA user_version').first.values.first;
    stdout.writeln('user_version = $version');
    final cols = db
        .select('PRAGMA table_info(products)')
        .map((row) => row['name'])
        .toList();
    stdout.writeln('productos columns: ${cols.join(', ')}');
  } finally {
    db.close();
  }
}