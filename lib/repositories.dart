import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'core/database.dart';
import 'core/money.dart';
import 'core/password.dart';
import 'core/reports.dart';
import 'models.dart';

class ProductRepository {
  ProductRepository(this._db);
  final AppDatabase _db;

  Future<List<Product>> getAll({String query = ''}) async {
    final db = await _db.database;
    final q = query.trim();
    if (q.isEmpty) {
      final rows = await db.query('products', orderBy: 'name COLLATE NOCASE');
      return rows.map(Product.fromMap).toList();
    }
    final like = '%$q%';
    final rows = await db.rawQuery(
      'SELECT * FROM products '
      'WHERE name LIKE ? OR barcode LIKE ? '
      'ORDER BY name COLLATE NOCASE',
      [like, like],
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> byBarcode(String barcode) async {
    final db = await _db.database;
    final rows = await db.query(
      'products',
      where: 'barcode = ?',
      whereArgs: [barcode.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<List<Product>> byBarcodePrefix(String prefix, {int limit = 8}) async {
    final normalized = prefix.trim();
    if (normalized.isEmpty) return const [];

    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT * FROM products '
      'WHERE barcode LIKE ? '
      'ORDER BY CASE WHEN barcode = ? THEN 0 ELSE 1 END, barcode '
      'LIMIT ?',
      ['$normalized%', normalized, limit],
    );
    return rows.map(Product.fromMap).toList();
  }

  /// Busca productos activos por nombre o código para el autocompletado del
  /// punto de venta. Prioriza coincidencia exacta de código, luego prefijo de
  /// código y por último el nombre.
  Future<List<Product>> search(String query, {int limit = 8}) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];

    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT * FROM products '
      'WHERE active = 1 AND (name LIKE ? OR barcode LIKE ?) '
      'ORDER BY CASE WHEN barcode = ? THEN 0 '
      'WHEN barcode LIKE ? THEN 1 '
      'WHEN name LIKE ? THEN 2 ELSE 3 END, '
      'name COLLATE NOCASE '
      'LIMIT ?',
      [
        '%$normalized%',
        '$normalized%',
        normalized,
        '$normalized%',
        '$normalized%',
        limit,
      ],
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<int> insert(Product product) async {
    final db = await _db.database;
    final id = await db.transaction((txn) async {
      final values = product.toMap()..['stock'] = 0;
      final productId = await txn.insert('products', values);
      if (product.stock > 0) {
        await txn.insert('inventory_movements', {
          'created_at': DateTime.now().toIso8601String(),
          'kind': InventoryMovementKind.adjustment.name,
          'product_id': productId,
          'product_name': product.name,
          'barcode': product.barcode,
          'quantity_delta': product.stock,
          'stock_after': product.stock,
          'reason': 'Existencia inicial al crear el producto',
        });
        await txn.update(
          'products',
          {'stock': product.stock},
          where: 'id = ?',
          whereArgs: [productId],
        );
      }
      return productId;
    });
    _db.notifyDataChanged();
    return id;
  }

  Future<void> update(Product product) async {
    final db = await _db.database;
    await db.update(
      'products',
      product.toMap()
        ..remove('id')
        ..remove('stock'),
      where: 'id = ?',
      whereArgs: [product.id],
    );
    _db.notifyDataChanged();
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    final deleted = await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return false;
      final product = Product.fromMap(rows.first);
      if (product.stock > 0) {
        await txn.insert('inventory_movements', {
          'created_at': DateTime.now().toIso8601String(),
          'kind': InventoryMovementKind.adjustment.name,
          'product_id': product.id,
          'product_name': product.name,
          'barcode': product.barcode,
          'quantity_delta': -product.stock,
          'stock_after': 0,
          'reason': 'Producto eliminado del catálogo',
        });
      }
      await txn.delete('products', where: 'id = ?', whereArgs: [id]);
      return true;
    });
    if (deleted) _db.notifyDataChanged();
  }
}

/// Catálogo de departamentos (categorías) de productos. CRUD mínimo.
class DepartmentRepository {
  DepartmentRepository(this._db);
  final AppDatabase _db;

  Future<List<Department>> getAll({bool activeOnly = false}) async {
    final db = await _db.database;
    final rows = await db.query(
      'departments',
      where: activeOnly ? 'active = 1' : null,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Department.fromMap).toList();
  }

  Future<Department?> byId(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'departments',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Department.fromMap(rows.first);
  }

