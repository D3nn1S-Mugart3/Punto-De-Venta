import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:punto_venta/core/money.dart';
import 'package:punto_venta/models.dart';
import 'package:punto_venta/ui/app_theme.dart';
import 'package:punto_venta/ui/products_screen.dart';

void main() {
  testWidgets('cancelar al quitar una foto conserva el archivo original', (
    tester,
  ) async {
    final directory = await tester.runAsync(
      () => Directory.systemTemp.createTemp('pv_photo_edit_'),
    );
    expect(directory, isNotNull);
    final image = File('${directory!.path}/product.jpg');
    await tester.runAsync(() => image.writeAsBytes([1, 2, 3]));
    final product = Product(
      id: 1,
      barcode: 'PHOTO-1',
      name: 'Producto con foto',
      priceCents: 1000,
      stock: 1,
      imagePath: image.path,
      createdAt: DateTime(2026, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ProductEditor(initial: product),
              ),
              child: const Text('Editar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Editar'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Quitar foto'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(await tester.runAsync(image.exists), isTrue);
    await tester.runAsync(() => directory.delete(recursive: true));
  });

  test('el tema usa la paleta centralizada', () {
    final theme = AppTheme.light;

    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.colorScheme.secondary, AppColors.information);
    expect(theme.colorScheme.error, AppColors.danger);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(AppRadii.control, 8);
    expect(AppRadii.panel, 8);
  });

  test('el stock distingue agotado, bajo y suficiente', () {
    final product = Product(
      id: 1,
      barcode: 'STOCK-1',
      name: 'Producto',
      priceCents: 1000,
      createdAt: DateTime(2026, 1, 1),
    );

    expect(product.copyWith(stock: 0).stockStatus, StockStatus.outOfStock);
    expect(product.copyWith(stock: 1).stockStatus, StockStatus.low);
    expect(
      product.copyWith(stock: Product.lowStockThreshold).stockStatus,
      StockStatus.low,
    );
    expect(
      product.copyWith(stock: Product.lowStockThreshold + 1).stockStatus,
      StockStatus.available,
    );
  });

  test('el catálogo filtra stock y sin selección devuelve todos', () {
    final products = [
      for (final (barcode, stock) in [
        ('EMPTY', 0),
        ('LOW-1', 1),
        ('LOW-5', 5),
        ('OK', 6),
      ])
        Product(
          barcode: barcode,
          name: 'Producto $barcode',
          priceCents: 1000,
          stock: stock,
          createdAt: DateTime(2026, 1, 1),
        ),
    ];

    expect(filterProducts(products), hasLength(4));
    expect(
      filterProducts(
        products,
        stockFilter: ProductStockFilter.outOfStock,
      ).map((product) => product.barcode),
      ['EMPTY'],
    );
    expect(
      filterProducts(
        products,
        stockFilter: ProductStockFilter.low,
      ).map((product) => product.barcode),
      ['LOW-1', 'LOW-5'],
    );
    expect(
      filterProducts(
        products,
        stockFilter: ProductStockFilter.sufficient,
      ).map((product) => product.barcode),
      ['OK'],
    );
    expect(
      filterProducts(
        products,
        query: 'low',
        stockFilter: ProductStockFilter.low,
      ),
      hasLength(2),
    );
  });

  group('pesitosToCents', () {
    test('convierte pesos a centavos', () {
      expect(pesitosToCents('12.50'), 1250);
      expect(pesitosToCents('12,50'), 1250);
      expect(pesitosToCents('100'), 10000);
      expect(pesitosToCents(r'$1,234.56'), 123456);
      expect(pesitosToCents('1.234,56'), 123456);
      expect(pesitosToCents('0.05'), 5);
    });

    test('rechaza valores inválidos', () {
      expect(pesitosToCents(''), isNull);
      expect(pesitosToCents('abc'), isNull);
      expect(pesitosToCents('-5'), isNull);
      expect(pesitosToCents('   '), isNull);
    });
  });

  group('formatCents', () {
    test('formatea en pesos mexicanos', () {
      expect(formatCents(1250), r'$12.50');
      expect(formatCents(0), r'$0.00');
      expect(formatCents(123456), r'$1,234.56');
    });
  });
}
