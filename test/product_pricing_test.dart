import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:punto_venta/core/database.dart';
import 'package:punto_venta/models.dart';
import 'package:punto_venta/repositories.dart';
import 'package:punto_venta/state/business_settings_controller.dart';
import 'package:punto_venta/state/pos_controller.dart';

Product _product({
  int priceCents = 1000,
  int costCents = 0,
  int? wholesalePriceCents,
  int? wholesaleMinQuantity,
  bool usesInventory = true,
}) => Product(
  barcode: 'X',
  name: 'Producto',
  priceCents: priceCents,
  costCents: costCents,
  wholesalePriceCents: wholesalePriceCents,
  wholesaleMinQuantity: wholesaleMinQuantity,
  usesInventory: usesInventory,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  group('Pricing: precio y ganancia', () {
    test('precio a partir del costo con 20% de ganancia', () {
      expect(
        Pricing.priceFromCost(costCents: 1000, profitPercent: 20),
        1200,
      );
    });

    test('precio con costo 0 es 0 (no hay base de cálculo)', () {
      expect(Pricing.priceFromCost(costCents: 0, profitPercent: 50), 0);
      expect(Pricing.priceFromCost(costCents: 0, profitPercent: 0), 0);
    });

    test('redondea al centavo más cercano', () {
      // 333 * 1.20 = 399.6 -> 400
      expect(Pricing.priceFromCost(costCents: 333, profitPercent: 20), 400);
    });

    test('porcentaje de ganancia a partir del precio', () {
      expect(
        Pricing.profitPercentFromPrice(costCents: 1000, priceCents: 1200),
        20,
      );
    });

    test('porcentaje de ganancia negativo cuando se vende bajo el costo', () {
      expect(
        Pricing.profitPercentFromPrice(costCents: 1000, priceCents: 750),
        -25,
      );
    });

    test('porcentaje de ganancia es null si el costo es 0', () {
      expect(
        Pricing.profitPercentFromPrice(costCents: 0, priceCents: 1000),
        isNull,
      );
    });

    test('utilidad por pieza es precio menos costo', () {
      expect(Pricing.unitProfitCents(costCents: 400, priceCents: 600), 200);
      expect(Pricing.unitProfitCents(costCents: 600, priceCents: 400), -200);
    });

    test('precio y ganancia son inversos (ida y vuelta)', () {
      final price = Pricing.priceFromCost(costCents: 800, profitPercent: 25);
      expect(price, 1000);
      expect(
        Pricing.profitPercentFromPrice(costCents: 800, priceCents: price),
        25,
      );
    });
  });

  group('Pricing: mayoreo', () {
    final product = _product(
      priceCents: 600,
      wholesalePriceCents: 500,
      wholesaleMinQuantity: 12,
    );

    test('usa el precio normal por debajo del mínimo', () {
      expect(Pricing.unitPriceCents(product, 1), 600);
      expect(Pricing.unitPriceCents(product, 11), 600);
    });

    test('usa el precio de mayoreo al alcanzar el mínimo', () {
      expect(Pricing.unitPriceCents(product, 12), 500);
      expect(Pricing.unitPriceCents(product, 20), 500);
    });

    test('el importe de línea aplica el precio de mayoreo', () {
      expect(Pricing.lineTotalCents(product, 11), 6600);
      expect(Pricing.lineTotalCents(product, 12), 6000);
    });

    test('sin configuración de mayoreo siempre usa el precio normal', () {
      final plain = _product(priceCents: 600);
      expect(Pricing.unitPriceCents(plain, 100), 600);
    });

    test('ignora el mayoreo si el mínimo es 0 o negativo', () {
      final invalid = _product(
        priceCents: 600,
        wholesalePriceCents: 100,
        wholesaleMinQuantity: 0,
      );
      expect(Pricing.unitPriceCents(invalid, 50), 600);
    });
  });

  group('Descuento de inventario al cobrar', () {
    late AppDatabase db;
    late ProductRepository products;
    late SaleRepository sales;
    late CashRepository cash;
    late Directory testDirectory;

    setUp(() async {
      testDirectory = await Directory.systemTemp.createTemp('pv_pricing_');
      db = AppDatabase.openAt(
        '${testDirectory.path}${Platform.pathSeparator}test.db',
      );
      await db.init();
      products = ProductRepository(db);
      sales = SaleRepository(db);
      cash = CashRepository(db);
      await cash.add(kind: CashKind.apertura, amountCents: 0);
    });

    tearDown(() async {
      await db.close();
    });

    test('descuenta existencias y guarda el costo unitario de la venta',
        () async {
      await products.insert(
        Product(
          barcode: 'COST',
          name: 'Con costo',
          priceCents: 2000,
          costCents: 1200,
          stock: 10,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final product = (await products.byBarcode('COST'))!;

      await db.completeSale(
        items: [CartItem(product: product, quantity: 3)],
        paidCents: 6000,
      );

      expect((await products.byBarcode('COST'))!.stock, 7);
      final sale = (await sales.getAll()).single;
      expect(sale.items.single.unitCostCents, 1200);
    });

    test('el costo guardado no cambia si luego se edita el producto', () async {
      await products.insert(
        Product(
          barcode: 'SNAP',
          name: 'Congelado',
          priceCents: 2000,
          costCents: 1200,
          stock: 5,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final product = (await products.byBarcode('SNAP'))!;
      await db.completeSale(
        items: [CartItem(product: product, quantity: 1)],
        paidCents: 2000,
      );

      await products.update(product.copyWith(costCents: 999));

      final sale = (await sales.getAll()).single;
      expect(sale.items.single.unitCostCents, 1200);
    });

    test('no descuenta existencias si el producto no usa inventario',
        () async {
      await products.insert(
        Product(
          barcode: 'SERV',
          name: 'Servicio de copias',
          priceCents: 200,
          usesInventory: false,
          stock: 0,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final product = (await products.byBarcode('SERV'))!;

      await db.completeSale(
        items: [CartItem(product: product, quantity: 50)],
        paidCents: 10000,
      );

      expect((await products.byBarcode('SERV'))!.stock, 0);
      final movements = await InventoryRepository(db).getMovements();
      expect(movements, isEmpty);
    });

    test('las líneas "Varios" no generan movimiento de inventario', () async {
      final varios = Product(
        barcode: '',
        name: 'Varios',
        priceCents: 500,
        usesInventory: false,
        createdAt: DateTime(2026, 1, 1),
      );

      await db.completeSale(
        items: [CartItem(product: varios, quantity: 2)],
        paidCents: 1000,
      );

      final movements = await InventoryRepository(db).getMovements();
      expect(movements, isEmpty);
      expect((await sales.getAll()).single.items.single.name, 'Varios');
    });

    test('permite sobreventa con existencia negativa si no hay bloqueo estricto',
        () async {
      await products.insert(
        Product(
          barcode: 'OVER',
          name: 'Sobrevendido',
          priceCents: 1000,
          stock: 2,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final product = (await products.byBarcode('OVER'))!;

      await db.completeSale(
        items: [CartItem(product: product, quantity: 5)],
        paidCents: 5000,
        enforceStockLimit: false,
      );

      expect((await products.byBarcode('OVER'))!.stock, -3);
    });

    test('bloquea la sobreventa con bloqueo estricto', () async {
      await products.insert(
        Product(
          barcode: 'STRICT',
          name: 'Estricto',
          priceCents: 1000,
          stock: 2,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final product = (await products.byBarcode('STRICT'))!;

      await expectLater(
        db.completeSale(
          items: [CartItem(product: product, quantity: 5)],
          paidCents: 5000,
          enforceStockLimit: true,
        ),
        throwsA(isA<StateError>()),
      );
      expect((await products.byBarcode('STRICT'))!.stock, 2);
    });
  });

  group('Venta: aviso frente a bloqueo de existencias', () {
    late AppDatabase db;
    late ProductRepository products;
    late Directory testDirectory;

    setUp(() async {
      testDirectory = await Directory.systemTemp.createTemp('pv_pos_');
      db = AppDatabase.openAt(
        '${testDirectory.path}${Platform.pathSeparator}test.db',
      );
      await db.init();
      products = ProductRepository(db);
      await products.insert(
        Product(
          barcode: 'LOW',
          name: 'Escaso',
          priceCents: 1000,
          stock: 1,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('advierte pero permite vender de más sin bloqueo estricto', () async {
      final pos = PosController(db: db, products: products);
      final events = <PosEvent>[];
      final subscription = pos.events.listen(events.add);

      await pos.addBarcode('LOW');
      await pos.addBarcode('LOW');
      await Future<void>.delayed(Duration.zero);

      expect(pos.items.single.quantity, 2);
      expect(events.any((event) => event.type == PosEventType.warning), isTrue);

      await subscription.cancel();
      pos.dispose();
    });

    test('bloquea la sobreventa con bloqueo estricto activado', () async {
      final settingsController = BusinessSettingsController(
        repository: BusinessSettingsRepository(db),
      );
      await settingsController.save(
        const BusinessSettings(strictStockBlocking: true),
      );
      final pos = PosController(
        db: db,
        products: products,
        settings: settingsController,
      );
      final events = <PosEvent>[];
      final subscription = pos.events.listen(events.add);

      await pos.addBarcode('LOW');
      await pos.addBarcode('LOW');
      await Future<void>.delayed(Duration.zero);

      expect(pos.items.single.quantity, 1);
      expect(events.any((event) => event.type == PosEventType.error), isTrue);

      await subscription.cancel();
      pos.dispose();
      settingsController.dispose();
    });

    test('los productos sin inventario nunca se limitan', () async {
      await products.insert(
        Product(
          barcode: 'SERV',
          name: 'Copias',
          priceCents: 200,
          usesInventory: false,
          stock: 0,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final pos = PosController(db: db, products: products);

      for (var i = 0; i < 5; i++) {
        await pos.addBarcode('SERV');
      }

      expect(pos.items.single.quantity, 5);
      pos.dispose();
    });
  });
}
