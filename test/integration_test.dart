import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:punto_venta/core/backup.dart';
import 'package:punto_venta/core/database.dart';
import 'package:punto_venta/core/receipt.dart';
import 'package:punto_venta/models.dart';
import 'package:punto_venta/repositories.dart';
import 'package:punto_venta/state/cash_controller.dart';
import 'package:punto_venta/state/business_settings_controller.dart';
import 'package:punto_venta/state/pos_controller.dart';
import 'package:sqlite3/sqlite3.dart';

Future<Product> _insertProduct(
  ProductRepository repo, {
  required String barcode,
  required String name,
  required int priceCents,
  int stock = 10,
}) async {
  await repo.insert(
    Product(
      barcode: barcode,
      name: name,
      priceCents: priceCents,
      stock: stock,
      createdAt: DateTime(2026, 1, 1),
    ),
  );
  return (await repo.byBarcode(barcode))!;
}

Future<void> _openCash(CashRepository repository) async {
  await repository.add(kind: CashKind.apertura, amountCents: 0);
}

void main() {
  late AppDatabase db;
  late ProductRepository products;
  late SaleRepository sales;
  late CashRepository cash;
  late Directory testDirectory;

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('pv_test_');
    db = AppDatabase.openAt(
      '${testDirectory.path}${Platform.pathSeparator}test.db',
    );
    await db.init();
    products = ProductRepository(db);
    sales = SaleRepository(db);
    cash = CashRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('completeSale guarda venta y artículos y descuenta stock', () async {
    await _openCash(cash);
    final soda = await _insertProduct(
      products,
      barcode: '7501',
      name: 'Refresco',
      priceCents: 1500,
      stock: 10,
    );
    final chips = await _insertProduct(
      products,
      barcode: '7502',
      name: 'Papas',
      priceCents: 2000,
      stock: 5,
    );

    final result = await db.completeSale(
      items: [
        CartItem(product: soda, quantity: 2),
        CartItem(product: chips, quantity: 1),
      ],
      paidCents: 5000,
    );

    expect(result.totalCents, 5000);
    expect(result.changeCents, 0);

    final all = await sales.getAll();
    expect(all, hasLength(1));
    final sale = all.first;
    expect(sale.totalCents, 5000);
    expect(sale.paidCents, 5000);
    expect(sale.items, hasLength(2));

    expect((await products.byBarcode('7501'))!.stock, 8);
    expect((await products.byBarcode('7502'))!.stock, 4);
  });

  test('completeSale calcula el cambio correctamente', () async {
    await _openCash(cash);
    final item = await _insertProduct(
      products,
      barcode: '1',
      name: 'Artículo',
      priceCents: 7500,
    );

    final result = await db.completeSale(
      items: [CartItem(product: item, quantity: 1)],
      paidCents: 10000,
    );

    expect(result.totalCents, 7500);
    expect(result.changeCents, 2500);
    expect(result.saleId, greaterThan(0));
  });

  test('completeSale requiere turno abierto', () async {
    final item = await _insertProduct(
      products,
      barcode: 'NO-SHIFT',
      name: 'Venta sin turno',
      priceCents: 1000,
    );

    await expectLater(
      db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 1000,
      ),
      throwsA(isA<StateError>()),
    );

    expect(await sales.getAll(), isEmpty);
    expect((await products.byBarcode('NO-SHIFT'))!.stock, 10);
    expect(await cash.getBalance(), 0);
  });

  test('completeSale acumula saldo de caja y registra cada venta', () async {
    await _openCash(cash);
    final a = await _insertProduct(
      products,
      barcode: '1',
      name: 'A',
      priceCents: 1000,
      stock: 5,
    );
    await db.completeSale(
      items: [CartItem(product: a, quantity: 2)],
      paidCents: 5000,
    );
    expect(await cash.getBalance(), 2000);

    final b = await _insertProduct(
      products,
      barcode: '2',
      name: 'B',
      priceCents: 3000,
      stock: 5,
    );
    await db.completeSale(
      items: [CartItem(product: b, quantity: 1)],
      paidCents: 3000,
    );
    expect(await cash.getBalance(), 5000);

    final tx = await cash.getTransactions();
    final ventas = tx.where((t) => t.kind == CashKind.venta).toList();
    expect(ventas, hasLength(2));
    // tx viene ordenado DESC: el último es la primera venta.
    expect(ventas.last.balanceAfterCents, 2000);
    expect(ventas.first.balanceAfterCents, 5000);
  });

  test('completeSale rechaza recibido insuficiente sin dejar datos', () async {
    final item = await _insertProduct(
      products,
      barcode: '1',
      name: 'X',
      priceCents: 4000,
      stock: 3,
    );

    await expectLater(
      db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 1000,
      ),
      throwsArgumentError,
    );

    // Nada se persistió: sin ventas, stock intacto y saldo intacto.
    expect(await sales.getAll(), isEmpty);
    expect((await products.byBarcode('1'))!.stock, 3);
    expect(await cash.getBalance(), 0);
    expect(await cash.getTransactions(), isEmpty);
  });

  test(
    'completeSale rechaza stock modificado y revierte toda la venta',
    () async {
      final item = await _insertProduct(
        products,
        barcode: 'STOCK-RACE',
        name: 'Existencia limitada',
        priceCents: 1000,
        stock: 5,
      );
      await _openCash(cash);
      await InventoryRepository(db).adjustStock(
        productId: item.id!,
        countedStock: 1,
        reason: 'Prueba de stock concurrente',
      );

      await expectLater(
        db.completeSale(
          items: [CartItem(product: item, quantity: 2)],
          paidCents: 2000,
        ),
        throwsA(isA<StateError>()),
      );

      expect(await sales.getAll(), isEmpty);
      expect((await products.byBarcode('STOCK-RACE'))!.stock, 1);
      expect(await cash.getBalance(), 0);
      expect(
        (await cash.getTransactions()).where((tx) => tx.kind == CashKind.venta),
        isEmpty,
      );
    },
  );

  test(
    'caja: rechaza retiros superiores al saldo sin crear movimiento',
    () async {
      await cash.add(kind: CashKind.apertura, amountCents: 5000);
      expect(await cash.getBalance(), 5000);

      await cash.add(kind: CashKind.ingreso, amountCents: 3000);
      expect(await cash.getBalance(), 8000);

      await cash.add(kind: CashKind.retiro, amountCents: 2000);
      expect(await cash.getBalance(), 6000);

      final transactionsBefore = await cash.getTransactions();
      await expectLater(
        cash.add(kind: CashKind.retiro, amountCents: 99999),
        throwsA(isA<StateError>()),
      );
      expect(await cash.getBalance(), 6000);
      final transactionsAfter = await cash.getTransactions();
      expect(transactionsAfter, hasLength(transactionsBefore.length));
      expect(
        transactionsAfter.map((tx) => tx.toMap()).toList(),
        transactionsBefore.map((tx) => tx.toMap()).toList(),
      );
    },
  );

  test(
    'caja reacciona a cambios del repositorio sin refresco manual',
    () async {
      final controller = CashController(repository: cash);
      addTearDown(controller.dispose);
      await controller.refresh();

      final updated = Completer<void>();
      void onChanged() {
        if (controller.balanceCents == 4200 && !controller.loading) {
          updated.complete();
        }
      }

      controller.addListener(onChanged);
      addTearDown(() => controller.removeListener(onChanged));

      await cash.add(kind: CashKind.apertura, amountCents: 4200);
      await updated.future.timeout(const Duration(seconds: 2));

      expect(controller.balanceCents, 4200);
      expect(controller.transactions, hasLength(1));
    },
  );

  test('compras y ajustes actualizan stock con motivo y proveedor', () async {
    final item = await _insertProduct(
      products,
      barcode: 'INV-AUDIT',
      name: 'Producto auditable',
      priceCents: 1500,
      stock: 0,
    );
    final inventory = InventoryRepository(db);
    final supplierId = await inventory.addSupplier(
      name: 'Proveedor Central',
      phone: '5550100',
    );

    await inventory.receivePurchase(
      productId: item.id!,
      supplierId: supplierId,
      quantity: 10,
      unitCostCents: 800,
      reason: 'Factura FC-104',
    );
    expect((await products.byBarcode('INV-AUDIT'))!.stock, 10);

    await inventory.adjustStock(
      productId: item.id!,
      countedStock: 8,
      reason: 'Conteo físico semanal',
    );
    expect((await products.byBarcode('INV-AUDIT'))!.stock, 8);

    final movements = await inventory.getMovements();
    expect(movements, hasLength(2));
    expect(movements.first.quantityDelta, -2);
    expect(movements.first.reason, 'Conteo físico semanal');
    expect(movements.last.supplierName, 'Proveedor Central');
    expect(movements.last.unitCostCents, 800);
    expect(movements.last.quantityDelta, 10);
  });

  test(
    'eliminar producto con stock deja movimiento de baja auditable',
    () async {
      final product = await _insertProduct(
        products,
        barcode: 'DELETE-AUDIT',
        name: 'Producto a retirar',
        priceCents: 500,
        stock: 7,
      );

      await products.delete(product.id!);

      expect(await products.byBarcode('DELETE-AUDIT'), isNull);
      final movement = (await InventoryRepository(db).getMovements()).first;
      expect(movement.productName, 'Producto a retirar');
      expect(movement.quantityDelta, -7);
      expect(movement.stockAfter, 0);
      expect(movement.reason, 'Producto eliminado del catálogo');
    },
  );

  test(
    'devolución parcial repone stock y reembolsa efectivo una vez',
    () async {
      await cash.add(kind: CashKind.apertura, amountCents: 20000);
      final item = await _insertProduct(
        products,
        barcode: 'RETURN-PART',
        name: 'Producto devuelto',
        priceCents: 1000,
        stock: 4,
      );
      final saleResult = await db.completeSale(
        items: [CartItem(product: item, quantity: 3)],
        paidCents: 3000,
      );
      final saleRepository = SaleRepository(db);
      final sale = (await saleRepository.byId(saleResult.saleId))!;

      final refund = await saleRepository.returnItems(
        saleId: sale.id!,
        quantitiesBySaleItemId: {sale.items.single.id!: 1},
        reason: 'Producto defectuoso',
      );

      expect(refund, 1000);
      expect(await cash.getBalance(), 22000);
      expect((await products.byBarcode('RETURN-PART'))!.stock, 2);
      final updatedSale = (await saleRepository.byId(sale.id!))!;
      expect(updatedSale.status, SaleStatus.partialReturn);
      expect(updatedSale.refundedCents, 1000);
      expect(updatedSale.items.single.returnedQuantity, 1);
      expect(updatedSale.returns.single.reason, 'Producto defectuoso');
      expect(updatedSale.returns.single.refundCents, 1000);
      expect((await cash.getTransactions()).first.kind, CashKind.devolucion);

      await expectLater(
        saleRepository.returnItems(
          saleId: sale.id!,
          quantitiesBySaleItemId: {sale.items.single.id!: 3},
          reason: 'Devolución duplicada',
        ),
        throwsA(isA<StateError>()),
      );
    },
  );

  test('cancelación total registra motivo, reembolso y reposición', () async {
    await cash.add(kind: CashKind.apertura, amountCents: 10000);
    final item = await _insertProduct(
      products,
      barcode: 'CANCEL-1',
      name: 'Producto cancelado',
      priceCents: 1250,
      stock: 4,
    );
    final result = await db.completeSale(
      items: [CartItem(product: item, quantity: 2)],
      paidCents: 2500,
    );

    final refunded = await SaleRepository(
      db,
    ).cancel(saleId: result.saleId, reason: 'Venta duplicada');

    expect(refunded, 2500);
    expect(await cash.getBalance(), 10000);
    expect((await products.byBarcode('CANCEL-1'))!.stock, 4);
    final sale = (await SaleRepository(db).byId(result.saleId))!;
    expect(sale.status, SaleStatus.cancelled);
    expect(sale.cancellationReason, 'Venta duplicada');
    expect(sale.items.single.returnedQuantity, 2);
    expect(
      (await InventoryRepository(db).getMovements()).first.quantityDelta,
      2,
    );
  });

  test(
    'cierre guarda esperado, contado y diferencia y protege apertura',
    () async {
      await cash.add(kind: CashKind.apertura, amountCents: 10000);
      final item = await _insertProduct(
        products,
        barcode: 'CLOSE-SALE',
        name: 'Venta del turno',
        priceCents: 1000,
        stock: 3,
      );
      await db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 1000,
      );
      await cash.add(kind: CashKind.ingreso, amountCents: 2500);
      await cash.add(kind: CashKind.retiro, amountCents: 500);

      await expectLater(
        cash.add(kind: CashKind.apertura, amountCents: 2000),
        throwsA(isA<StateError>()),
      );
      expect(await cash.getBalance(), 13000);
      expect(await cash.getSessions(), hasLength(1));

      final closed = await cash.closeRegister(12900);
      expect(closed.expectedCents, 13000);
      expect(closed.countedCents, 12900);
      expect(closed.differenceCents, -100);
      expect(closed.isOpen, isFalse);
      expect(await cash.getActiveSession(), isNull);
      expect(await cash.getBalance(), 0);

      final transactions = await cash.getTransactions();
      expect(transactions.first.kind, CashKind.cierre);
      expect(transactions.first.balanceAfterCents, 0);

      await cash.add(kind: CashKind.apertura, amountCents: 3000);
      expect(await cash.getBalance(), 3000);
      expect(await cash.getSessions(), hasLength(2));
    },
  );

  test('PosController: no cobra si el recibido es menor al total', () async {
    await _insertProduct(
      products,
      barcode: '1',
      name: 'Art',
      priceCents: 5000,
      stock: 2,
    );
    final cashController = CashController(repository: cash);
    await cashController.refresh();
    final pos = PosController(db: db, products: products);

    final events = <PosEvent>[];
    pos.events.listen(events.add);

    await pos.addBarcode('1');
    expect(pos.items, hasLength(1));

    pos.setReceived(3000);
    expect(pos.hasEnoughChange, isFalse);

    final result = await pos.charge();
    expect(result, isNull);
    expect(pos.items, hasLength(1));
    expect(pos.itemCount, 1);
    expect(await sales.getAll(), isEmpty);
    expect(await cash.getBalance(), 0);

    pos.dispose();
    cashController.dispose();
  });

  test(
    'PosController: cobra, limpia el carrito y suma al saldo de caja',
    () async {
      await _insertProduct(
        products,
        barcode: '1',
        name: 'Art',
        priceCents: 2500,
        stock: 4,
      );
      final cashController = CashController(repository: cash);
      await cashController.refresh();
      await cashController.openRegister(10000);
      final pos = PosController(db: db, products: products);

      await pos.addBarcode('1');
      await pos.addBarcode('1'); // cantidad 2
      pos.setReceived(10000);
      final result = await pos.charge();

      expect(result, isNotNull);
      expect(result!.changeCents, 5000);
      expect(pos.items, isEmpty);
      expect(pos.receivedCents, isNull);

      await cashController.refresh();
      expect(cashController.balanceCents, 10000 + 5000);

      pos.dispose();
      cashController.dispose();
    },
  );

  test('addBarcode emite error si el producto no existe', () async {
    final cashController = CashController(repository: cash);
    final pos = PosController(db: db, products: products);

    final firstError = pos.events
        .firstWhere((e) => e.type == PosEventType.error)
        .timeout(const Duration(seconds: 2));

    await pos.addBarcode('000111');
    final error = await firstError;

    expect(pos.items, isEmpty);
    expect(error.message, contains('no encontrado'));

    pos.dispose();
    cashController.dispose();
  });

  test('addBarcode no agrega un producto desactivado', () async {
    await _insertProduct(
      products,
      barcode: '1',
      name: 'Oculto',
      priceCents: 1000,
      stock: 5,
    );
    final cashController = CashController(repository: cash);
    final pos = PosController(db: db, products: products);

    final firstError = pos.events
        .firstWhere((e) => e.type == PosEventType.error)
        .timeout(const Duration(seconds: 2));

    // Se desactiva después de insertarlo.
    final p = (await products.byBarcode('1'))!;
    await products.update(p.copyWith(active: false));

    await pos.addBarcode('1');
    final error = await firstError;

    expect(pos.items, isEmpty);
    expect(error.message, contains('desactivado'));

    pos.dispose();
    cashController.dispose();
  });

  test('saveSaleTicket genera un archivo PDF válido', () async {
    final dir = await Directory.systemTemp.createTemp('pv_ticket_');
    final sale = Sale(
      id: 7,
      createdAt: DateTime(2026, 1, 2, 10, 30),
      totalCents: 1250,
      paidCents: 2000,
      changeCents: 750,
      items: const [
        SaleItem(
          productId: 1,
          barcode: '7501',
          name: 'Refresco',
          priceCents: 1250,
          quantity: 1,
        ),
      ],
    );

    final path = await saveSaleTicket(sale, ticketsDir: dir);
    final file = File(path);
    expect(await file.exists(), isTrue);

    final bytes = await file.readAsBytes();
    expect(bytes.length, greaterThan(1000));
    expect(
      String.fromCharCodes(bytes.take(5)),
      '%PDF-',
      reason: 'El archivo debe ser un PDF',
    );
  });

  test(
    'una BD vieja (v1) migra a v5 sin perder datos ni saldo de caja',
    () async {
      final dir = await Directory.systemTemp.createTemp('pv_mig_');
      final path = '${dir.path}${Platform.pathSeparator}mig.db';

      // Esquema v1 original (sin image_path) con un producto ya guardado.
      final raw = sqlite3.open(path);
      raw.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        price_cents INTEGER NOT NULL CHECK(price_cents >= 0),
        stock INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
      raw.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        total_cents INTEGER NOT NULL,
        paid_cents INTEGER NOT NULL,
        change_cents INTEGER NOT NULL
      )
    ''');
      raw.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        product_id INTEGER,
        barcode TEXT,
        name TEXT NOT NULL,
        price_cents INTEGER NOT NULL,
        quantity INTEGER NOT NULL
      )
    ''');
      raw.execute('''
      CREATE TABLE cash_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        kind TEXT NOT NULL,
        amount_cents INTEGER NOT NULL,
        balance_after_cents INTEGER NOT NULL,
        note TEXT
      )
    ''');
      raw.execute(
        'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      raw.execute(
        "INSERT INTO meta (key, value) VALUES ('cash_balance', '7350')",
      );
      raw.execute('PRAGMA user_version = 1');
      raw.execute(
        "INSERT INTO products (barcode, name, price_cents, stock, active, created_at) "
        "VALUES ('MIG1', 'Producto viejo', 2500, 7, 1, ?)",
        [DateTime(2026, 1, 1).toIso8601String()],
      );
      raw.close();

      final db = AppDatabase.openAt(path);
      await db.init();

      final cols = await (await db.database).rawQuery(
        'PRAGMA table_info(products)',
      );
      expect(cols.map((c) => c['name']), contains('image_path'));
      // Columnas nuevas del esquema v9 disponibles tras migrar.
      expect(
        cols.map((c) => c['name']),
        containsAll([
          'cost_cents',
          'profit_percent',
          'min_stock',
          'uses_inventory',
          'sells_by_weight',
          'department_id',
          'wholesale_price_cents',
          'wholesale_min_quantity',
        ]),
      );
      final departments = await (await db.database).rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'departments'",
      );
      expect(departments, hasLength(1));

      // Columnas de formas de pago del esquema v10.
      final salesCols = await (await db.database).rawQuery(
        'PRAGMA table_info(sales)',
      );
      expect(
        salesCols.map((c) => c['name']),
        containsAll(['payment_method', 'payment_reference', 'session_id']),
      );
      final legacyMethod = await (await db.database).rawQuery(
        'SELECT payment_method FROM sales LIMIT 1',
      );
      // Las ventas preexistentes quedan como efectivo.
      if (legacyMethod.isNotEmpty) {
        expect(legacyMethod.first['payment_method'], 'cash');
      }

      final repo = ProductRepository(db);
      final seeded = await repo.byBarcode('MIG1');
      expect(seeded, isNotNull);
      expect(seeded!.name, 'Producto viejo');
      expect(seeded.priceCents, 2500);
      // Defaults aplicados a productos preexistentes.
      expect(seeded.costCents, 0);
      expect(seeded.profitPercent, 20);
      expect(seeded.usesInventory, isTrue);
      expect(seeded.sellsByWeight, isFalse);

      // La columna nueva permite guardar una foto.
      await repo.update(seeded.copyWith(imagePath: 'C:/fotos/mig.jpg'));
      final updated = await repo.byBarcode('MIG1');
      expect(updated!.imagePath, 'C:/fotos/mig.jpg');
      final migratedCash = CashRepository(db);
      expect(await migratedCash.getBalance(), 7350);
      final migratedSession = await migratedCash.getActiveSession();
      expect(migratedSession, isNotNull);
      expect(migratedSession!.openingCents, 7350);

      await db.close();
    },
  );

  test('el respaldo restaura productos, ventas, caja e imágenes', () async {
    await _openCash(cash);
    final sourceImages = Directory('${testDirectory.path}/source_images');
    await sourceImages.create();
    final sourceImage = File('${sourceImages.path}/product.jpg');
    await sourceImage.writeAsBytes([1, 2, 3, 4, 5]);

    await products.insert(
      Product(
        barcode: 'BACKUP-1',
        name: 'Producto respaldado',
        priceCents: 2500,
        stock: 5,
        imagePath: sourceImage.path,
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    final product = (await products.byBarcode('BACKUP-1'))!;
    await db.completeSale(
      items: [CartItem(product: product, quantity: 1)],
      paidCents: 3000,
    );
    await cash.add(
      kind: CashKind.ingreso,
      amountCents: 1000,
      note: 'Prueba de respaldo',
    );

    final backupBytes = await BackupService(
      database: db,
      productImagesDir: sourceImages,
    ).createBackup();
    final restoredDb = AppDatabase.openAt('${testDirectory.path}/restored.db');
    await restoredDb.init();
    try {
      final restoredImages = Directory('${testDirectory.path}/restored_images');
      await BackupService(
        database: restoredDb,
        productImagesDir: restoredImages,
      ).restoreBackup(backupBytes);

      final restoredProducts = ProductRepository(restoredDb);
      final restoredProduct = (await restoredProducts.byBarcode('BACKUP-1'))!;
      expect(restoredProduct.stock, 4);
      // La foto se guarda como nombre de archivo (relativo a la carpeta de
      // fotos), no como ruta absoluta.
      expect(restoredProduct.imagePath, isNot(sourceImage.path));
      expect(p.isAbsolute(restoredProduct.imagePath!), isFalse);
      final restoredImageFile = File(
        p.join(restoredImages.path, restoredProduct.imagePath!),
      );
      expect(await restoredImageFile.readAsBytes(), [1, 2, 3, 4, 5]);

      final restoredSales = await SaleRepository(restoredDb).getAll();
      expect(restoredSales, hasLength(1));
      expect(restoredSales.single.items.single.name, 'Producto respaldado');
      expect(await CashRepository(restoredDb).getBalance(), 3500);
    } finally {
      await restoredDb.close();
    }
  });

  test('un respaldo inválido no modifica la base de datos actual', () async {
    await _insertProduct(
      products,
      barcode: 'KEEP-1',
      name: 'Conservar',
      priceCents: 1000,
    );
    final service = BackupService(database: db);

    await expectLater(
      service.restoreBackup(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(anything),
    );

    expect(await products.byBarcode('KEEP-1'), isNotNull);
  });

  test('restaurar respaldo v2 conserva el efectivo como turno abierto', () async {
    final legacyPath = '${testDirectory.path}/legacy_v2.db';
    final legacy = sqlite3.open(legacyPath);
    legacy.execute('''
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
    legacy.execute(
      'CREATE TABLE sales (id INTEGER PRIMARY KEY, created_at TEXT NOT NULL, '
      'total_cents INTEGER NOT NULL, paid_cents INTEGER NOT NULL, '
      'change_cents INTEGER NOT NULL)',
    );
    legacy.execute(
      'CREATE TABLE sale_items (id INTEGER PRIMARY KEY, sale_id INTEGER NOT NULL, '
      'product_id INTEGER, barcode TEXT, name TEXT NOT NULL, '
      'price_cents INTEGER NOT NULL, quantity INTEGER NOT NULL)',
    );
    legacy.execute(
      'CREATE TABLE cash_transactions (id INTEGER PRIMARY KEY, '
      'created_at TEXT NOT NULL, kind TEXT NOT NULL, amount_cents INTEGER NOT NULL, '
      'balance_after_cents INTEGER NOT NULL, note TEXT)',
    );
    legacy.execute(
      'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    legacy.execute(
      "INSERT INTO meta (key, value) VALUES ('cash_balance', '4850')",
    );
    legacy.execute('PRAGMA user_version = 2');
    legacy.close();

    final archive = Archive();
    final databaseBytes = await File(legacyPath).readAsBytes();
    archive.addFile(
      ArchiveFile('database.sqlite', databaseBytes.length, databaseBytes),
    );
    final manifestBytes = utf8.encode(
      jsonEncode({
        'format': 'punto_venta_backup',
        'formatVersion': 1,
        'schemaVersion': 2,
        'createdAt': DateTime(2026, 1, 1).toIso8601String(),
        'images': <String, String>{},
      }),
    );
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );
    final bytes = ZipEncoder().encode(archive);

    await BackupService(
      database: db,
      productImagesDir: Directory('${testDirectory.path}/legacy_images'),
    ).restoreBackup(Uint8List.fromList(bytes));

    expect(await cash.getBalance(), 4850);
    final activeSession = await cash.getActiveSession();
    expect(activeSession, isNotNull);
    expect(activeSession!.openingCents, 4850);
  });

  test('productos y ventas notifican cambios después de persistir', () async {
    await _openCash(cash);
    var notifications = 0;
    void onChanged() => notifications++;
    db.dataChanges.addListener(onChanged);
    addTearDown(() => db.dataChanges.removeListener(onChanged));

    final item = await _insertProduct(
      products,
      barcode: 'LIVE-1',
      name: 'Cambio en vivo',
      priceCents: 1000,
      stock: 3,
    );
    expect(notifications, 1);

    await db.completeSale(
      items: [CartItem(product: item, quantity: 1)],
      paidCents: 1000,
    );
    expect(notifications, 2);

    await products.update(item.copyWith(name: 'Nombre actualizado'));
    expect(notifications, 3);
  });

  test('configuración fiscal persiste y POS calcula ambos modos', () async {
    final settingsRepository = BusinessSettingsRepository(db);
    final settings = BusinessSettingsController(repository: settingsRepository);
    await settings.load();
    await settings.save(
      const BusinessSettings(
        businessName: 'Tienda Ejemplo',
        currencyCode: 'USD',
        currencySymbol: r'US$',
        locale: 'en_US',
        taxRateBasisPoints: 1600,
        taxMode: TaxMode.included,
      ),
    );

    final savedSettings = await settingsRepository.getSettings();
    expect(savedSettings.businessName, 'Tienda Ejemplo');
    expect(savedSettings.currencyCode, 'USD');
    expect(savedSettings.taxRateBasisPoints, 1600);

    await cash.add(kind: CashKind.apertura, amountCents: 0);
    final includedProduct = await _insertProduct(
      products,
      barcode: 'TAX-INCLUDED',
      name: 'Precio con impuesto incluido',
      priceCents: 11600,
      stock: 2,
    );
    final pos = PosController(db: db, products: products, settings: settings);
    await pos.addBarcode(includedProduct.barcode);
    expect(pos.subtotalCents, 10000);
    expect(pos.taxCents, 1600);
    expect(pos.totalCents, 11600);

    pos.setReceived(11600);
    final result = await pos.charge();
    expect(result!.totalCents, 11600);
    final savedSale = (await sales.byId(result.saleId))!;
    expect(savedSale.subtotalCents, 10000);
    expect(savedSale.taxCents, 1600);

    await settings.save(
      const BusinessSettings(
        businessName: 'Tienda Ejemplo',
        currencyCode: 'USD',
        currencySymbol: r'US$',
        locale: 'en_US',
        taxRateBasisPoints: 1600,
        taxMode: TaxMode.added,
      ),
    );
    final addedProduct = await _insertProduct(
      products,
      barcode: 'TAX-ADDED',
      name: 'Precio antes de impuesto',
      priceCents: 10000,
      stock: 2,
    );
    await pos.addBarcode(addedProduct.barcode);
    expect(pos.subtotalCents, 10000);
    expect(pos.taxCents, 1600);
    expect(pos.totalCents, 11600);

    pos.dispose();
    await settings.save(const BusinessSettings());
    settings.dispose();
  });

  group('Formas de pago (Fase 2)', () {
    test('la venta en efectivo suma al cajón y guarda el método', () async {
      await _openCash(cash);
      final item = await _insertProduct(
        products,
        barcode: 'P1',
        name: 'Cuaderno',
        priceCents: 2500,
        stock: 5,
      );

      final result = await db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 3000,
      );

      expect(result.paymentMethod, PaymentMethod.cash);
      expect(result.changeCents, 500);
      expect(await cash.getBalance(), 2500);
      final sale = (await sales.byId(result.saleId))!;
      expect(sale.paymentMethod, PaymentMethod.cash);
      expect(sale.paymentReference, isNull);
    });

    test('tarjeta registra la venta pero no toca el efectivo del cajón',
        () async {
      await _openCash(cash);
      final item = await _insertProduct(
        products,
        barcode: 'P2',
        name: 'Mochila',
        priceCents: 40000,
        stock: 3,
      );

      final result = await db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 0,
        paymentMethod: PaymentMethod.card,
        paymentReference: 'AUTH-9931',
      );

      expect(result.paymentMethod, PaymentMethod.card);
      expect(result.changeCents, 0);
      expect(result.paidCents, 40000);
      expect(await cash.getBalance(), 0);
      final transactions = await cash.getTransactions();
      expect(transactions.where((t) => t.kind == CashKind.venta), isEmpty);
      expect((await products.byBarcode('P2'))!.stock, 2);

      final sale = (await sales.byId(result.saleId))!;
      expect(sale.paymentMethod, PaymentMethod.card);
      expect(sale.paymentReference, 'AUTH-9931');
    });

    test('transferencia guarda referencia y deja el cajón intacto', () async {
      await _openCash(cash);
      final item = await _insertProduct(
        products,
        barcode: 'P3',
        name: 'Impresión',
        priceCents: 500,
        stock: 100,
      );

      final result = await db.completeSale(
        items: [CartItem(product: item, quantity: 2)],
        paidCents: 0,
        paymentMethod: PaymentMethod.transfer,
        paymentReference: '  4477  ',
      );

      expect(result.paymentMethod, PaymentMethod.transfer);
      expect(result.paymentReference, '4477');
      expect(await cash.getBalance(), 0);
      expect((await sales.byId(result.saleId))!.paymentReference, '4477');
    });

    test('el desglose del corte separa efectivo, tarjeta y transferencia',
        () async {
      await _openCash(cash);
      final item = await _insertProduct(
        products,
        barcode: 'P4',
        name: 'Producto',
        priceCents: 1000,
        stock: 50,
      );
      final session = (await cash.getActiveSession())!;

      await db.completeSale(
        items: [CartItem(product: item, quantity: 1)],
        paidCents: 1000,
      );
      await db.completeSale(
        items: [CartItem(product: item, quantity: 2)],
        paidCents: 0,
        paymentMethod: PaymentMethod.card,
      );
      await db.completeSale(
        items: [CartItem(product: item, quantity: 3)],
        paidCents: 0,
        paymentMethod: PaymentMethod.transfer,
      );

      final totals = await cash.salesTotalsByPaymentMethod(session.id);
      expect(totals[PaymentMethod.cash], 1000);
      expect(totals[PaymentMethod.card], 2000);
      expect(totals[PaymentMethod.transfer], 3000);
      // Solo el efectivo entró al cajón.
      expect(await cash.getBalance(), 1000);
    });

    test('PosController: cobra con tarjeta sin monto recibido', () async {
      await cash.add(kind: CashKind.apertura, amountCents: 0);
      final item = await _insertProduct(
        products,
        barcode: 'P5',
        name: 'Artículo',
        priceCents: 1500,
        stock: 5,
      );
      final pos = PosController(db: db, products: products);
      await pos.addBarcode(item.barcode);

      pos.setPaymentMethod(PaymentMethod.card);
      expect(pos.isCash, isFalse);
      expect(pos.canCharge, isTrue);
      expect(pos.changeCents, 0);

      final result = await pos.charge();
      expect(result, isNotNull);
      expect(result!.paymentMethod, PaymentMethod.card);
      expect(await cash.getBalance(), 0);
      // Tras cobrar vuelve al método por defecto (efectivo).
      expect(pos.paymentMethod, PaymentMethod.cash);

      pos.dispose();
    });
  });
}
