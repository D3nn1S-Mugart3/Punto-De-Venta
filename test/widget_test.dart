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

  test('el stock usa el stock mínimo del producto y omite el sin inventario', () {
    final product = Product(
      id: 1,
      barcode: 'STOCK-1',
      name: 'Producto',
      priceCents: 1000,
      minStock: 3,
      createdAt: DateTime(2026, 1, 1),
    );

    expect(product.copyWith(stock: 0).stockStatus, StockStatus.outOfStock);
    expect(product.copyWith(stock: 1).stockStatus, StockStatus.low);
    expect(product.copyWith(stock: 3).stockStatus, StockStatus.low);
    expect(product.copyWith(stock: 4).stockStatus, StockStatus.available);
    // Sin stock mínimo configurado, cualquier existencia positiva es suficiente.
    expect(
      product.copyWith(minStock: 0, stock: 1).stockStatus,
      StockStatus.available,
    );
    // Los servicios (sin inventario) no tienen estado de stock.
    expect(product.copyWith(usesInventory: false).stockStatus, isNull);
  });

  test('el catálogo filtra stock, departamento y omite el sin inventario', () {
    final products = [
      Product(
        barcode: 'EMPTY',
        name: 'Producto agotado',
        priceCents: 1000,
        stock: 0,
        minStock: 2,
        departmentId: 1,
        createdAt: DateTime(2026, 1, 1),
      ),
      Product(
        barcode: 'LOW',
        name: 'Producto bajo',
        priceCents: 1000,
        stock: 2,
        minStock: 2,
        departmentId: 1,
        createdAt: DateTime(2026, 1, 1),
      ),
      Product(
        barcode: 'OK',
        name: 'Producto suficiente',
        priceCents: 1000,
        stock: 9,
        minStock: 2,
        departmentId: 2,
        createdAt: DateTime(2026, 1, 1),
      ),
      Product(
        barcode: 'SERVICE',
        name: 'Servicio sin inventario',
        priceCents: 500,
        stock: 0,
        usesInventory: false,
        departmentId: 1,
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
      ['LOW'],
    );
    expect(
      filterProducts(
        products,
        stockFilter: ProductStockFilter.sufficient,
      ).map((product) => product.barcode),
      ['OK'],
    );
    // El producto sin inventario nunca aparece en un filtro de stock.
    for (final filter in ProductStockFilter.values) {
      expect(
        filterProducts(
          products,
          stockFilter: filter,
        ).map((product) => product.barcode),
        isNot(contains('SERVICE')),
      );
    }
    // Filtro por departamento.
    expect(
      filterProducts(
        products,
        departmentId: 1,
      ).map((product) => product.barcode),
      ['EMPTY', 'LOW', 'SERVICE'],
    );
    expect(
      filterProducts(
        products,
        departmentId: 2,
      ).map((product) => product.barcode),
      ['OK'],
    );
    // Combinado: departamento + stock.
    expect(
      filterProducts(
        products,
        departmentId: 1,
        stockFilter: ProductStockFilter.low,
      ).map((product) => product.barcode),
      ['LOW'],
    );
    // La búsqueda por texto se mantiene.
    expect(filterProducts(products, query: 'bajo'), hasLength(1));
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
