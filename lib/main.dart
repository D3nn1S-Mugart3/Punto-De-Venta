import 'package:flutter/material.dart';

import 'app.dart';
import 'core/database.dart';
import 'scanner/usb_scan_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Escáner USB global (funciona en toda la aplicación).
  UsbScanService.instance.attach();

  // Base de datos local SQLite.
  await AppDatabase.instance.init();

  runApp(const PuntoVentaApp());
}
