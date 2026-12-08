import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app.dart';
import 'core/app_logger.dart';
import 'core/database.dart';
import 'core/single_instance.dart';
import 'scanner/usb_scan_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Registro en %APPDATA%\<App>\logs\ (sobrevive a las actualizaciones).
  await AppLogger.instance.init();

  // Errores no controlados → archivo de registro, sin cerrar en silencio.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogger.instance.error(
      'Error de Flutter',
      details.exception,
      details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.instance.error('Error no controlado', error, stack);
    return true;
  };

  // Una sola instancia: evita que dos procesos abran la misma base a la vez.
  // Android/iOS ya gestionan el ciclo de vida de una sola actividad. La
  // reserva por puerto es solo para escritorio y puede dar falsos positivos
  // en móviles si otro proceso ocupa ese puerto local.
  final isPrimary =
      Platform.isAndroid ||
      Platform.isIOS ||
      await SingleInstance.instance.acquire();
  if (!isPrimary) {
    AppLogger.instance.warning(
      'Se intentó abrir una segunda instancia; se bloqueó.',
    );
    runApp(const _AlreadyRunningApp());
    return;
  }

  // Escáner USB global (funciona en toda la aplicación).
  UsbScanService.instance.attach();

  // Base de datos local SQLite. La primera vez crea la carpeta, la base y las
  // migraciones; en las siguientes respalda y aplica lo que falte.
  try {
    await AppDatabase.instance.init();
  } catch (error) {
    runApp(
      _StartupErrorApp(
        message: '$error',
        logPath: AppLogger.instance.logFilePath,
      ),
    );
    return;
  }

  runApp(const PuntoVentaApp());
}

/// Ventana informativa cuando ya hay una instancia de la aplicación en marcha.
class _AlreadyRunningApp extends StatelessWidget {
  const _AlreadyRunningApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Punto de Venta',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(LucideIcons.info, size: 48),
                SizedBox(height: 16),
                Text(
                  'La aplicación ya está abierta.',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 8),
                Text(
                  'Busca la ventana de Punto de Venta que ya está en ejecución.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pantalla de error cuando la base de datos no se puede abrir o crear.
class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.message, this.logPath});

  final String message;
  final String? logPath;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Punto de Venta',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.circleAlert,
                  size: 48,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text(
                  'No se pudo iniciar la aplicación',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Text(message, textAlign: TextAlign.center),
                if (logPath != null) ...[
                  const SizedBox(height: 16),
                  const Text('Detalles en el registro:'),
                  SelectableText(logPath!, textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
