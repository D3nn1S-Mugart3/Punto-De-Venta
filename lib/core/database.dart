import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models.dart';
import 'password.dart';

/// Resultado de completar una venta de forma atómica.
class SaleResult {
  const SaleResult({
    required this.saleId,
    required this.subtotalCents,
    required this.taxCents,
    required this.totalCents,
    required this.paidCents,
    required this.changeCents,
    required this.balanceAfterCents,
    required this.paymentMethod,
    this.paymentReference,
  });

  final int saleId;
  final int subtotalCents;
  final int taxCents;
  final int totalCents;
  final int paidCents;
  final int changeCents;
  final int balanceAfterCents;
  final PaymentMethod paymentMethod;

  /// Folio o últimos dígitos anotados en tarjeta/transferencia.
  final String? paymentReference;
}

class AppDataChanges extends ChangeNotifier {
  void notifyChanged() => notifyListeners();
}

/// Acceso centralizado a SQLite (FFI para escritorio).
class AppDatabase {
  static const schemaVersion = 10;

  /// Credenciales del usuario administrador creado en la primera ejecución.
  static const defaultAdminUsername = 'admin';
  static const defaultAdminPassword = '12345';

  AppDatabase._({this.overridePath});
  static final AppDatabase instance = AppDatabase._();

  /// Ruta alternativa al archivo de BD; la usa el modo de pruebas.
  final String? overridePath;

  Database? _db;
  final dataChanges = AppDataChanges();

  void notifyDataChanged() => dataChanges.notifyChanged();

