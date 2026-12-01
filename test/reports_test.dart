import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:punto_venta/core/database.dart';
import 'package:punto_venta/core/reports.dart';
import 'package:punto_venta/models.dart';
import 'package:punto_venta/repositories.dart';

SalesBucketRow _bucket(
  DateTime at, {
  int revenue = 0,
  int cost = 0,
  int noCost = 0,
  int count = 1,
}) => SalesBucketRow(
  bucket: at,
  revenueCents: revenue,
  costCents: cost,
  noCostRevenueCents: noCost,
  salesCount: count,
);

/// Inserta una venta de prueba directamente, controlando fecha, estado y forma
/// de pago (evita depender del turno de caja y de `DateTime.now`).
Future<void> _insertSale(
  AppDatabase db, {
  required DateTime at,
  required String method,
  required List<Map<String, Object?>> items,
  String status = 'completed',
}) async {
  final raw = await db.database;
  final saleId = await raw.insert('sales', {
    'created_at': at.toIso8601String(),
    'total_cents': 0,
    'paid_cents': 0,
    'change_cents': 0,
    'status': status,
    'payment_method': method,
  });
  for (final item in items) {
    await raw.insert('sale_items', {
      'sale_id': saleId,
      'product_id': null,
      'barcode': null,
      'returned_quantity': 0,
      'subtotal_cents': 0,
      'tax_cents': 0,
      'total_cents': 0,
      ...item,
    });
  }
}

