import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../core/product_images.dart';
import '../core/receipt.dart';
import '../hardware/cash_drawer_service.dart';
import '../models.dart';
import '../repositories.dart';
import '../scanner/usb_scan_service.dart';
import '../state/cash_controller.dart';
import '../state/pos_controller.dart';
import '../state/business_settings_controller.dart';
import '../state/session_controller.dart';
import 'app_theme.dart';
import 'camera_scanner_screen.dart';
import 'widgets.dart';

/// Pantalla principal del punto de venta.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key, this.active = true});

  /// Indica si esta pantalla es la pestaña visible; cuando es `false` el
  /// escáner global no alimenta el carrito.
  final bool active;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _barcodeController = TextEditingController();
  final FocusNode _scanFocus = FocusNode();
  final TextEditingController _receivedText = TextEditingController();
  final FocusNode _receivedFocus = FocusNode();
  final TextEditingController _referenceText = TextEditingController();
  StreamSubscription<PosEvent>? _eventSub;
  late final UsbScanService _usb;
  List<Product> _barcodeSuggestions = [];
  int _suggestionGeneration = 0;
  int _suggestionIndex = 0;

  @override
  void initState() {
    super.initState();
    _usb = context.read<UsbScanService>();
    final pos = context.read<PosController>();
    _eventSub = pos.events.listen(_onEvent);
    _bindUsbScanner();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestScanFocus());
  }

  @override
  void didUpdateWidget(covariant PosScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _bindUsbScanner();
  }

  void _bindUsbScanner() {
    if (widget.active) {
      _usb.onBarcode = _onScanned;
    } else if (_usb.onBarcode == _onScanned) {
      _usb.onBarcode = null;
    }
  }

  @override
  void dispose() {
    if (_usb.onBarcode == _onScanned) _usb.onBarcode = null;
    _eventSub?.cancel();
    _barcodeController.dispose();
    _scanFocus.dispose();
    _receivedText.dispose();
    _receivedFocus.dispose();
    _referenceText.dispose();
    super.dispose();
  }

  void _requestScanFocus() {
    // En escritorio conviene dejar el campo listo para el lector USB. En
    // móviles, el foco automático abre el teclado y consume gran parte de la
    // pantalla; el usuario puede tocar el campo cuando quiera escribir.
    if (!mounted || !widget.active || Platform.isAndroid || Platform.isIOS) {
      return;
    }
    _scanFocus.requestFocus();
  }

  void _onScanned(String code) => _handleCode(code);

  Future<void> _onEvent(PosEvent event) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);
    final background = switch (event.type) {
      PosEventType.error => theme.colorScheme.error,
      PosEventType.warning => AppColors.warning,
      PosEventType.success || PosEventType.info => theme.colorScheme.inverseSurface,
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(event.message),
          backgroundColor: background,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _handleCode(String code) async {
    final pos = context.read<PosController>();
    _suggestionGeneration++;
    _barcodeController.clear();
    if (mounted && (_barcodeSuggestions.isNotEmpty || _suggestionIndex != 0)) {
      setState(() {
        _barcodeSuggestions = [];
        _suggestionIndex = 0;
      });
    }
    await pos.addBarcode(code);
    if (mounted) _requestScanFocus();
  }

  void _onBarcodeChanged(String value) {
    final query = value.trim();
    final generation = ++_suggestionGeneration;
    if (query.isEmpty) {
      setState(() {
        _barcodeSuggestions = [];
        _suggestionIndex = 0;
      });
      return;
    }
    if (_suggestionIndex != 0) setState(() => _suggestionIndex = 0);
    unawaited(_loadBarcodeSuggestions(query, generation));
  }

  Future<void> _loadBarcodeSuggestions(String query, int generation) async {
    try {
      final suggestions = await context.read<ProductRepository>().search(query);
      if (!mounted || generation != _suggestionGeneration) return;
      setState(() {
        _barcodeSuggestions = suggestions;
        if (_suggestionIndex >= suggestions.length) _suggestionIndex = 0;
      });
    } catch (_) {
      if (!mounted || generation != _suggestionGeneration) return;
      setState(() {
        _barcodeSuggestions = [];
        _suggestionIndex = 0;
      });
    }
  }

  Future<void> _selectBarcodeSuggestion(Product product) =>
      _handleCode(product.barcode);

  /// Enter en el campo principal: agrega la sugerencia resaltada o, si no hay
  /// lista abierta, el código tecleado/escaneado.
  void _submitBarcode() {
    if (_barcodeSuggestions.isNotEmpty) {
      final index = _suggestionIndex.clamp(0, _barcodeSuggestions.length - 1);
      unawaited(_selectBarcodeSuggestion(_barcodeSuggestions[index]));
      return;
    }
    unawaited(_handleCode(_barcodeController.text));
  }

  Future<void> _openCamara() async {
    _usb.onBarcode = null;
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const CameraScannerScreen()),
    );
    if (!mounted) return;
    _usb.onBarcode = _onScanned;
    if (code != null && code.isNotEmpty) {
      await _handleCode(code);
    }
    _requestScanFocus();
  }

  Future<bool> _charge() async {
    final pos = context.read<PosController>();
    final messenger = ScaffoldMessenger.of(context);
    final cash = context.read<CashController>();
    final settings = context.read<BusinessSettingsController>().settings;

    // Apertura automática de caja al cobrar (configurable en Ajustes).
    if (cash.activeSession == null && settings.autoOpenRegister) {
      try {
        await cash.openRegister(0);
      } catch (error) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo abrir la caja: '
              '${error.toString().replaceFirst('Bad state: ', '')}',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return false;
      }
      if (!mounted) return false;
    }

    final result = await pos.charge();
    if (!mounted || result == null) return false;
    _receivedText.clear();
    _referenceText.clear();
    final canOpenDesktopTicket = !Platform.isAndroid && !Platform.isIOS;
    final ticketPath = canOpenDesktopTicket
        ? await _printTicket(messenger, result.saleId)
        : null;
    if (!mounted) return false;
    await showDialog<void>(
      context: context,
      builder: (_) => _ChangeDialog(
        totalCents: result.totalCents,
        paidCents: result.paidCents,
        changeCents: result.changeCents,
        paymentMethod: result.paymentMethod,
        paymentReference: result.paymentReference,
        canPrint: canOpenDesktopTicket,
        onPrint: ticketPath == null
            ? () => _printTicket(messenger, result.saleId)
            : () => openTicket(ticketPath),
      ),
    );
    _requestScanFocus();
    return true;
  }

  Future<void> _openMobileCheckout({
    required ThemeData theme,
    required BusinessSettings settings,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Consumer<CashController>(
        builder: (context, currentCash, _) => Consumer<PosController>(
          builder: (context, currentPos, _) => AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: FractionallySizedBox(
              heightFactor: 0.92,
              child: _mobileCheckoutPanel(
                theme: theme,
                pos: currentPos,
                cash: currentCash,
                settings: settings,
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) _requestScanFocus();
  }

  Widget _mobileCheckoutPanel({
    required ThemeData theme,
    required PosController pos,
    required CashController cash,
    required BusinessSettings settings,
  }) {
    final readyToCharge =
        pos.canCharge &&
        (cash.activeSession != null || settings.autoOpenRegister);
    final received = pos.receivedCents;
    final change = pos.changeCents;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Text('Cobrar venta', style: theme.textTheme.titleLarge),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.x),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.panel),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${pos.items.length} ${pos.items.length == 1 ? 'artículo' : 'artículos'}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatCents(pos.totalCents, settings: settings),
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (pos.taxCents > 0)
                      Text(
                        'Subtotal ${formatCents(pos.subtotalCents, settings: settings)}'
                        '  ·  Impuesto ${formatCents(pos.taxCents, settings: settings)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Forma de pago', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              _mobilePaymentMethodSelector(theme, pos),
              const SizedBox(height: 20),
              if (pos.isCash) ...[
                Text('¿Cuánto recibió?', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                AmountField(
                  controller: _receivedText,
                  focusNode: _receivedFocus,
                  label: 'Efectivo recibido',
                  prefix: const Icon(LucideIcons.banknote),
                  onChanged: pos.setReceivedFromText,
                  onEnter: _chargeFromField,
                  suffix: IconButton(
                    tooltip: 'Borrar monto',
                    onPressed: _clearReceived,
                    icon: const Icon(LucideIcons.x),
                  ),
                ),
                const SizedBox(height: 8),
                _moneyQuickGrid(
                  theme: theme,
                  pos: pos,
                  settings: settings,
                  compact: true,
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppRadii.panel),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          received == null
                              ? 'Cambio por entregar'
                              : change < 0
                              ? 'Falta por recibir'
                              : 'Cambio por entregar',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        received == null
                            ? '—'
                            : formatCents(change < 0 ? -change : change, settings: settings),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: received == null
                              ? theme.colorScheme.outline
                              : change < 0
                              ? theme.colorScheme.error
                              : AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _referenceText,
                  onChanged: pos.setPaymentReference,
                  decoration: InputDecoration(
                    labelText: pos.paymentMethod == PaymentMethod.card
                        ? 'Referencia de tarjeta (opcional)'
                        : 'Referencia de transferencia (opcional)',
                    prefixIcon: Icon(
                      pos.paymentMethod == PaymentMethod.card
                          ? LucideIcons.creditCard
                          : LucideIcons.landmark,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  pos.paymentMethod == PaymentMethod.card
                      ? 'Confirma el cobro en tu terminal antes de continuar.'
                      : 'Verifica que el depósito se haya recibido antes de continuar.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
              if (cash.activeSession == null) ...[
                const SizedBox(height: 16),
                Text(
                  settings.autoOpenRegister
                      ? 'La caja se abrirá automáticamente al confirmar.'
                      : 'Abre un turno de caja antes de cobrar.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: settings.autoOpenRegister
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                ),
                if (!settings.autoOpenRegister) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _openRegister,
                    icon: const Icon(LucideIcons.unlock),
                    label: const Text('Abrir caja'),
                  ),
                ],
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: readyToCharge && !pos.selling
                    ? () async {
                        final charged = await _charge();
                        if (charged && mounted) Navigator.pop(context);
                      }
                    : null,
                icon: const Icon(LucideIcons.shoppingCart),
                label: Text(
                  'Cobrar ${formatCents(pos.totalCents, settings: settings)}',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _mobilePaymentMethodSelector(ThemeData theme, PosController pos) {
    final methods = [
      (PaymentMethod.cash, 'Efectivo', LucideIcons.banknote),
      (PaymentMethod.card, 'Tarjeta', LucideIcons.creditCard),
      (PaymentMethod.transfer, 'Transfer.', LucideIcons.landmark),
    ];
    Widget methodTile(PaymentMethod method, String label, IconData icon) {
      final selected = pos.paymentMethod == method;
      return Material(
        color: selected
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.panel),
          onTap: () {
            if (selected) return;
            pos.setPaymentMethod(method);
            _receivedText.clear();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 76),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.panel),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        for (var index = 0; index < methods.length; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: methodTile(
              methods[index].$1,
              methods[index].$2,
              methods[index].$3,
            ),
          ),
        ],
      ],
    );
  }

  /// Abre el turno de caja desde la propia pantalla de venta, sin ir a Caja.
  Future<void> _openRegister() async {
    final controller = context.read<CashController>();
    final messenger = ScaffoldMessenger.of(context);
    final amountText = TextEditingController();
    String? error;

    final opened = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> submit() async {
              final cents = pesitosToCents(amountText.text);
              if (cents == null || cents < 0) {
                setDialogState(() => error = 'Ingresa un monto válido.');
                return;
              }
              try {
                await controller.openRegister(cents);
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (exception) {
                setDialogState(() {
                  error = exception.toString().replaceFirst('Bad state: ', '');
                });
              }
            }

            return AlertDialog(
              title: const Text('Apertura de caja'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Este será el fondo inicial del nuevo turno.',
                    style: TextStyle(
                      color: Theme.of(dialogContext).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AmountField(
                    controller: amountText,
                    autofocus: true,
                    label: 'Fondo inicial',
                    hint: '0.00',
                    prefix: const Icon(LucideIcons.dollarSign),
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
                FilledButton(onPressed: submit, child: const Text('Abrir caja')),
              ],
            );
          },
        );
      },
    );
    amountText.dispose();
    if (!mounted || opened != true) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Caja abierta.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    _requestScanFocus();
  }

  /// Abre físicamente el cajón de dinero sin registrar una venta ("No venta").
  ///
  /// Solo disponible para administradores; cada intento queda en la auditoría.
  Future<void> _openCashDrawer() async {
    final messenger = ScaffoldMessenger.of(context);
    final settings = context.read<BusinessSettingsController>().settings;
    final service = context.read<CashDrawerService>();
    final repository = context.read<CashDrawerRepository>();
    final username = context.read<SessionController>().username;

    try {
      await service.open(settings);
      await repository.log(
        username: username,
        method: settings.drawerMethod,
        success: true,
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Cajón abierto (No venta).'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      await repository.log(
        username: username,
        method: settings.drawerMethod,
        success: false,
        detail: error.toString(),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el cajón: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      _requestScanFocus();
    }
  }

  /// Genera y abre el ticket; devuelve la ruta del PDF (o null si falló).
  Future<String?> _printTicket(
    ScaffoldMessengerState messenger,
    int saleId,
  ) async {
    try {
      final settings = context.read<BusinessSettingsController>().settings;
      final sale = await context.read<SaleRepository>().byId(saleId);
      if (sale == null) return null;
      final path = await saveSaleTicket(sale, settings: settings);
      await openTicket(path);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Ticket guardado: $path'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return path;
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo generar el ticket: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return null;
    }
  }

  // ---- Monto recibido ----

  void _clearReceived() {
    _receivedText.clear();
    context.read<PosController>().setReceivedFromText('');
    _requestScanFocus();
  }

  void _setReceivedCents(int cents) {
    final decimalDigits = context
        .read<BusinessSettingsController>()
        .settings
        .decimalDigits;
    _receivedText.text = (cents / 100).toStringAsFixed(decimalDigits);
    _receivedText.selection = TextSelection.collapsed(
      offset: _receivedText.text.length,
    );
    context.read<PosController>().setReceived(cents);
    _requestScanFocus();
  }

  void _clear() {
    context.read<PosController>().clearCart();
    _receivedText.clear();
    _requestScanFocus();
  }

  // ---- Atajos de teclado ----

  /// ↓: navega las sugerencias si están abiertas; si no, baja la selección.
  void _handleArrowDown() {
    if (_barcodeSuggestions.isNotEmpty) {
      setState(() {
        _suggestionIndex = (_suggestionIndex + 1).clamp(
          0,
          _barcodeSuggestions.length - 1,
        );
      });
      return;
    }
    context.read<PosController>().selectNext();
  }

  /// ↑: navega las sugerencias si están abiertas; si no, sube la selección.
  void _handleArrowUp() {
    if (_barcodeSuggestions.isNotEmpty) {
      setState(() {
        _suggestionIndex = (_suggestionIndex - 1).clamp(
          0,
          _barcodeSuggestions.length - 1,
        );
      });
      return;
    }
    context.read<PosController>().selectPrevious();
  }

  void _handleIncreaseSelected() =>
      context.read<PosController>().incrementSelected();

  void _handleDecreaseSelected() =>
      context.read<PosController>().decrementSelected();

  void _handleEscape() {
    if (_receivedFocus.hasFocus && _receivedText.text.isNotEmpty) {
      _clearReceived();
      return;
    }
    _suggestionGeneration++;
    if (_barcodeSuggestions.isNotEmpty || _barcodeController.text.isNotEmpty) {
      _barcodeController.clear();
      setState(() {
        _barcodeSuggestions = [];
        _suggestionIndex = 0;
      });
    }
    _requestScanFocus();
  }

  /// Cobra al presionar Enter en "Monto recibido", si la venta es válida.
  void _chargeFromField() {
    final pos = context.read<PosController>();
    final cash = context.read<CashController>();
    final settings = context.read<BusinessSettingsController>().settings;
    final ready =
        pos.canCharge &&
        (cash.activeSession != null || settings.autoOpenRegister);
    if (ready) unawaited(_charge());
  }

  void _removeSelected() {
    final index = context.read<PosController>().selectedIndex;
    if (index == null) return;
    _removeAtWithUndo(index);
  }

  /// Quita una línea y ofrece deshacerla desde un SnackBar.
  void _removeAtWithUndo(int index) {
    final pos = context.read<PosController>();
    final removed = pos.removeItem(index);
    if (removed == null) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Quitado: ${removed.product.name}'),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () {
              pos.restoreItem(index, removed);
              _requestScanFocus();
            },
          ),
        ),
      );
    _requestScanFocus();
  }

  /// Cobra un artículo no registrado (copias, impresiones, servicios).
  Future<void> _openCustomItem() async {
    final pos = context.read<PosController>();
    final nameController = TextEditingController();
    final priceController = TextEditingController();
    final qtyController = TextEditingController(text: '1');
    String? error;

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            void submit() {
              final name = nameController.text.trim();
              final price = pesitosToCents(priceController.text);
              final qty = int.tryParse(qtyController.text.trim());
              if (name.isEmpty) {
                setDialogState(() => error = 'Escribe una descripción.');
                return;
              }
              if (price == null || price <= 0) {
                setDialogState(() => error = 'Ingresa un precio válido.');
                return;
              }
              if (qty == null || qty < 1) {
                setDialogState(() => error = 'Ingresa una cantidad válida.');
                return;
              }
              Navigator.pop(dialogContext, true);
            }

            return AlertDialog(
              scrollable: Platform.isAndroid || Platform.isIOS,
              insetPadding: EdgeInsets.symmetric(
                horizontal: Platform.isAndroid || Platform.isIOS ? 16 : 40,
                vertical: 24,
              ),
              title: const Text('Artículo varios'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: !Platform.isAndroid && !Platform.isIOS,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Descripción',
                      hintText: 'Copias, impresión, etc.',
                      prefixIcon: Icon(LucideIcons.notebookPen),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AmountField(
                    controller: priceController,
                    label: 'Precio unitario',
                    hint: '0.00',
                    prefix: const Icon(LucideIcons.dollarSign),
                    textInputAction: TextInputAction.next,
                    onEnter: submit,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad',
                      prefixIcon: Icon(LucideIcons.hash),
                    ),
                    onSubmitted: (_) => submit(),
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
                FilledButton(onPressed: submit, child: const Text('Agregar')),
              ],
            );
          },
        );
      },
    );

    if (added == true) {
      pos.addCustomItem(
        name: nameController.text,
        priceCents: pesitosToCents(priceController.text) ?? 0,
        quantity: int.tryParse(qtyController.text.trim()) ?? 1,
      );
    }
    nameController.dispose();
    priceController.dispose();
    qtyController.dispose();
    if (mounted) _requestScanFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pos = context.watch<PosController>();
    final cash = context.watch<CashController>();
    final business = context.watch<BusinessSettingsController>().settings;
    final isAdmin = context.watch<SessionController>().isAdmin;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f2): _charge,
        const SingleActivator(LogicalKeyboardKey.f3): _clear,
        const SingleActivator(LogicalKeyboardKey.f4): _openCamara,
        if (isAdmin)
          const SingleActivator(LogicalKeyboardKey.f8): _openCashDrawer,
        const SingleActivator(LogicalKeyboardKey.arrowDown): _handleArrowDown,
        const SingleActivator(LogicalKeyboardKey.arrowUp): _handleArrowUp,
        const SingleActivator(LogicalKeyboardKey.delete): _removeSelected,
        const SingleActivator(LogicalKeyboardKey.add): _handleIncreaseSelected,
        const SingleActivator(LogicalKeyboardKey.add, shift: true):
            _handleIncreaseSelected,
        const SingleActivator(LogicalKeyboardKey.numpadAdd):
            _handleIncreaseSelected,
        const SingleActivator(LogicalKeyboardKey.equal, shift: true):
            _handleIncreaseSelected,
        const SingleActivator(LogicalKeyboardKey.minus):
            _handleDecreaseSelected,
        const SingleActivator(LogicalKeyboardKey.numpadSubtract):
            _handleDecreaseSelected,
        const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
        const SingleActivator(LogicalKeyboardKey.insert): _openCustomItem,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _openCustomItem,
      },
      child: Scaffold(
        backgroundColor: theme.colorScheme.surfaceContainerLowest,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: _Header(
                cashBalanceCents: cash.balanceCents,
                businessName: business.businessName,
              ),
            ),
            if (pos.selling) const LinearProgressIndicator(minHeight: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 760;
                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _scanBar(theme: theme, pos: pos),
                          const SizedBox(height: 8),
                          Expanded(child: _itemsList(theme: theme, pos: pos)),
                          _mobileCheckoutBar(
                            theme: theme,
                            pos: pos,
                            cash: cash,
                            settings: business,
                          ),
                        ],
                      );
                    }
                    final totals = _totalsPanel(
                      theme: theme,
                      pos: pos,
                      hasOpenCashSession: cash.activeSession != null,
                      settings: business,
                      canOpenDrawer: isAdmin,
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 7,
                          child: Column(
                            children: [
                              _scanBar(theme: theme, pos: pos),
                              const SizedBox(height: 12),
                              Expanded(child: _itemsList(theme: theme, pos: pos)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        SizedBox(width: 360, child: totals),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileCheckoutBar({
    required ThemeData theme,
    required PosController pos,
    required CashController cash,
    required BusinessSettings settings,
  }) =>
      SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadii.panel),
            border: Border.all(color: theme.colorScheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${pos.items.length} ${pos.items.length == 1 ? 'artículo' : 'artículos'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    Text(
                      formatCents(pos.totalCents, settings: settings),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (pos.items.isNotEmpty)
                IconButton(
                  tooltip: 'Vaciar venta',
                  onPressed: pos.selling ? null : _clear,
                  icon: const Icon(LucideIcons.trash2),
                ),
              const SizedBox(width: 4),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(112, 52),
                ),
                onPressed: pos.items.isEmpty || pos.selling
                    ? null
                    : () => _openMobileCheckout(
                        theme: theme,
                        settings: settings,
                      ),
                icon: const Icon(LucideIcons.shoppingCart),
                label: const Text('Cobrar'),
              ),
            ],
          ),
        ),
      );

  Widget _scanBar({required ThemeData theme, required PosController pos}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _barcodeController,
                focusNode: _scanFocus,
                autofocus: !Platform.isAndroid && !Platform.isIOS,
                textInputAction: TextInputAction.done,
                style: const TextStyle(fontSize: 17, letterSpacing: 1.2),
                decoration: InputDecoration(
                  hintText: 'Escanear, buscar por nombre o teclear código…',
                  prefixIcon: const Icon(LucideIcons.scanQrCode),
                  filled: true,
                  fillColor: theme.colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                onChanged: _onBarcodeChanged,
                onSubmitted: (_) => _submitBarcode(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Escanear por cámara (F4)',
              iconSize: 26,
              onPressed: pos.selling ? null : _openCamara,
              icon: const Icon(LucideIcons.camera),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Artículo varios: copias, servicios (Ctrl+P / Ins)',
              iconSize: 26,
              onPressed: pos.selling ? null : _openCustomItem,
              icon: const Icon(LucideIcons.notebookPen),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: pos.selling
                  ? null
                  : () => _handleCode(_barcodeController.text),
              child: const Text('Agregar'),
            ),
          ],
        ),
        if (_barcodeSuggestions.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadii.panel),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: _barcodeSuggestions.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final product = _barcodeSuggestions[index];
                  return ListTile(
                    dense: true,
                    selected: index == _suggestionIndex,
                    selectedTileColor: theme.colorScheme.primaryContainer
                        .withValues(alpha: 0.4),
                    leading: const Icon(LucideIcons.boxes),
                    title: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      product.usesInventory
                          ? '${formatCents(product.priceCents)} · '
                                '${product.stock} disp.'
                          : formatCents(product.priceCents),
                    ),
                    trailing: Text(
                      product.barcode,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    onTap: pos.selling
                        ? null
                        : () => _selectBarcodeSuggestion(product),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _itemsList({required ThemeData theme, required PosController pos}) {
    if (pos.items.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.panel),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.shoppingCart,
              size: 72,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'Escanea productos para comenzar la venta',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Artículos (${pos.itemCount})',
              style: theme.textTheme.titleMedium,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: pos.items.length,
              itemBuilder: (context, index) =>
                  _itemRow(theme: theme, pos: pos, index: index),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemRow({
    required ThemeData theme,
    required PosController pos,
    required int index,
  }) {
    final item = pos.items[index];
    final product = item.product;
    final selected = pos.selectedIndex == index;
    if (MediaQuery.sizeOf(context).width < 600) {
      return _mobileItemRow(
        theme: theme,
        pos: pos,
        index: index,
        product: product,
        selected: selected,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.control),
          onTap: () => _editQuantity(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                if (resolveProductImagePath(product.imagePath) case final path?)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.image),
                      child: Image.file(
                        File(path),
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                      Row(
                        children: [
                          Text(
                            '${formatCents(product.priceCents)} c/u',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                          _stockInline(theme, product, item.quantity),
                        ],
                      ),
                    ],
                  ),
                ),
                _qtyControl(theme: theme, pos: pos, index: index),
                const SizedBox(width: 20),
                SizedBox(
                  width: 90,
                  child: Text(
                    formatCents(item.lineTotalCents),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar',
                  onPressed: () => _removeAtWithUndo(index),
                  color: theme.colorScheme.error,
                  icon: const Icon(LucideIcons.circleMinus),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobileItemRow({
    required ThemeData theme,
    required PosController pos,
    required int index,
    required Product product,
    required bool selected,
  }) {
    final item = pos.items[index];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.panel),
          onTap: () => _editQuantity(index),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (resolveProductImagePath(product.imagePath)
                        case final path?) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.image),
                        child: Image.file(
                          File(path),
                          width: 38,
                          height: 38,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Quitar artículo',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _removeAtWithUndo(index),
                      color: theme.colorScheme.error,
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 2, top: 2, bottom: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${formatCents(product.priceCents)} c/u',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      _stockInline(theme, product, item.quantity),
                    ],
                  ),
                ),
                Row(
                  children: [
                    _qtyControl(theme: theme, pos: pos, index: index),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Importe',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                        Text(
                          formatCents(item.lineTotalCents),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Existencia disponible junto al precio de la línea, con aviso por color:
  /// gris si hay de sobra, naranja si la venta dejaría el producto en su stock
  /// mínimo y rojo ("Solo hay N") cuando la cantidad supera la existencia. No
  /// se muestra para productos sin inventario (servicios, copias).
  Widget _stockInline(ThemeData theme, Product product, int quantity) {
    if (!product.usesInventory) return const SizedBox.shrink();
    final available = product.stock;
    final remaining = available - quantity;
    final oversold = quantity > available;
    final Color color;
    final String text;
    if (oversold) {
      color = AppColors.danger;
      text = available > 0 ? 'Solo hay $available' : 'Sin existencia';
    } else if (remaining <= product.minStock) {
      color = AppColors.warning;
      text = '$available disp.';
    } else {
      color = theme.colorScheme.outline;
      text = '$available disp.';
    }
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        '· $text',
        style: theme.textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: oversold ? FontWeight.w700 : null,
        ),
      ),
    );
  }

  Widget _qtyControl({
    required ThemeData theme,
    required PosController pos,
    required int index,
  }) {
    final item = pos.items[index];
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              pos.decrement(index);
              _requestScanFocus();
            },
            icon: const Icon(LucideIcons.minus),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '${item.quantity}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              pos.increment(index);
              _requestScanFocus();
            },
            icon: const Icon(LucideIcons.plus),
          ),
        ],
      ),
    );
  }

  Future<void> _editQuantity(int index) async {
    final pos = context.read<PosController>();
    final item = pos.items[index];
    final controller = TextEditingController(text: '${item.quantity}');
    final qty = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.product.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Cantidad',
            prefixIcon: Icon(LucideIcons.hash),
          ),
          onSubmitted: (value) =>
              Navigator.pop(context, int.tryParse(value.trim())),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    if (qty != null && qty >= 1) {
      pos.setQuantity(index, qty);
      _requestScanFocus();
    }
  }

  Widget _totalsPanel({
    required ThemeData theme,
    required PosController pos,
    required bool hasOpenCashSession,
    required BusinessSettings settings,
    required bool canOpenDrawer,
  }) {
    final received = pos.receivedCents;
    final change = pos.changeCents;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('TOTAL', style: theme.textTheme.labelLarge),
            Text(
              formatCents(pos.totalCents, settings: settings),
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (pos.taxCents > 0) ...[
              const SizedBox(height: 8),
              _summaryRow(theme, 'Subtotal', pos.subtotalCents, settings),
              _summaryRow(theme, 'Impuesto', pos.taxCents, settings),
            ],
            const Divider(height: 24),
            Text('Forma de pago', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            _paymentMethodSelector(theme: theme, pos: pos),
            const SizedBox(height: 12),
            if (pos.isCash) ...[
              Text('Recibido', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              _moneyQuickGrid(theme: theme, pos: pos, settings: settings),
              const SizedBox(height: 8),
              AmountField(
                controller: _receivedText,
                focusNode: _receivedFocus,
                label: 'Monto recibido',
                prefix: const Icon(LucideIcons.banknote),
                onChanged: pos.setReceivedFromText,
                onEnter: _chargeFromField,
                suffix: IconButton(
                  tooltip: 'Borrar monto',
                  onPressed: _clearReceived,
                  icon: const Icon(LucideIcons.x),
                ),
              ),
              const SizedBox(height: 16),
              Text('CAMBIO', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _changeText(
                  theme: theme,
                  pos: pos,
                  received: received,
                  change: change,
                ),
              ),
              if (received != null && change < 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Faltan ${formatCents(-change)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
            ] else ...[
              TextField(
                controller: _referenceText,
                onChanged: pos.setPaymentReference,
                decoration: InputDecoration(
                  labelText: 'Referencia / últimos dígitos (opcional)',
                  prefixIcon: Icon(
                    pos.paymentMethod == PaymentMethod.card
                        ? LucideIcons.creditCard
                        : LucideIcons.landmark,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pos.paymentMethod == PaymentMethod.card
                    ? 'Cobra en la terminal y confirma aquí cuando salga '
                          'aprobado.'
                    : 'Verifica que el depósito llegó y confirma aquí.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total a cobrar',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    formatCents(pos.totalCents, settings: settings),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            if (!hasOpenCashSession)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      settings.autoOpenRegister
                          ? 'La caja se abrirá automáticamente al cobrar.'
                          : 'Abre un turno en Caja antes de cobrar.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: settings.autoOpenRegister
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: pos.selling ? null : _openRegister,
                      icon: const Icon(LucideIcons.logIn),
                      label: const Text('Abrir caja'),
                    ),
                  ],
                ),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed:
                  pos.canCharge &&
                      (hasOpenCashSession || settings.autoOpenRegister)
                  ? _charge
                  : null,
              child: const Text('COBRAR  (F2)'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: pos.items.isEmpty || pos.selling ? null : _clear,
                    icon: const Icon(LucideIcons.packageX),
                    label: const Text('Limpiar  (F3)'),
                  ),
                ),
              ],
            ),
            if (canOpenDrawer) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: pos.selling ? null : _openCashDrawer,
                icon: const Icon(LucideIcons.wallet),
                label: const Text('Abrir cajón (No venta)  (F8)'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _paymentMethodSelector({
    required ThemeData theme,
    required PosController pos,
  }) {
    return SegmentedButton<PaymentMethod>(
      segments: const [
        ButtonSegment(
          value: PaymentMethod.cash,
          icon: Icon(LucideIcons.banknote),
          label: Text('Efectivo'),
        ),
        ButtonSegment(
          value: PaymentMethod.card,
          icon: Icon(LucideIcons.creditCard),
          label: Text('Tarjeta'),
        ),
        ButtonSegment(
          value: PaymentMethod.transfer,
          icon: Icon(LucideIcons.landmark),
          label: Text('Transfer.'),
        ),
      ],
      selected: {pos.paymentMethod},
      showSelectedIcon: false,
      onSelectionChanged: (selection) {
        pos.setPaymentMethod(selection.first);
        _receivedText.clear();
        _requestScanFocus();
      },
    );
  }

  Widget _summaryRow(
    ThemeData theme,
    String label,
    int amount,
    BusinessSettings settings,
  ) => Row(
    children: [
      Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
      Text(
        formatCents(amount, settings: settings),
        style: theme.textTheme.bodySmall,
      ),
    ],
  );

  Widget _changeText({
    required ThemeData theme,
    required PosController pos,
    required int? received,
    required int change,
  }) {
    final Color color;
    final String text;
    if (received == null) {
      color = theme.colorScheme.outline;
      text = '—';
    } else if (change < 0) {
      color = theme.colorScheme.error;
      text = formatCents(pos.totalCents - received);
    } else {
      color = AppColors.success;
      text = formatCents(change);
    }
    return KeyedSubtree(
      key: ValueKey(text),
      child: Text(
        text,
        style: theme.textTheme.displaySmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _moneyQuickGrid({
    required ThemeData theme,
    required PosController pos,
    required BusinessSettings settings,
    bool compact = false,
  }) {
    final bills = compact ? [50, 100, 200, 500] : [20, 50, 100, 200, 500, 1000];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final bill in bills)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            onPressed: () => _setReceivedCents(bill * 100),
            child: Text(formatCents(bill * 100, settings: settings)),
          ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          onPressed: pos.items.isEmpty
              ? null
              : () => _setReceivedCents(pos.totalCents),
          child: const Text('Exacto'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.cashBalanceCents, required this.businessName});

  final int cashBalanceCents;
  final String businessName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final businessTitle = businessName.trim().isEmpty
        ? 'PUNTO DE VENTA'
        : businessName.toUpperCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          final name = Text(
            businessTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (compact
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.titleLarge)
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.5),
          );
          final balance = Chip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(LucideIcons.banknote, size: 18, color: theme.colorScheme.primary),
            label: Text(
              compact
                  ? formatCents(cashBalanceCents)
                  : 'En caja: ${formatCents(cashBalanceCents)}',
              style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.store, size: 24, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: name),
                    balance,
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              Icon(LucideIcons.store, size: 28, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: name),
              const SizedBox(width: 12),
              Tooltip(message: 'Dinero en el cajero', child: balance),
            ],
          );
        },
      ),
    );
  }
}