  /// Crea un departamento y devuelve su id. El nombre es obligatorio y único.
  Future<int> insert(Department department) async {
    final name = department.name.trim();
    if (name.isEmpty) {
      throw ArgumentError('El nombre del departamento es obligatorio.');
    }
    final db = await _db.database;
    final existing = await db.query(
      'departments',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw StateError('Ya existe un departamento con ese nombre.');
    }
    final id = await db.insert('departments', {
      'name': name,
      'active': department.active ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    _db.notifyDataChanged();
    return id;
  }

  Future<void> rename(int id, String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('El nombre del departamento es obligatorio.');
    }
    final db = await _db.database;
    final existing = await db.query(
      'departments',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [normalized, id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw StateError('Ya existe un departamento con ese nombre.');
    }
    await db.update(
      'departments',
      {'name': normalized},
      where: 'id = ?',
      whereArgs: [id],
    );
    _db.notifyDataChanged();
  }

  Future<void> setActive(int id, bool active) async {
    final db = await _db.database;
    await db.update(
      'departments',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    _db.notifyDataChanged();
  }

  /// Elimina un departamento y deja sin departamento a sus productos.
  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.update(
        'products',
        {'department_id': null},
        where: 'department_id = ?',
        whereArgs: [id],
      );
      await txn.delete('departments', where: 'id = ?', whereArgs: [id]);
    });
    _db.notifyDataChanged();
  }
}

class SaleRepository {
  SaleRepository(this._db);
  final AppDatabase _db;

  Future<List<Sale>> getAll() async {
    final db = await _db.database;
    final rows = await db.query('sales', orderBy: 'created_at DESC');

    final sales = <Sale>[];
    for (final row in rows) {
      final saleId = row['id'] as int;
      sales.add(
        Sale.fromMap(
          row,
          await _itemsForSale(db, saleId),
          await _returnsForSale(db, saleId),
        ),
      );
    }
    return sales;
  }

  /// Devuelve una venta con sus artículos, o null si no existe.
  Future<Sale?> byId(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'sales',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Sale.fromMap(
      rows.first,
      await _itemsForSale(db, id),
      await _returnsForSale(db, id),
    );
  }

  /// Venta más reciente con sus artículos (para el ticket tras cobrar).
  Future<Sale?> latest() async {
    final db = await _db.database;
    final rows = await db.query('sales', orderBy: 'id DESC', limit: 1);
    if (rows.isEmpty) return null;
    return Sale.fromMap(
      rows.first,
      await _itemsForSale(db, rows.first['id'] as int),
      await _returnsForSale(db, rows.first['id'] as int),
    );
  }

  Future<List<SaleItem>> _itemsForSale(DatabaseExecutor db, int saleId) async {
    final rows = await db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
    );
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<List<SaleReturn>> _returnsForSale(
    DatabaseExecutor db,
    int saleId,
  ) async {
    final rows = await db.query(
      'sale_returns',
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'created_at, id',
    );
    return rows.map(SaleReturn.fromMap).toList();
  }

  Future<int> returnItems({
    required int saleId,
    required Map<int, int> quantitiesBySaleItemId,
    required String reason,
  }) => _recordReturn(
    saleId: saleId,
    quantitiesBySaleItemId: quantitiesBySaleItemId,
    reason: reason,
    cancellation: false,
  );

  Future<int> cancel({required int saleId, required String reason}) async {
    final sale = await byId(saleId);
    if (sale == null) throw StateError('La venta ya no existe.');
    if (sale.status != SaleStatus.completed) {
      throw StateError(
        'Solo se puede cancelar una venta sin devoluciones previas.',
      );
    }
    return _recordReturn(
      saleId: saleId,
      quantitiesBySaleItemId: {
        for (final item in sale.items)
          if (item.id != null) item.id!: item.quantity,
      },
      reason: reason,
      cancellation: true,
    );
  }

  Future<int> _recordReturn({
    required int saleId,
    required Map<int, int> quantitiesBySaleItemId,
    required String reason,
    required bool cancellation,
  }) async {
    final normalizedReason = reason.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError('El motivo es obligatorio.');
    }
    if (quantitiesBySaleItemId.isEmpty ||
        quantitiesBySaleItemId.values.any((quantity) => quantity <= 0)) {
      throw ArgumentError('Selecciona cantidades válidas para devolver.');
    }