void main() {
  group('rangeForPeriod', () {
    // 2 de diciembre de 2026 es miércoles.
    final now = DateTime(2026, 12, 2, 15, 30);

    test('hoy cubre el día en curso', () {
      final range = rangeForPeriod(ReportPeriod.today, now);
      expect(range.start, DateTime(2026, 12, 2));
      expect(range.end, DateTime(2026, 12, 3));
    });

    test('la semana empieza en lunes', () {
      final range = rangeForPeriod(ReportPeriod.week, now);
      expect(range.start, DateTime(2026, 11, 30));
      expect(range.end, DateTime(2026, 12, 7));
    });

    test('el mes cubre de inicio a inicio del siguiente', () {
      final range = rangeForPeriod(ReportPeriod.month, now);
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2027, 1, 1));
    });

    test('el año cubre el año calendario', () {
      final range = rangeForPeriod(ReportPeriod.year, now);
      expect(range.start, DateTime(2026, 1, 1));
      expect(range.end, DateTime(2027, 1, 1));
    });

    test('personalizado usa el rango dado', () {
      final custom = DateRange(DateTime(2026, 5, 1), DateTime(2026, 5, 10));
      final range = rangeForPeriod(
        ReportPeriod.custom,
        now,
        custom: custom,
      );
      expect(range.start, DateTime(2026, 5, 1));
      expect(range.end, DateTime(2026, 5, 10));
    });
  });

  test('el rango anterior tiene la misma duración y termina donde empieza', () {
    final range = DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 8));
    expect(range.previous.start, DateTime(2026, 11, 24));
    expect(range.previous.end, DateTime(2026, 12, 1));
  });

  test('totalsFromBuckets suma y excluye las líneas sin costo de la utilidad', () {
    final rows = [
      _bucket(
        DateTime(2026, 12, 1, 10),
        revenue: 2000,
        cost: 800,
        noCost: 500,
        count: 2,
      ),
      _bucket(DateTime(2026, 12, 1, 15), revenue: 1000, cost: 400, count: 1),
    ];
    final totals = totalsFromBuckets(rows);
    expect(totals.revenueCents, 3000);
    expect(totals.noCostRevenueCents, 500);
    expect(totals.profitCents, 3000 - 500 - 1200);
    expect(totals.salesCount, 3);
    expect(totals.averageTicketCents, 1000);
  });

  test('el ticket promedio es cero sin ventas', () {
    expect(ReportTotals.empty.averageTicketCents, 0);
  });

  test('trendFromBuckets agrupa por hora en Hoy', () {
    final rows = [
      _bucket(DateTime(2026, 12, 2, 9), revenue: 1000, cost: 300),
      _bucket(DateTime(2026, 12, 2, 14), revenue: 2000, cost: 500),
    ];
    final trend = trendFromBuckets(rows, ReportPeriod.today);
    expect(trend.map((point) => point.label), ['09h', '14h']);
    expect(trend.first.revenueCents, 1000);
    expect(trend.first.profitCents, 700);
  });

  test('trendFromBuckets agrupa por día en Semana', () {
    final rows = [
      _bucket(DateTime(2026, 12, 1, 9), revenue: 1000),
      _bucket(DateTime(2026, 12, 1, 18), revenue: 500),
      _bucket(DateTime(2026, 12, 3, 12), revenue: 700),
    ];
    final trend = trendFromBuckets(rows, ReportPeriod.week);
    expect(trend, hasLength(2));
    expect(trend[0].label, '01/12');
    expect(trend[0].revenueCents, 1500);
    expect(trend[1].label, '03/12');
    expect(trend[1].revenueCents, 700);
  });

  test('trendFromBuckets agrupa por mes en Año', () {
    final rows = [
      _bucket(DateTime(2026, 1, 15, 9), revenue: 100),
      _bucket(DateTime(2026, 3, 15, 9), revenue: 200),
    ];
    final trend = trendFromBuckets(rows, ReportPeriod.year);
    expect(trend.map((point) => point.label), ['ene', 'mar']);
  });

  test('hourlyFromBuckets devuelve las 24 horas del día', () {
    final rows = [
      _bucket(DateTime(2026, 12, 1, 9), revenue: 1000),
      _bucket(DateTime(2026, 12, 1, 9), revenue: 500),
      _bucket(DateTime(2026, 12, 1, 14), revenue: 700),
    ];
    final hourly = hourlyFromBuckets(rows);
    expect(hourly, hasLength(24));
    expect(hourly[9].revenueCents, 1500);
    expect(hourly[14].revenueCents, 700);
    expect(hourly[0].revenueCents, 0);
  });

  test('percentChange es nulo sin base previa', () {
    expect(percentChange(112, 100), closeTo(0.12, 1e-9));
    expect(percentChange(50, 0), isNull);
  });

  test('formatPercentChange incluye el signo', () {
    expect(formatPercentChange(0.12), '+12%');
    expect(formatPercentChange(-0.03), '-3%');
    expect(formatPercentChange(0), '0%');
  });

  group('ReportRepository', () {
    late AppDatabase db;
    late ReportRepository reports;
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('pv_reports_');
      db = AppDatabase.openAt(
        '${directory.path}${Platform.pathSeparator}reports.db',
      );
      await db.init();
      reports = ReportRepository(db);
    });

    tearDown(() async {
      await db.close();
      await directory.delete(recursive: true);
    });

    final range = DateRange(DateTime(2026, 3, 1), DateTime(2026, 3, 8));

    test('salesBuckets agrupa por hora y separa las líneas sin costo', () async {
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10, 15),
        method: 'cash',
        items: [
          {
            'barcode': 'A',
            'name': 'Cuaderno',
            'price_cents': 1000,
            'quantity': 2,
            'unit_cost_cents': 400,
          },
        ],
      );
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10, 45),
        method: 'cash',
        items: [
          {
            'barcode': 'B',
            'name': 'Lápiz',
            'price_cents': 500,
            'quantity': 1,
            'unit_cost_cents': 0,
          },
        ],
      );
      await _insertSale(
        db,
        at: DateTime(2026, 3, 3, 15),
        method: 'card',
        items: [
          {
            'barcode': 'A',
            'name': 'Cuaderno',
            'price_cents': 1000,
            'quantity': 1,
            'unit_cost_cents': 400,
          },
        ],
      );

      final buckets = await reports.salesBuckets(range);
      expect(buckets, hasLength(2));
      expect(buckets[0].bucket, DateTime(2026, 3, 2, 10));
      expect(buckets[0].revenueCents, 2500);
      expect(buckets[0].costCents, 800);
      expect(buckets[0].noCostRevenueCents, 500);
      expect(buckets[0].salesCount, 2);

      final totals = totalsFromBuckets(buckets);
      expect(totals.revenueCents, 3500);
      expect(totals.profitCents, 3500 - 500 - 1200);
      expect(totals.salesCount, 3);
    });

    test('excluye ventas canceladas y fuera del rango', () async {
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10),
        method: 'cash',
        status: 'cancelled',
        items: [
          {
            'name': 'Cuaderno',
            'price_cents': 1000,
            'quantity': 5,
            'unit_cost_cents': 400,
          },
        ],
      );
      await _insertSale(
        db,
        at: DateTime(2026, 3, 9, 10),
        method: 'cash',
        items: [
          {
            'name': 'Cuaderno',
            'price_cents': 1000,
            'quantity': 1,
            'unit_cost_cents': 400,
          },
        ],
      );

      expect(await reports.salesBuckets(range), isEmpty);
      expect(await reports.productSales(range), isEmpty);
      expect(await reports.paymentTotals(range), isEmpty);
    });

    test('las devoluciones reducen el importe neto', () async {
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10),
        method: 'cash',
        items: [
          {
            'name': 'Cuaderno',
            'price_cents': 1000,
            'quantity': 3,
            'returned_quantity': 1,
            'unit_cost_cents': 400,
          },
        ],
      );
      final totals = totalsFromBuckets(await reports.salesBuckets(range));
      expect(totals.revenueCents, 2000);
      expect(totals.profitCents, 2000 - 800);
    });

    test('paymentTotals agrupa por forma de pago', () async {
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10),
        method: 'cash',
        items: [
          {'name': 'A', 'price_cents': 1000, 'quantity': 2, 'unit_cost_cents': 0},
        ],
      );
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 11),
        method: 'card',
        items: [
          {'name': 'B', 'price_cents': 500, 'quantity': 1, 'unit_cost_cents': 0},
        ],
      );

      final payments = await reports.paymentTotals(range);
      final byMethod = {
        for (final payment in payments) payment.method: payment.totalCents,
      };
      expect(byMethod[PaymentMethod.cash], 2000);
      expect(byMethod[PaymentMethod.card], 500);
    });

    test('productSales ordena por unidades y permite el orden inverso', () async {
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10),
        method: 'cash',
        items: [
          {
            'name': 'Cuaderno',
            'barcode': 'C',
            'price_cents': 1000,
            'quantity': 3,
            'unit_cost_cents': 400,
          },
        ],
      );
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 11),
        method: 'cash',
        items: [
          {
            'name': 'Lápiz',
            'barcode': 'L',
            'price_cents': 200,
            'quantity': 5,
            'unit_cost_cents': 50,
          },
        ],
      );

      final top = await reports.productSales(range);
      expect(top.first.name, 'Lápiz');
      expect(top.first.quantity, 5);
      expect(top.first.profitCents, 1000 - 250);

      final bottom = await reports.productSales(range, ascending: true);
      expect(bottom.first.name, 'Cuaderno');
    });

    test('inactiveProductsWithStock solo lista los de stock sin ventas', () async {
      final products = ProductRepository(db);
      await products.insert(
        Product(
          barcode: 'SOLD',
          name: 'Vendido',
          priceCents: 1000,
          stock: 5,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await products.insert(
        Product(
          barcode: 'IDLE',
          name: 'Sin movimiento',
          priceCents: 1000,
          stock: 7,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final sold = (await products.byBarcode('SOLD'))!;
      await _insertSale(
        db,
        at: DateTime(2026, 3, 2, 10),
        method: 'cash',
        items: [
          {
            'product_id': sold.id,
            'barcode': 'SOLD',
            'name': 'Vendido',
            'price_cents': 1000,
            'quantity': 1,
            'unit_cost_cents': 400,
          },
        ],
      );

      final inactive = await reports.inactiveProductsWithStock(range);
      final barcodes = inactive.map((product) => product.barcode);
      expect(barcodes, contains('IDLE'));
      expect(barcodes, isNot(contains('SOLD')));
    });

    test('inventoryValuation y su desglose usan existencia × costo', () async {
      final products = ProductRepository(db);
      await products.insert(
        Product(
          barcode: 'CON',
          name: 'Con costo',
          priceCents: 1000,
          costCents: 300,
          stock: 4,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await products.insert(
        Product(
          barcode: 'SIN',
          name: 'Sin costo',
          priceCents: 1000,
          stock: 2,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await products.insert(
        Product(
          barcode: 'VACIO',
          name: 'Sin existencia',
          priceCents: 1000,
          costCents: 500,
          stock: 0,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final valuation = await reports.inventoryValuation();
      expect(valuation.valueCents, 4 * 300);
      expect(valuation.productsWithCost, 1);
      expect(valuation.productsMissingCost, 1);

      final breakdown = await reports.inventoryValueByProduct();
      expect(breakdown.map((row) => row.name), ['Con costo']);
      expect(breakdown.first.stock, 4);
      expect(breakdown.first.valueCents, 1200);
    });
  });
}
