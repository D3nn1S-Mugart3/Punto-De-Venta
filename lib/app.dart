import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/database.dart';
import 'repositories.dart';
import 'scanner/usb_scan_service.dart';
import 'state/business_settings_controller.dart';
import 'state/cash_controller.dart';
import 'state/pos_controller.dart';
import 'ui/app_theme.dart';
import 'ui/home_shell.dart';

class PuntoVentaApp extends StatelessWidget {
  const PuntoVentaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final db = AppDatabase.instance;
    final productRepository = ProductRepository(db);
    final saleRepository = SaleRepository(db);
    final inventoryRepository = InventoryRepository(db);
    final businessSettingsRepository = BusinessSettingsRepository(db);
    final cashRepository = CashRepository(db);
    final usbScan = UsbScanService.instance;

    return MultiProvider(
      providers: [
        Provider.value(value: db),
        Provider.value(value: productRepository),
        Provider.value(value: saleRepository),
        Provider.value(value: inventoryRepository),
        Provider.value(value: businessSettingsRepository),
        Provider.value(value: cashRepository),
        Provider.value(value: usbScan),
        ChangeNotifierProvider(
          create: (_) => CashController(repository: cashRepository)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              BusinessSettingsController(repository: businessSettingsRepository)
                ..load(),
        ),
        ChangeNotifierProvider(
          create: (context) => PosController(
            db: db,
            products: productRepository,
            settings: context.read<BusinessSettingsController>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Punto de Venta',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const HomeShell(),
      ),
    );
  }
}