    final db = await _db.database;
    final refundCents = await db.transaction((txn) async {
      final saleRows = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) throw StateError('La venta ya no existe.');
      final sale = Sale.fromMap(saleRows.first);
      if (sale.status == SaleStatus.cancelled ||
          sale.status == SaleStatus.returned) {
        throw StateError('La venta ya fue devuelta o cancelada.');
      }
      if (cancellation && sale.status != SaleStatus.completed) {
        throw StateError(
          'Solo se puede cancelar una venta sin devoluciones previas.',
        );
      }

      final openSessions = await txn.query(
        'cash_sessions',
        columns: ['id'],
        where: 'closed_at IS NULL',
        orderBy: 'id DESC',
        limit: 1,
      );
      if (openSessions.isEmpty) {
        throw StateError('Abre un turno de caja para registrar el reembolso.');
      }
      final sessionId = openSessions.first['id'] as int;
      final currentBalance = await _db.readCashBalance(txn);
      final saleItems = await txn.query(
        'sale_items',
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );
      final itemsById = {for (final item in saleItems) item['id'] as int: item};

      var totalRefund = 0;
      final refundByItem = <int, int>{};
      final taxRefundByItem = <int, int>{};
      for (final entry in quantitiesBySaleItemId.entries) {
        final item = itemsById[entry.key];
        if (item == null) {
          throw StateError('Uno de los artículos no pertenece a esta venta.');
        }
        final soldQuantity = item['quantity'] as int;
        final returnedQuantity = item['returned_quantity'] as int? ?? 0;
        if (entry.value > soldQuantity - returnedQuantity) {
          throw StateError('La cantidad supera las unidades aún no devueltas.');
        }
        final lineTotal =
            item['total_cents'] as int? ??
            (item['price_cents'] as int) * soldQuantity;
        final lineTax = item['tax_cents'] as int? ?? 0;
        final returnedAfter = returnedQuantity + entry.value;
        final previousRefund = lineTotal * returnedQuantity ~/ soldQuantity;
        final refundThroughThisReturn =
            lineTotal * returnedAfter ~/ soldQuantity;
        final itemRefund = refundThroughThisReturn - previousRefund;
        final previousTax = lineTax * returnedQuantity ~/ soldQuantity;
        final taxThroughThisReturn = lineTax * returnedAfter ~/ soldQuantity;
        final itemTaxRefund = taxThroughThisReturn - previousTax;
        refundByItem[entry.key] = itemRefund;
        taxRefundByItem[entry.key] = itemTaxRefund;
        totalRefund += itemRefund;
      }
      if (totalRefund > currentBalance) {
        throw StateError(
          'No hay efectivo suficiente en caja para reembolsar '
          '${formatCents(totalRefund)}.',
        );
      }

      final now = DateTime.now();
      final returnId = await txn.insert('sale_returns', {
        'sale_id': saleId,
        'created_at': now.toIso8601String(),
        'reason': normalizedReason,
        'refund_cents': totalRefund,
        'is_cancellation': cancellation ? 1 : 0,
        'session_id': sessionId,
      });

      for (final entry in quantitiesBySaleItemId.entries) {
        final item = itemsById[entry.key]!;
        final productId = item['product_id'] as int?;
        var stockAfter = 0;
        if (productId != null) {
          await txn.rawUpdate(
            'UPDATE products SET stock = stock + ? WHERE id = ?',
            [entry.value, productId],
          );
          final productRows = await txn.query(
            'products',
            columns: ['stock'],
            where: 'id = ?',
            whereArgs: [productId],
            limit: 1,
          );
          if (productRows.isNotEmpty) {
            stockAfter = productRows.first['stock'] as int;
          }
        }
        await txn.rawUpdate(
          'UPDATE sale_items SET returned_quantity = returned_quantity + ? '
          'WHERE id = ? AND quantity - returned_quantity >= ?',
          [entry.value, entry.key, entry.value],
        );
        await txn.insert('sale_return_items', {
          'return_id': returnId,
          'sale_item_id': entry.key,
          'product_id': productId,
          'product_name': item['name'],
          'quantity': entry.value,
          'unit_price_cents': item['price_cents'],
          'tax_cents': taxRefundByItem[entry.key],
          'refund_cents': refundByItem[entry.key],
        });
        await txn.insert('inventory_movements', {
          'created_at': now.toIso8601String(),
          'kind': InventoryMovementKind.returnItem.name,
          'product_id': productId,
          'product_name': item['name'],
          'barcode': item['barcode'] ?? '',
          'quantity_delta': entry.value,
          'stock_after': stockAfter,
          'reason': normalizedReason,
          'reference': 'Devolución #$returnId, venta #$saleId',
        });
      }

      final remainingRows = await txn.rawQuery(
        'SELECT SUM(quantity - returned_quantity) AS remaining '
        'FROM sale_items WHERE sale_id = ?',
        [saleId],
      );
      final remaining = remainingRows.first['remaining'] as int? ?? 0;
      final status = cancellation
          ? SaleStatus.cancelled
          : remaining == 0
          ? SaleStatus.returned
          : SaleStatus.partialReturn;
      await txn.update(
        'sales',
        {
          'status': status.name,
          if (cancellation) 'cancellation_reason': normalizedReason,
          'refunded_cents': sale.refundedCents + totalRefund,
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );

      final balanceAfter = currentBalance - totalRefund;
      final cashMovement = CashTransaction(
        createdAt: now,
        kind: CashKind.devolucion,
        amountCents: totalRefund,
        balanceAfterCents: balanceAfter,
        note:
            '${cancellation ? 'Cancelación' : 'Devolución'} venta #$saleId: '
            '$normalizedReason',
      );
      await txn.insert('cash_transactions', {
        ...cashMovement.toMap(),
        'session_id': sessionId,
      });
      await txn.insert('meta', {
        'key': 'cash_balance',
        'value': '$balanceAfter',
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      return totalRefund;
    });
    _db.notifyDataChanged();
    return refundCents;
  }
}

class InventoryRepository {
  InventoryRepository(this._db);
  final AppDatabase _db;