class _ChangeDialog extends StatelessWidget {
  const _ChangeDialog({
    required this.totalCents,
    required this.paidCents,
    required this.changeCents,
    required this.paymentMethod,
    required this.paymentReference,
    required this.canPrint,
    required this.onPrint,
  });

  final int totalCents;
  final int paidCents;
  final int changeCents;
  final PaymentMethod paymentMethod;
  final String? paymentReference;
  final bool canPrint;
  final Future<void> Function() onPrint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reference = paymentReference?.trim() ?? '';
    return AlertDialog(
      icon: const Icon(LucideIcons.circleCheck, size: 56, color: AppColors.success),
      title: const Text('Venta completada'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(theme, 'Total', formatCents(totalCents)),
          _row(theme, 'Forma de pago', paymentMethod.label),
          if (reference.isNotEmpty) _row(theme, 'Referencia', reference),
          if (paymentMethod == PaymentMethod.cash)
            _row(theme, 'Recibido', formatCents(paidCents)),
          if (paymentMethod == PaymentMethod.cash) ...[
            const SizedBox(height: 12),
            Text(
              'CAMBIO A ENTREGAR',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            Text(
              formatCents(changeCents),
              textAlign: TextAlign.center,
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.success,
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              'Cobro registrado con ${paymentMethod.label.toLowerCase()}.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (canPrint)
          OutlinedButton.icon(
            onPressed: () => onPrint(),
            icon: const Icon(LucideIcons.printer),
            label: const Text('Imprimir ticket'),
          ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: const Text('Nueva venta'),
        ),
      ],
    );
  }

  Widget _row(ThemeData theme, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
