import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:punto_venta/models.dart';
import 'package:provider/provider.dart';
import 'package:punto_venta/core/database.dart';
import 'package:punto_venta/repositories.dart';
import 'package:punto_venta/scanner/usb_scan_service.dart';
import 'package:punto_venta/state/cash_controller.dart';
import 'package:punto_venta/state/business_settings_controller.dart';
import 'package:punto_venta/state/pos_controller.dart';
import 'package:punto_venta/state/session_controller.dart';
import 'package:punto_venta/ui/pos_screen.dart';

/// Regresión: el UsbScanService decide si intercepta una tecla según si un
/// campo de texto está enfocado. Como el nodo con foco de un TextField es un
/// `Focus` interno de EditableText, la detección debe mirar también los
/// ancestros. Si esto se rompe, el escáner "se traga" lo que teclea el usuario.
void main() {
  late AppDatabase db;
  late UsbScanService usb;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('pv_typing_');
    db = AppDatabase.openAt('${dir.path}${Platform.pathSeparator}test.db');
    await db.init();

    usb = UsbScanService();
    usb.attach();
  });

  tearDown(() async {
    usb.detach();
    await db.close();
  });

  Future<void> pumpPos(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final products = ProductRepository(db);
    final cashCtrl = CashController(repository: CashRepository(db));
    final settingsCtrl = BusinessSettingsController(
      repository: BusinessSettingsRepository(db),
    );
    final pos = PosController(db: db, products: products);
    final sessionCtrl = SessionController();
    addTearDown(settingsCtrl.dispose);
    addTearDown(sessionCtrl.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: db),
          Provider.value(value: products),
          Provider.value(value: SaleRepository(db)),
          Provider.value(value: CashRepository(db)),
          Provider.value(value: usb),
          ChangeNotifierProvider.value(value: cashCtrl),
          ChangeNotifierProvider.value(value: settingsCtrl),
          ChangeNotifierProvider.value(value: sessionCtrl),
          ChangeNotifierProvider.value(value: pos),
        ],
        child: const MaterialApp(home: Scaffold(body: PosScreen())),
      ),
    );
    await tester.pump();
  }

  bool textEditingFocused() {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  testWidgets(
    'el foco de un campo de texto se detecta (el escáner no traga las teclas)',
    (tester) async {
      await pumpPos(tester);
      expect(
        FocusManager.instance.primaryFocus != null,
        isTrue,
        reason: 'la barra de escaneo debe tener el foco al arrancar',
      );

      final scan = find.byType(TextField).first;
      await tester.tap(scan);
      await tester.pump();

      expect(
        textEditingFocused(),
        isTrue,
        reason:
            'con el foco en un campo de texto, la detección del escáner '
            'debe devolver true para no consumir lo que teclea el usuario',
      );
    },
  );

  testWidgets('sin foco en un campo de texto, la detección es false', (
    tester,
  ) async {
    await pumpPos(tester);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    expect(
      textEditingFocused(),
      isFalse,
      reason: 'si el foco está fuera de un campo, el escáner sí captura',
    );
  });

  testWidgets('teclear un prefijo muestra productos y permite agregarlos', (
    tester,
  ) async {
    final products = ProductRepository(db);
    await tester.runAsync(() async {
      await products.insert(
        Product(
          barcode: '1122334455',
          name: 'Producto con código largo',
          priceCents: 1500,
          stock: 4,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await products.insert(
        Product(
          barcode: '1122998877',
          name: 'Otro con el prefijo',
          priceCents: 2000,
          stock: 3,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await products.insert(
        Product(
          barcode: '9988776655',
          name: 'No coincide',
          priceCents: 2500,
          stock: 2,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
    });
    await pumpPos(tester);

    final scanField = find.byType(TextField).first;
    await tester.enterText(scanField, '112');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.text('Producto con código largo'), findsOneWidget);
    expect(find.text('Otro con el prefijo'), findsOneWidget);
    expect(find.text('No coincide'), findsNothing);

    await tester.tap(find.text('Producto con código largo'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.text('Artículos (1)'), findsOneWidget);
    expect(find.text('Producto con código largo'), findsOneWidget);
  });

  testWidgets('el código completo sigue agregándose con Enter', (tester) async {
    await tester.runAsync(
      () => ProductRepository(db).insert(
        Product(
          barcode: '1122334455',
          name: 'Código exacto',
          priceCents: 1500,
          stock: 4,
          createdAt: DateTime(2026, 1, 1),
        ),
      ),
    );
    await pumpPos(tester);

    await tester.enterText(find.byType(TextField).first, '1122334455');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.text('Artículos (1)'), findsOneWidget);
    expect(find.text('Código exacto'), findsOneWidget);
  });
}