  Future<List<Supplier>> getSuppliers({bool activeOnly = true}) async {
    final db = await _db.database;
    final rows = await db.query(
      'suppliers',
      where: activeOnly ? 'active = 1' : null,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Supplier.fromMap).toList();
  }

  Future<int> addSupplier({
    required String name,
    String? contact,
    String? phone,
    String? email,
  }) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError('El nombre es obligatorio.');
    }
    final db = await _db.database;
    final id = await db.insert('suppliers', {
      'name': normalizedName,
      'contact': _normalize(contact),
      'phone': _normalize(phone),
      'email': _normalize(email),
      'active': 1,
      'created_at': DateTime.now().toIso8601String(),
    });
    _db.notifyDataChanged();
    return id;
  }

  Future<void> setSupplierActive(int supplierId, bool active) async {
    final db = await _db.database;
    await db.update(
      'suppliers',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [supplierId],
    );
    _db.notifyDataChanged();
  }

  Future<List<InventoryMovement>> getMovements({int limit = 200}) async {
    final db = await _db.database;
    final rows = await db.query(
      'inventory_movements',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(InventoryMovement.fromMap).toList();
  }

  Future<void> receivePurchase({
    required int productId,
    required int supplierId,
    required int quantity,
    required int unitCostCents,
    required String reason,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('La cantidad debe ser mayor a cero.');
    }
    if (unitCostCents < 0) {
      throw ArgumentError('El costo no puede ser negativo.');
    }
    final normalizedReason = reason.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError('El motivo es obligatorio.');
    }

    final db = await _db.database;
    await db.transaction((txn) async {
      final productRows = await txn.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );
      if (productRows.isEmpty) {
        throw StateError('El producto ya no existe.');
      }
      final supplierRows = await txn.query(
        'suppliers',
        where: 'id = ? AND active = 1',
        whereArgs: [supplierId],
        limit: 1,
      );
      if (supplierRows.isEmpty) {
        throw StateError('Selecciona un proveedor activo.');
      }

      final product = productRows.first;
      final supplier = Supplier.fromMap(supplierRows.first);
      final stockAfter = (product['stock'] as int) + quantity;
      await txn.update(
        'products',
        {'stock': stockAfter},
        where: 'id = ?',
        whereArgs: [productId],
      );
      await txn.insert('inventory_movements', {
        'created_at': DateTime.now().toIso8601String(),
        'kind': InventoryMovementKind.purchase.name,
        'product_id': productId,
        'product_name': product['name'],
        'barcode': product['barcode'],
        'quantity_delta': quantity,
        'stock_after': stockAfter,
        'reason': normalizedReason,
        'supplier_id': supplierId,
        'supplier_name': supplier.name,
        'unit_cost_cents': unitCostCents,
      });
    });
    _db.notifyDataChanged();
  }

  Future<void> adjustStock({
    required int productId,
    required int countedStock,
    required String reason,
  }) async {
    if (countedStock < 0) {
      throw ArgumentError('La existencia contada no puede ser negativa.');
    }
    final normalizedReason = reason.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError('El motivo es obligatorio.');
    }

    final db = await _db.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('El producto ya no existe.');
      }
      final product = rows.first;
      final currentStock = product['stock'] as int;
      final difference = countedStock - currentStock;
      if (difference == 0) {
        throw StateError('El conteo coincide; no hay ajuste que registrar.');
      }

      await txn.update(
        'products',
        {'stock': countedStock},
        where: 'id = ?',
        whereArgs: [productId],
      );
      await txn.insert('inventory_movements', {
        'created_at': DateTime.now().toIso8601String(),
        'kind': InventoryMovementKind.adjustment.name,
        'product_id': productId,
        'product_name': product['name'],
        'barcode': product['barcode'],
        'quantity_delta': difference,
        'stock_after': countedStock,
        'reason': normalizedReason,
      });
    });
    _db.notifyDataChanged();
  }

  static String? _normalize(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}

class BusinessSettingsRepository {
  BusinessSettingsRepository(this._db);
  final AppDatabase _db;