  /// Crea una instancia sobre una ruta específica (para pruebas).
  static AppDatabase openAt(String path) => AppDatabase._(overridePath: path);

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    await init();
    return _db!;
  }

  Future<void> init() async {
    if (_db != null) return;

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dbPath =
        overridePath ??
        p.join((await getApplicationSupportDirectory()).path, 'punto_venta.db');
    if (overridePath != null) {
      File(overridePath!).parent.createSync(recursive: true);
    }

    _db = await openDatabase(
      dbPath,
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE products ADD COLUMN image_path TEXT');
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE cash_sessions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          opened_at TEXT NOT NULL,
          opening_cents INTEGER NOT NULL,
          closed_at TEXT,
          expected_cents INTEGER,
          counted_cents INTEGER,
          difference_cents INTEGER
        )
      ''');
      await db.execute(
        'ALTER TABLE cash_transactions ADD COLUMN session_id INTEGER',
      );
      final currentBalance = await readCashBalance(db);
      await db.insert('cash_sessions', {
        'opened_at': DateTime.now().toIso8601String(),
        'opening_cents': currentBalance,
      });
    }
    if (oldVersion < 4) {
      await db.execute(
        "ALTER TABLE sales ADD COLUMN status TEXT NOT NULL DEFAULT 'completed'",
      );
      await db.execute('ALTER TABLE sales ADD COLUMN cancellation_reason TEXT');
      await db.execute(
        'ALTER TABLE sales ADD COLUMN refunded_cents INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE sale_items ADD COLUMN returned_quantity INTEGER NOT NULL DEFAULT 0',
      );
      await _createAuditTables(db);
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(
        db,
        'sales',
        'subtotal_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'tax_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_items',
        'subtotal_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_items',
        'tax_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_items',
        'total_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_return_items',
        'tax_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_return_items',
        'refund_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('UPDATE sales SET subtotal_cents = total_cents');
      await db.execute(
        'UPDATE sale_items SET subtotal_cents = price_cents * quantity, '
        'total_cents = price_cents * quantity',
      );
    }
    if (oldVersion < 6) {
      await _createUsersTable(db);
      await _seedDefaultUser(db);
    }
    if (oldVersion < 7) {
      await _addColumnIfMissing(
        db,
        'users',
        'role',
        "TEXT NOT NULL DEFAULT 'admin'",
      );
      // Las instalaciones que ya habían guardado la configuración del comercio
      // se consideran configuradas; el asistente solo aplica a primeros usos.
      await _markConfiguredIfBusinessSettingsExist(db);
    }
    if (oldVersion < 8) {
      await _createDrawerEventsTable(db);
    }
    if (oldVersion < 9) {
      await _addColumnIfMissing(
        db,
        'products',
        'cost_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'products',
        'profit_percent',
        'INTEGER NOT NULL DEFAULT 20',
      );
      await _addColumnIfMissing(
        db,
        'products',
        'min_stock',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'products',
        'uses_inventory',
        'INTEGER NOT NULL DEFAULT 1',
      );
      await _addColumnIfMissing(
        db,
        'products',
        'sells_by_weight',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(db, 'products', 'department_id', 'INTEGER');
      await _addColumnIfMissing(
        db,
        'products',
        'wholesale_price_cents',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        'products',
        'wholesale_min_quantity',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        'sale_items',
        'unit_cost_cents',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _createDepartmentsTable(db);
    }
    if (oldVersion < 10) {
      // Formas de pago: solo el efectivo suma al cajón. Las ventas existentes
      // quedan como efectivo y sin turno asociado.
      await _addColumnIfMissing(
        db,
        'sales',
        'payment_method',
        "TEXT NOT NULL DEFAULT 'cash'",
      );
      await _addColumnIfMissing(db, 'sales', 'payment_reference', 'TEXT');
      await _addColumnIfMissing(db, 'sales', 'session_id', 'INTEGER');
    }
  }

  /// Marca `isConfigured` en la configuración guardada, si ya existía.
  Future<void> _markConfiguredIfBusinessSettingsExist(
    DatabaseExecutor db,
  ) async {
    final rows = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['business_settings'],
      limit: 1,
    );
    if (rows.isEmpty) return;
    try {
      final decoded = jsonDecode(rows.first['value'] as String);
      if (decoded is! Map<String, dynamic>) return;
      decoded['isConfigured'] = true;
      await db.update(
        'meta',
        {'value': jsonEncode(decoded)},
        where: 'key = ?',
        whereArgs: ['business_settings'],
      );
    } on FormatException {
      // Si el JSON está dañado se deja que la app lo regenere.
    }
  }

  Future<void> _addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String declaration,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.any((entry) => entry['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $declaration');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> createSnapshot(String path) async {
    final db = await database;
    final target = p.absolute(path).replaceAll("'", "''");
    await db.execute("VACUUM INTO '$target'");
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        price_cents INTEGER NOT NULL CHECK(price_cents >= 0),
        stock INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        image_path TEXT,
        cost_cents INTEGER NOT NULL DEFAULT 0,
        profit_percent INTEGER NOT NULL DEFAULT 20,
        min_stock INTEGER NOT NULL DEFAULT 0,
        uses_inventory INTEGER NOT NULL DEFAULT 1,
        sells_by_weight INTEGER NOT NULL DEFAULT 0,
        department_id INTEGER,
        wholesale_price_cents INTEGER,
        wholesale_min_quantity INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        total_cents INTEGER NOT NULL,
        paid_cents INTEGER NOT NULL,
        change_cents INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'completed',
        cancellation_reason TEXT,
        refunded_cents INTEGER NOT NULL DEFAULT 0,
        subtotal_cents INTEGER NOT NULL DEFAULT 0,
        tax_cents INTEGER NOT NULL DEFAULT 0,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        payment_reference TEXT,
        session_id INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        product_id INTEGER,
        barcode TEXT,
        name TEXT NOT NULL,
        price_cents INTEGER NOT NULL,
        quantity INTEGER NOT NULL,
        returned_quantity INTEGER NOT NULL DEFAULT 0,
        unit_cost_cents INTEGER NOT NULL DEFAULT 0,
        subtotal_cents INTEGER NOT NULL DEFAULT 0,
        tax_cents INTEGER NOT NULL DEFAULT 0,
        total_cents INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(sale_id) REFERENCES sales(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE cash_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        opened_at TEXT NOT NULL,
        opening_cents INTEGER NOT NULL,
        closed_at TEXT,
        expected_cents INTEGER,
        counted_cents INTEGER,
        difference_cents INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE cash_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        kind TEXT NOT NULL,
        amount_cents INTEGER NOT NULL,
        balance_after_cents INTEGER NOT NULL,
        note TEXT,
        session_id INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await _createAuditTables(db);
    await _createDepartmentsTable(db);

    // Usuario administrador por defecto (admin / 12345).
    await _createUsersTable(db);
    await _seedDefaultUser(db);

    await _createDrawerEventsTable(db);

    // Saldo inicial del cajón en $0.00.
    await db.insert('meta', {'key': 'cash_balance', 'value': '0'});
  }

  Future<void> _createDrawerEventsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS drawer_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        username TEXT NOT NULL,
        method TEXT NOT NULL,
        success INTEGER NOT NULL DEFAULT 1,
        detail TEXT
      )
    ''');
  }

  Future<void> _createDepartmentsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS departments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT
      )
    ''');
  }

  Future<void> _createUsersTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        full_name TEXT,
        role TEXT NOT NULL DEFAULT 'empleado',
        active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
  }

  /// Crea el usuario administrador inicial si aún no existe ningún usuario.
  Future<void> _seedDefaultUser(DatabaseExecutor db) async {
    final rows = await db.query('users', columns: ['id'], limit: 1);
    if (rows.isNotEmpty) return;
    await db.insert('users', {
      'username': defaultAdminUsername,
      'password_hash': hashPassword(defaultAdminPassword),
      'full_name': 'Administrador',
      'role': 'admin',
      'active': 1,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _createAuditTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        contact TEXT,
        phone TEXT,
        email TEXT,
        active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        kind TEXT NOT NULL,
        product_id INTEGER,
        product_name TEXT NOT NULL,
        barcode TEXT NOT NULL,
        quantity_delta INTEGER NOT NULL,
        stock_after INTEGER NOT NULL,
        reason TEXT NOT NULL,
        supplier_id INTEGER,
        supplier_name TEXT,
        unit_cost_cents INTEGER,
        reference TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        reason TEXT NOT NULL,
        refund_cents INTEGER NOT NULL,
        is_cancellation INTEGER NOT NULL DEFAULT 0,
        session_id INTEGER,
        FOREIGN KEY(sale_id) REFERENCES sales(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        sale_item_id INTEGER NOT NULL,
        product_id INTEGER,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        unit_price_cents INTEGER NOT NULL,
        tax_cents INTEGER NOT NULL DEFAULT 0,
        refund_cents INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(return_id) REFERENCES sale_returns(id) ON DELETE CASCADE,
        FOREIGN KEY(sale_item_id) REFERENCES sale_items(id)
      )
    ''');
  }

  /// Lee el saldo del cajón. Se puede pasar un [DatabaseExecutor] (transacción)
  /// para leer dentro de una transacción sin bloquear la conexión.
  Future<int> readCashBalance([DatabaseExecutor? executor]) async {
    final db = executor ?? await database;
    final rows = await db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['cash_balance'],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String? ?? '0') ?? 0;
  }

  /// Lee un valor de la tabla `meta`; devuelve `null` si no existe.
  Future<String?> readMeta(String key) async {
    final db = await database;
    final rows = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  /// Guarda un valor en la tabla `meta` sin notificar cambios de datos.
  Future<void> writeMeta(String key, String value) async {
    final db = await database;
    await db.insert('meta', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Registra una venta de forma atómica: guarda la venta y sus artículos,
  /// descuenta existencias y suma el efectivo al cajón.
  ///
  /// Con [PaymentMethod.cash] el efectivo recibido debe alcanzar el total y el
  /// sobrante es el cambio; el importe entra al saldo del cajón. Con tarjeta o
  /// transferencia el cobro ocurre fuera del POS: se registra el total exacto
  /// (sin cambio) y **no** se modifica el saldo del cajón.
  Future<SaleResult> completeSale({
    required List<CartItem> items,
    required int paidCents,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? paymentReference,
    List<SaleLineAmounts>? lineAmounts,
    bool enforceStockLimit = true,
  }) async {
    final db = await database;
    if (lineAmounts != null && lineAmounts.length != items.length) {
      throw ArgumentError('Faltan importes fiscales de una o más líneas.');
    }
    final amounts =
        lineAmounts ??
        [
          for (final item in items)
            SaleLineAmounts(
              subtotalCents: Pricing.lineTotalCents(item.product, item.quantity),
              taxCents: 0,
              totalCents: Pricing.lineTotalCents(item.product, item.quantity),
            ),
        ];
    if (amounts.any(
      (amount) =>
          amount.subtotalCents < 0 ||
          amount.taxCents < 0 ||
          amount.totalCents != amount.subtotalCents + amount.taxCents,
    )) {
      throw ArgumentError('Los importes fiscales de venta no son válidos.');
    }
    final subtotalCents = amounts.fold<int>(
      0,
      (sum, amount) => sum + amount.subtotalCents,
    );
    final taxCents = amounts.fold<int>(
      0,
      (sum, amount) => sum + amount.taxCents,
    );
    final totalCents = amounts.fold<int>(
      0,
      (sum, amount) => sum + amount.totalCents,
    );
    final isCash = paymentMethod == PaymentMethod.cash;
    // En tarjeta/transferencia el cobro ocurre fuera del POS: se registra el
    // total exacto y no hay cambio.
    final receivedCents = isCash ? paidCents : totalCents;
    final changeCents = receivedCents - totalCents;
    if (changeCents < 0) {
      throw ArgumentError('Recibido insuficiente ($totalCents > $paidCents)');
    }
    final reference = (paymentReference ?? '').trim();
    final now = DateTime.now().toIso8601String();

    final result = await db.transaction((txn) async {
      final sessions = await txn.query(
        'cash_sessions',
        columns: ['id'],
        where: 'closed_at IS NULL',
        orderBy: 'id DESC',
        limit: 1,
      );
      if (sessions.isEmpty) {
        throw StateError('Abre un turno de caja antes de cobrar.');
      }
      final sessionId = sessions.first['id'] as int;
      final saleId = await txn.insert('sales', {
        'created_at': now,
        'total_cents': totalCents,
        'paid_cents': receivedCents,
        'change_cents': changeCents,
        'subtotal_cents': subtotalCents,
        'tax_cents': taxCents,
        'payment_method': paymentMethod.name,
        'payment_reference': reference.isEmpty ? null : reference,
        'session_id': sessionId,
      });

      for (var index = 0; index < items.length; index++) {
        final item = items[index];
        final amount = amounts[index];
        if (item.quantity < 1) {
          throw StateError('El artículo ${item.product.name} no es válido.');
        }
        // Las líneas "Varios" (sin producto de catálogo) y los productos que no
        // usan inventario se guardan en la venta pero no descuentan existencias
        // ni generan movimiento de inventario.
        final productId = item.product.id;
        final affectsInventory = productId != null && item.product.usesInventory;
        if (affectsInventory) {
          // Con "bloqueo estricto" la venta falla si no alcanza la existencia;
          // si no, se descuenta aunque la existencia quede en negativo (la
          // pantalla de venta ya avisó al cajero).
          final updatedRows = enforceStockLimit
              ? await txn.rawUpdate(
                  'UPDATE products SET stock = stock - ? '
                  'WHERE id = ? AND stock >= ?',
                  [item.quantity, productId, item.quantity],
                )
              : await txn.rawUpdate(
                  'UPDATE products SET stock = stock - ? WHERE id = ?',
                  [item.quantity, productId],
                );
          if (updatedRows != 1) {
            final rows = await txn.query(
              'products',
              columns: ['stock'],
              where: 'id = ?',
              whereArgs: [productId],
              limit: 1,
            );
            final available = rows.isEmpty ? 0 : rows.first['stock'] as int;
            throw StateError(
              'Existencias insuficientes de ${item.product.name}. '
              'Disponibles: $available; solicitadas: ${item.quantity}.',
            );
          }
        }
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': productId,
          'barcode': productId == null ? null : item.product.barcode,
          'name': item.product.name,
          'price_cents': item.product.priceCents,
          'quantity': item.quantity,
          'unit_cost_cents': item.product.costCents,
          'subtotal_cents': amount.subtotalCents,
          'tax_cents': amount.taxCents,
          'total_cents': amount.totalCents,
        });
        if (!affectsInventory) continue;
        final productRows = await txn.query(
          'products',
          columns: ['stock'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );
        await txn.insert('inventory_movements', {
          'created_at': now,
          'kind': InventoryMovementKind.sale.name,
          'product_id': productId,
          'product_name': item.product.name,
          'barcode': item.product.barcode,
          'quantity_delta': -item.quantity,
          'stock_after': productRows.first['stock'],
          'reason': 'Venta',
          'reference': 'Venta #$saleId',
        });
      }

      final previous = await readCashBalance(txn);
      // Solo el efectivo entra al cajón; tarjeta/transferencia no lo modifican.
      final balanceAfter = isCash ? previous + totalCents : previous;

      if (isCash) {
        await txn.insert('cash_transactions', {
          'created_at': now,
          'kind': 'venta',
          'amount_cents': totalCents,
          'balance_after_cents': balanceAfter,
          'note': 'Venta #$saleId',
          'session_id': sessionId,
        });

        await txn.insert('meta', {
          'key': 'cash_balance',
          'value': '$balanceAfter',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      return SaleResult(
        saleId: saleId,
        subtotalCents: subtotalCents,
        taxCents: taxCents,
        totalCents: totalCents,
        paidCents: receivedCents,
        changeCents: changeCents,
        balanceAfterCents: balanceAfter,
        paymentMethod: paymentMethod,
        paymentReference: reference.isEmpty ? null : reference,
      );
    });
    notifyDataChanged();
    return result;
  }
}
