import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/database.dart';
import 'core/money.dart';
import 'hardware/cash_drawer_service.dart';
import 'repositories.dart';
import 'scanner/usb_scan_service.dart';
import 'state/business_settings_controller.dart';
import 'state/cash_controller.dart';
import 'state/pos_controller.dart';
import 'state/session_controller.dart';
import 'ui/app_theme.dart';
import 'ui/startup_screen.dart';
import 'ui/widgets.dart';

class PuntoVentaApp extends StatefulWidget {
  const PuntoVentaApp({super.key});

  @override
  State<PuntoVentaApp> createState() => _PuntoVentaAppState();
}

class _PuntoVentaAppState extends State<PuntoVentaApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  late final AppDatabase _db = AppDatabase.instance;
  late final ProductRepository _productRepository = ProductRepository(_db);
  late final DepartmentRepository _departmentRepository = DepartmentRepository(
    _db,
  );
  late final SaleRepository _saleRepository = SaleRepository(_db);
  late final InventoryRepository _inventoryRepository = InventoryRepository(_db);
  late final BusinessSettingsRepository _businessSettingsRepository =
      BusinessSettingsRepository(_db);
  late final CashRepository _cashRepository = CashRepository(_db);
  late final UserRepository _userRepository = UserRepository(_db);
  late final CashDrawerRepository _cashDrawerRepository = CashDrawerRepository(
    _db,
  );
  late final ReportRepository _reportRepository = ReportRepository(_db);

  late final AppLifecycleListener _lifecycleListener;
  bool _handlingExit = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onExitRequested: _onExitRequested);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  /// Al cerrar la aplicación con un turno abierto se pregunta qué hacer.
  Future<AppExitResponse> _onExitRequested() async {
    final context = _navigatorKey.currentState?.overlay?.context;
    if (context == null) return AppExitResponse.exit;
    // Si ya hay un cuadro abierto, se ignora la nueva petición de cierre.
    if (_handlingExit) return AppExitResponse.cancel;

    final cash = context.read<CashController>();
    if (cash.activeSession == null) return AppExitResponse.exit;

    _handlingExit = true;
    try {
      final action = await showDialog<ShiftExitAction>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const ShiftExitDialog(),
      );
      if (action == ShiftExitAction.closeShiftAndExit) {
        if (!context.mounted) return AppExitResponse.cancel;
        final closed = await _closeShift(context, cash);
        return closed ? AppExitResponse.exit : AppExitResponse.cancel;
      }
      return action == ShiftExitAction.exitWithoutClosing
          ? AppExitResponse.exit
          : AppExitResponse.cancel;
    } finally {
      _handlingExit = false;
    }
  }

  /// Pide el efectivo contado, cierra el turno y confirma si se puede salir.
  Future<bool> _closeShift(BuildContext context, CashController cash) async {
    final amountText = TextEditingController();
    String? error;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> submit() async {
              final cents = pesitosToCents(amountText.text);
              if (cents == null) {
                setDialogState(() => error = 'Ingresa un monto válido.');
                return;
              }
              try {
                await cash.closeRegister(cents);
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (exception) {
                setDialogState(
                  () => error = exception
                      .toString()
                      .replaceFirst('Bad state: ', ''),
                );
              }
            }

            return AlertDialog(
              title: const Text('Cerrar turno'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Saldo esperado: ${formatCents(cash.balanceCents)}'),
                  const SizedBox(height: 12),
                  AmountField(
                    controller: amountText,
                    autofocus: true,
                    label: 'Efectivo contado',
                    onEnter: submit,
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: submit,
                  child: const Text('Cerrar turno y salir'),
                ),
              ],
            );
          },
        ),
      );
      return confirmed ?? false;
    } finally {
      amountText.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final usbScan = UsbScanService.instance;

    return MultiProvider(
      providers: [
        Provider.value(value: _db),
        Provider.value(value: _productRepository),
        Provider.value(value: _departmentRepository),
        Provider.value(value: _saleRepository),
        Provider.value(value: _inventoryRepository),
        Provider.value(value: _businessSettingsRepository),
        Provider.value(value: _cashRepository),
        Provider.value(value: _userRepository),
        Provider.value(value: _cashDrawerRepository),
        Provider.value(value: _reportRepository),
        Provider.value(value: const CashDrawerService()),
        Provider.value(value: usbScan),
        ChangeNotifierProvider(create: (_) => SessionController()),
        ChangeNotifierProvider(
          create: (_) => CashController(repository: _cashRepository)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              BusinessSettingsController(repository: _businessSettingsRepository)
                ..load(),
        ),
        ChangeNotifierProvider(
          create: (context) => PosController(
            db: _db,
            products: _productRepository,
            settings: context.read<BusinessSettingsController>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Punto de Venta',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        theme: AppTheme.light,
        home: const AppEntry(),
      ),
    );
  }
}

/// Acción elegida al cerrar la aplicación con un turno abierto.
enum ShiftExitAction { exitWithoutClosing, closeShiftAndExit }

/// Pregunta qué hacer antes de salir con el turno de caja aún abierto.
class ShiftExitDialog extends StatelessWidget {
  const ShiftExitDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Turno de caja abierto'),
      content: const Text(
        'El turno de caja todavía está abierto. ¿Qué deseas hacer antes de '
        'salir?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(context, ShiftExitAction.closeShiftAndExit),
          child: const Text('Cerrar turno'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, ShiftExitAction.exitWithoutClosing),
          child: const Text('Salir sin cerrar turno'),
        ),
      ],
    );
  }
}