  Future<BusinessSettings> getSettings() async {
    final db = await _db.database;
    final rows = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['business_settings'],
      limit: 1,
    );
    if (rows.isEmpty) return const BusinessSettings();
    try {
      final decoded = jsonDecode(rows.first['value'] as String);
      if (decoded is Map<String, dynamic>) {
        return BusinessSettings.fromMap(decoded);
      }
    } on FormatException {
      return const BusinessSettings();
    }
    return const BusinessSettings();
  }

  Future<void> save(BusinessSettings settings) async {
    if (settings.businessName.trim().isEmpty) {
      throw ArgumentError('El nombre del comercio es obligatorio.');
    }
    if (settings.taxRateBasisPoints < 0 ||
        settings.taxRateBasisPoints > 10000) {
      throw ArgumentError('La tasa debe estar entre 0% y 100%.');
    }
    final db = await _db.database;
    await db.insert('meta', {
      'key': 'business_settings',
      'value': jsonEncode(settings.toMap()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _db.notifyDataChanged();
  }
}

/// Auditoría de las aperturas del cajón de dinero ("No venta").
class CashDrawerRepository {
  CashDrawerRepository(this._db);
  final AppDatabase _db;

  /// Guarda un intento de apertura (exitoso o fallido).
  Future<void> log({
    required String username,
    required CashDrawerMethod method,
    required bool success,
    String? detail,
  }) async {
    final db = await _db.database;
    await db.insert('drawer_events', {
      'created_at': DateTime.now().toIso8601String(),
      'username': username,
      'method': method.name,
      'success': success ? 1 : 0,
      'detail': detail,
    });
    _db.notifyDataChanged();
  }

  Future<List<DrawerEvent>> recent({int limit = 20}) async {
    final db = await _db.database;
    final rows = await db.query(
      'drawer_events',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(DrawerEvent.fromMap).toList();
  }
}

class CashRepository {
  CashRepository(this._db);
  final AppDatabase _db;

  Future<int> getBalance() => _db.readCashBalance();

  AppDataChanges get changes => _db.dataChanges;

  Future<List<CashTransaction>> getTransactions() async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_transactions',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(CashTransaction.fromMap).toList();
  }

  Future<CashSession?> getActiveSession() async {
    final db = await _db.database;
    final rows = await db.query(
      'cash_sessions',
      where: 'closed_at IS NULL',
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : CashSession.fromMap(rows.first);
  }

  Future<List<CashSession>> getSessions() async {
    final db = await _db.database;
    final rows = await db.query('cash_sessions', orderBy: 'id DESC');
    return rows.map(CashSession.fromMap).toList();
  }

  /// Total vendido por forma de pago en el turno [sessionId] (sin canceladas).
  /// Sirve para el corte de caja: el efectivo esperado en el cajón se muestra
  /// por separado con [getBalance].
  Future<Map<PaymentMethod, int>> salesTotalsByPaymentMethod(
    int sessionId,
  ) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT payment_method, SUM(total_cents) AS total FROM sales '
      'WHERE session_id = ? AND status != ? GROUP BY payment_method',
      [sessionId, SaleStatus.cancelled.name],
    );
    final totals = <PaymentMethod, int>{};
    for (final row in rows) {
      totals[PaymentMethod.fromName(row['payment_method'] as String?)] =
          (row['total'] as int?) ?? 0;
    }
    return totals;
  }

  Future<CashSession> closeRegister(int countedCents) async {
    if (countedCents < 0) {
      throw ArgumentError.value(
        countedCents,
        'countedCents',
        'El efectivo contado no puede ser negativo.',
      );
    }
    final db = await _db.database;
    final session = await db.transaction((txn) async {
      final rows = await txn.query(
        'cash_sessions',
        where: 'closed_at IS NULL',
        orderBy: 'id DESC',
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('No hay un turno abierto para cerrar.');
      }

      final active = CashSession.fromMap(rows.first);
      final expectedCents = await _db.readCashBalance(txn);
      final differenceCents = countedCents - expectedCents;
      final closedAt = DateTime.now();
      await txn.update(
        'cash_sessions',
        {
          'closed_at': closedAt.toIso8601String(),
          'expected_cents': expectedCents,
          'counted_cents': countedCents,
          'difference_cents': differenceCents,
        },
        where: 'id = ?',
        whereArgs: [active.id],
      );

      final closeTransaction = CashTransaction(
        createdAt: closedAt,
        kind: CashKind.cierre,
        amountCents: expectedCents,
        balanceAfterCents: 0,
        note: 'Contado: $countedCents; diferencia: $differenceCents',
      );
      await txn.insert('cash_transactions', {
        ...closeTransaction.toMap(),
        'session_id': active.id,
      });
      await txn.insert('meta', {
        'key': 'cash_balance',
        'value': '0',
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      return CashSession(
        id: active.id,
        openedAt: active.openedAt,
        openingCents: active.openingCents,
        closedAt: closedAt,
        expectedCents: expectedCents,
        countedCents: countedCents,
        differenceCents: differenceCents,
      );
    });
    _db.notifyDataChanged();
    return session;
  }

  /// Aplica un movimiento al cajón y guarda el nuevo saldo.
  Future<CashTransaction> add({
    required CashKind kind,
    required int amountCents,
    String? note,
  }) async {
    if (amountCents < 0) {
      throw ArgumentError.value(amountCents, 'amountCents', 'Monto no válido.');
    }
    if (kind == CashKind.apertura) return _openRegister(amountCents);
    if (kind == CashKind.cierre) {
      throw ArgumentError('El cierre debe registrarse con closeRegister.');
    }
    final db = await _db.database;
    final transaction = await db.transaction((txn) async {
      final current = await _db.readCashBalance(txn);
      final sessions = await txn.query(
        'cash_sessions',
        columns: ['id'],
        where: 'closed_at IS NULL',
        orderBy: 'id DESC',
        limit: 1,
      );
      if (sessions.isEmpty) {
        throw StateError(
          'Abre un turno de caja antes de registrar movimientos.',
        );
      }
      final sessionId = sessions.first['id'] as int;
      if (kind == CashKind.retiro && amountCents > current) {
        throw StateError(
          'El retiro de $amountCents excede el saldo disponible de $current.',
        );
      }
      final balanceAfter = switch (kind) {
        CashKind.apertura => amountCents,
        CashKind.retiro => current - amountCents,
        CashKind.ingreso || CashKind.venta => current + amountCents,
        CashKind.cierre || CashKind.devolucion => throw ArgumentError(
          'Este movimiento debe registrarse con su operación correspondiente.',
        ),
      };

      final tx = CashTransaction(
        createdAt: DateTime.now(),
        kind: kind,
        amountCents: amountCents,
        balanceAfterCents: balanceAfter,
        note: note,
      );
      await txn.insert('cash_transactions', {
        ...tx.toMap(),
        'session_id': sessionId,
      });
      await txn.insert('meta', {
        'key': 'cash_balance',
        'value': '$balanceAfter',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return tx;
    });
    _db.notifyDataChanged();
    return transaction;
  }

  Future<CashTransaction> _openRegister(int amountCents) async {
    final db = await _db.database;
    final transaction = await db.transaction((txn) async {
      final sessions = await txn.query(
        'cash_sessions',
        columns: ['id'],
        where: 'closed_at IS NULL',
        orderBy: 'id DESC',
        limit: 1,
      );
      if (sessions.isNotEmpty) {
        throw StateError('Cierra el turno actual antes de abrir otro.');
      }
      final current = await _db.readCashBalance(txn);
      if (current != 0) {
        throw StateError(
          'Hay un saldo sin turno abierto. No se puede reemplazar automáticamente.',
        );
      }

      final openedAt = DateTime.now();
      final sessionId = await txn.insert('cash_sessions', {
        'opened_at': openedAt.toIso8601String(),
        'opening_cents': amountCents,
      });
      final movement = CashTransaction(
        createdAt: openedAt,
        kind: CashKind.apertura,
        amountCents: amountCents,
        balanceAfterCents: amountCents,
      );
      await txn.insert('cash_transactions', {
        ...movement.toMap(),
        'session_id': sessionId,
      });
      await txn.insert('meta', {
        'key': 'cash_balance',
        'value': '$amountCents',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return movement;
    });
    _db.notifyDataChanged();
    return transaction;
  }
}

class UserRepository {
  UserRepository(this._db);
  final AppDatabase _db;

  /// Valida las credenciales y devuelve el usuario activo, o `null`.
  Future<AppUser?> authenticate(String username, String password) async {
    final normalized = _normalizeUsername(username);
    if (normalized.isEmpty || password.isEmpty) return null;
    final db = await _db.database;
    final rows = await db.query(
      'users',
      where: 'username = ? AND active = 1',
      whereArgs: [normalized],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    if (rows.first['password_hash'] != hashPassword(password)) return null;
    return AppUser.fromMap(rows.first);
  }

  /// Usuario por nombre de usuario (sin importar su estado), o `null`.
  Future<AppUser?> byUsername(String username) async {
    final normalized = _normalizeUsername(username);
    if (normalized.isEmpty) return null;
    final db = await _db.database;
    final rows = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    return rows.isEmpty ? null : AppUser.fromMap(rows.first);
  }

  /// Lista de usuarios ordenada: administradores primero y por nombre.
  Future<List<AppUser>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      'users',
      orderBy: "role = 'admin' DESC, full_name COLLATE NOCASE",
    );
    return rows.map(AppUser.fromMap).toList();
  }

  /// Crea un usuario nuevo y devuelve su id.
  Future<int> create({
    required String fullName,
    required String username,
    required String password,
    required UserRole role,
    bool active = true,
  }) async {
    final name = fullName.trim();
    final normalized = _normalizeUsername(username);
    if (name.isEmpty) throw ArgumentError('El nombre es obligatorio.');
    if (normalized.isEmpty) throw ArgumentError('El usuario es obligatorio.');
    if (password.isEmpty) throw ArgumentError('La contraseña es obligatoria.');

    final db = await _db.database;
    final existing = await db.query(
      'users',
      columns: ['id'],
      where: 'username = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw StateError('Ya existe un usuario con ese nombre.');
    }
    final id = await db.insert('users', {
      'username': normalized,
      'password_hash': hashPassword(password),
      'full_name': name,
      'role': role.name,
      'active': active ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    _db.notifyDataChanged();
    return id;
  }

  /// Actualiza nombre, rol, estado y, si se indica, la contraseña.
  ///
  /// Impide dejar al sistema sin ningún administrador activo.
  Future<void> update(
    int id, {
    String? fullName,
    UserRole? role,
    bool? active,
    String? password,
  }) async {
    final name = fullName?.trim();
    if (fullName != null && (name == null || name.isEmpty)) {
      throw ArgumentError('El nombre es obligatorio.');
    }
    if (password != null && password.isEmpty) {
      throw ArgumentError('La contraseña no puede quedar vacía.');
    }

    final db = await _db.database;
    await db.transaction((txn) async {
      if (role != null || active == false) {
        await _ensureActiveAdminRemains(txn, id, role: role, active: active);
      }
      final values = <String, Object?>{};
      if (name != null) values['full_name'] = name;
      if (role != null) values['role'] = role.name;
      if (active != null) values['active'] = active ? 1 : 0;
      if (password != null && password.isNotEmpty) {
        values['password_hash'] = hashPassword(password);
      }
      if (values.isEmpty) return;
      await txn.update('users', values, where: 'id = ?', whereArgs: [id]);
    });
    _db.notifyDataChanged();
  }

  /// Activa o desactiva a un usuario.
  Future<void> setActive(int id, bool active) =>
      update(id, active: active);

  /// Lanza un error si la operación dejaría al sistema sin administrador activo.
  Future<void> _ensureActiveAdminRemains(
    DatabaseExecutor txn,
    int id, {
    required UserRole? role,
    required bool? active,
  }) async {
    final rows = await txn.query(
      'users',
      columns: ['role', 'active'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('El usuario ya no existe.');
    final isAdmin = rows.first['role'] == UserRole.admin.name;
    final isActive = (rows.first['active'] as int? ?? 1) == 1;
    if (!isAdmin || !isActive) return;

    final staysAdmin = (role ?? UserRole.admin) == UserRole.admin;
    final staysActive = active ?? true;
    if (staysAdmin && staysActive) return;

    final others = await txn.rawQuery(
      "SELECT COUNT(*) AS total FROM users "
      "WHERE id != ? AND role = 'admin' AND active = 1",
      [id],
    );
    if ((others.first['total'] as int? ?? 0) == 0) {
      throw StateError(
        'Debe quedar al menos un administrador activo en el sistema.',
      );
    }
  }

  static String _normalizeUsername(String username) =>
      username.trim().toLowerCase();
}

/// Consultas agregadas para el apartado de Reportes.
///
/// Todas las consultas excluyen las ventas canceladas y restan las
/// devoluciones (se trabaja con `quantity - returned_quantity`). A propósito
/// agregan en SQL (`GROUP BY`) para no cargar todas las ventas en memoria.
class ReportRepository {
  ReportRepository(this._db);
  final AppDatabase _db;

  static const _cancelled = 'cancelled';

  /// Expresión reutilizable: importe neto por línea.
  static const _revenueExpr =
      'si.price_cents * MAX(si.quantity - si.returned_quantity, 0)';

  /// Expresión reutilizable: costo neto por línea (solo costo conocido).
  static const _costExpr =
      'CASE WHEN si.unit_cost_cents > 0 THEN '
      'si.unit_cost_cents * MAX(si.quantity - si.returned_quantity, 0) '
      'ELSE 0 END';

  /// Expresión reutilizable: importe de líneas SIN costo registrado.
  static const _noCostExpr =
      'CASE WHEN si.unit_cost_cents > 0 THEN 0 ELSE '
      'si.price_cents * MAX(si.quantity - si.returned_quantity, 0) END';

  /// Ventas netas por hora dentro de [range].
  Future<List<SalesBucketRow>> salesBuckets(DateRange range) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT substr(s.created_at, 1, 13) AS bucket, '
      '  SUM(x.revenue) AS revenue, '
      '  SUM(x.cost) AS cost, '
      '  SUM(x.nocost) AS nocost, '
      '  COUNT(*) AS sales_count '
      'FROM sales s '
      'JOIN ('
      '  SELECT si.sale_id AS sale_id, '
      '    SUM($_revenueExpr) AS revenue, '
      '    SUM($_costExpr) AS cost, '
      '    SUM($_noCostExpr) AS nocost '
      '  FROM sale_items si GROUP BY si.sale_id'
      ') x ON x.sale_id = s.id '
      'WHERE s.status != ? AND s.created_at >= ? AND s.created_at < ? '
      'GROUP BY bucket ORDER BY bucket',
      [_cancelled, _iso(range.start), _iso(range.end)],
    );
    return [
      for (final row in rows)
        SalesBucketRow(
          bucket: _hourFromBucket(row['bucket'] as String),
          revenueCents: (row['revenue'] as int?) ?? 0,
          costCents: (row['cost'] as int?) ?? 0,
          noCostRevenueCents: (row['nocost'] as int?) ?? 0,
          salesCount: (row['sales_count'] as int?) ?? 0,
        ),
    ];
  }

  /// Importe vendido por forma de pago dentro de [range].
  Future<List<PaymentTotalRow>> paymentTotals(DateRange range) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT s.payment_method AS method, SUM(x.revenue) AS total '
      'FROM sales s '
      'JOIN ('
      '  SELECT si.sale_id AS sale_id, SUM($_revenueExpr) AS revenue '
      '  FROM sale_items si GROUP BY si.sale_id'
      ') x ON x.sale_id = s.id '
      'WHERE s.status != ? AND s.created_at >= ? AND s.created_at < ? '
      'GROUP BY s.payment_method ORDER BY total DESC',
      [_cancelled, _iso(range.start), _iso(range.end)],
    );
    return [
      for (final row in rows)
        PaymentTotalRow(
          method: PaymentMethod.fromName(row['method'] as String?),
          totalCents: (row['total'] as int?) ?? 0,
        ),
    ];
  }

  /// Ranking de productos por unidades vendidas dentro de [range].
  ///
  /// Con [ascending] devuelve los **menos** vendidos.
  Future<List<ProductSalesRow>> productSales(
    DateRange range, {
    int limit = 10,
    bool ascending = false,
  }) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT si.product_id AS product_id, si.barcode AS barcode, '
      '  si.name AS name, '
      '  SUM(MAX(si.quantity - si.returned_quantity, 0)) AS qty, '
      '  SUM($_revenueExpr) AS revenue, '
      '  SUM($_costExpr) AS cost '
      'FROM sale_items si JOIN sales s ON s.id = si.sale_id '
      'WHERE s.status != ? AND s.created_at >= ? AND s.created_at < ? '
      'GROUP BY si.product_id, si.barcode, si.name '
      'HAVING qty > 0 '
      'ORDER BY qty ${ascending ? 'ASC' : 'DESC'}, revenue DESC '
      'LIMIT ?',
      [_cancelled, _iso(range.start), _iso(range.end), limit],
    );
    return [
      for (final row in rows)
        ProductSalesRow(
          productId: row['product_id'] as int?,
          barcode: row['barcode'] as String? ?? '',
          name: row['name'] as String? ?? '',
          quantity: (row['qty'] as int?) ?? 0,
          revenueCents: (row['revenue'] as int?) ?? 0,
          profitCents:
              ((row['revenue'] as int?) ?? 0) - ((row['cost'] as int?) ?? 0),
        ),
    ];
  }

  /// Productos con existencia que **no** tuvieron movimiento en [range].
  Future<List<Product>> inactiveProductsWithStock(
    DateRange range, {
    int limit = 10,
  }) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT p.* FROM products p '
      'WHERE p.active = 1 AND p.uses_inventory = 1 AND p.stock > 0 '
      'AND p.id NOT IN ('
      '  SELECT DISTINCT si.product_id '
      '  FROM sale_items si JOIN sales s ON s.id = si.sale_id '
      '  WHERE s.status != ? AND s.created_at >= ? AND s.created_at < ? '
      '  AND si.product_id IS NOT NULL'
      ') '
      'ORDER BY p.stock DESC LIMIT ?',
      [_cancelled, _iso(range.start), _iso(range.end), limit],
    );
    return rows.map(Product.fromMap).toList();
  }

  /// Valor del inventario a costo (existencia × costo de cada producto activo
  /// que usa inventario y tiene existencia). No depende del periodo.
  Future<InventoryValuation> inventoryValuation() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT '
      '  SUM(CASE WHEN p.cost_cents > 0 THEN p.stock * p.cost_cents ELSE 0 END) '
      '    AS value, '
      '  SUM(CASE WHEN p.cost_cents > 0 THEN 1 ELSE 0 END) AS with_cost, '
      '  SUM(CASE WHEN p.cost_cents <= 0 THEN 1 ELSE 0 END) AS missing_cost '
      'FROM products p '
      'WHERE p.active = 1 AND p.uses_inventory = 1 AND p.stock > 0',
    );
    final row = rows.first;
    return InventoryValuation(
      valueCents: (row['value'] as int?) ?? 0,
      productsWithCost: (row['with_cost'] as int?) ?? 0,
      productsMissingCost: (row['missing_cost'] as int?) ?? 0,
    );
  }

  /// Desglose del valor del inventario por producto (los de mayor valor).
  Future<List<InventoryValueRow>> inventoryValueByProduct({
    int limit = 10,
  }) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT p.name AS name, p.stock AS stock, '
      '  p.stock * p.cost_cents AS value '
      'FROM products p '
      'WHERE p.active = 1 AND p.uses_inventory = 1 AND p.stock > 0 '
      'AND p.cost_cents > 0 '
      'ORDER BY value DESC LIMIT ?',
      [limit],
    );
    return [
      for (final row in rows)
        InventoryValueRow(
          name: (row['name'] as String?) ?? '',
          stock: (row['stock'] as int?) ?? 0,
          valueCents: (row['value'] as int?) ?? 0,
        ),
    ];
  }

  static String _iso(DateTime value) => value.toIso8601String();

  static DateTime _hourFromBucket(String bucket) =>
      DateTime.parse('$bucket:00:00');
}
