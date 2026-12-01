import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/database.dart';
import '../core/money.dart';
import '../models.dart';
import '../repositories.dart';
import 'business_settings_controller.dart';

enum PosEventType { info, success, warning, error }

class PosEvent {
  const PosEvent(this.type, this.message);
  final PosEventType type;
  final String message;
}

/// Estado de la venta activa: carrito, total, dinero recibido y cambio.
class PosController extends ChangeNotifier {
  PosController({
    required AppDatabase db,
    required ProductRepository products,
    BusinessSettingsController? settings,
  }) : _db = db,
       _products = products,
       _settings = settings?.settings ?? const BusinessSettings(),
       _settingsController = settings {
    _settingsController?.addListener(_onSettingsChanged);
  }

  final AppDatabase _db;
  final ProductRepository _products;
  final BusinessSettingsController? _settingsController;
  BusinessSettings _settings;
  final List<CartItem> _items = [];
  final StreamController<PosEvent> _events =
      StreamController<PosEvent>.broadcast();

  int? _receivedCents;
  bool _selling = false;
  int? _selectedIndex;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String _paymentReference = '';

  List<CartItem> get items => List.unmodifiable(_items);
  int? get receivedCents => _receivedCents;
  bool get selling => _selling;

  /// Forma de pago elegida para la venta actual. El efectivo es el método por
  /// defecto y el único que suma al saldo del cajón.
  PaymentMethod get paymentMethod => _paymentMethod;
  bool get isCash => _paymentMethod == PaymentMethod.cash;

  /// Folio o últimos dígitos anotados en tarjeta/transferencia.
  String get paymentReference => _paymentReference;

  /// Bloqueo estricto de existencias (Ajustes). Si está apagado (por defecto)
  /// solo se advierte al vender de más y la existencia puede quedar negativa.
  bool get strictStockBlocking => _settings.strictStockBlocking;

  /// Índice de la línea resaltada para los atajos de teclado (↑/↓, ±, Supr).
  int? get selectedIndex => _selectedIndex;

  int get itemCount => _items.fold(0, (sum, i) => sum + i.quantity);

  List<SaleLineAmounts> get lineAmounts => [
    for (final item in _items) _amountsFor(item),
  ];

  int get subtotalCents =>
      lineAmounts.fold(0, (sum, amounts) => sum + amounts.subtotalCents);

  int get taxCents =>
      lineAmounts.fold(0, (sum, amounts) => sum + amounts.taxCents);

  int get totalCents =>
      lineAmounts.fold(0, (sum, amounts) => sum + amounts.totalCents);

  SaleLineAmounts _amountsFor(CartItem item) {
    final amount = item.product.priceCents * item.quantity;
    final rate = _settings.taxRateBasisPoints;
    if (rate == 0) {
      return SaleLineAmounts(
        subtotalCents: amount,
        taxCents: 0,
        totalCents: amount,
      );
    }
    if (_settings.taxMode == TaxMode.included) {
      final tax = (amount * rate / (10000 + rate)).round();
      return SaleLineAmounts(
        subtotalCents: amount - tax,
        taxCents: tax,
        totalCents: amount,
      );
    }
    final tax = (amount * rate / 10000).round();
    return SaleLineAmounts(
      subtotalCents: amount,
      taxCents: tax,
      totalCents: amount + tax,
    );
  }

  void _onSettingsChanged() {
    final settings = _settingsController?.settings;
    if (settings == null) return;
    _settings = settings;
    notifyListeners();
  }

  // El cambio solo aplica al efectivo; tarjeta/transferencia se cobran exactas.
  int get changeCents =>
      isCash ? (_receivedCents ?? 0) - totalCents : 0;

  bool get hasEnoughChange => !isCash || (_receivedCents ?? 0) >= totalCents;

  bool get canCharge => _items.isNotEmpty && hasEnoughChange && !_selling;

  Stream<PosEvent> get events => _events.stream;

  /// Agrega un producto al carrito a partir de su código de barras (escáner o
  /// teclear). Emite eventos informativos hacia la UI.
  Future<void> addBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return;

    final product = await _products.byBarcode(code);
    if (product == null) {
      _events.add(
        PosEvent(PosEventType.error, 'Producto no encontrado: $code'),
      );
      return;
    }
    await _addProduct(product);
  }

  Future<void> addByBarcodeFromCamera(String barcode) => addBarcode(barcode);

  Future<void> _addProduct(Product product, {int quantity = 1}) async {
    if (!product.active) {
      _events.add(
        PosEvent(PosEventType.error, '${product.name} está desactivado.'),
      );
      return;
    }

    final existing = _items
        .where((item) => item.product.id == product.id)
        .firstOrNull;
    final desired = (existing?.quantity ?? 0) + quantity;

    if (_wouldOversell(product, desired)) {
      if (strictStockBlocking) {
        _stockError(product);
        return;
      }
      _oversellWarning(product, desired);
    }

    if (existing != null) {
      existing.quantity += quantity;
    } else {
      _items.add(CartItem(product: product, quantity: quantity));
    }

    _events.add(PosEvent(PosEventType.info, '${product.name} agregado.'));
    notifyListeners();
  }

  /// ¿La cantidad [desired] supera la existencia? Solo aplica a productos que
  /// usan inventario; los servicios (sin inventario) nunca se limitan.
  bool _wouldOversell(Product product, int desired) =>
      product.usesInventory && desired > product.stock;

  void _stockError(Product product) {
    _events.add(
      PosEvent(
        PosEventType.error,
        'Sin existencias suficientes de ${product.name}.',
      ),
    );
  }

  /// Aviso (no bloqueante) de que se venderán más piezas que la existencia.
  void _oversellWarning(Product product, int desired) {
    _events.add(
      PosEvent(
        PosEventType.warning,
        'Atención: ${product.name} solo tiene ${product.stock} disponibles '
        'y se venderán $desired.',
      ),
    );
  }

  void setQuantity(int index, int quantity) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (quantity < 1) return;
    if (item.product.usesInventory && strictStockBlocking) {
      if (quantity > item.product.stock) {
        _stockError(item.product);
        return;
      }
    }
    if (item.quantity == quantity) return;
    item.quantity = quantity;
    notifyListeners();
  }

  void increment(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    final desired = item.quantity + 1;
    if (_wouldOversell(item.product, desired)) {
      if (strictStockBlocking) {
        _stockError(item.product);
        return;
      }
      _oversellWarning(item.product, desired);
    }
    item.quantity = desired;
    notifyListeners();
  }

  void decrement(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (item.quantity <= 1) return;
    item.quantity -= 1;
    notifyListeners();
  }

  // ---- Selección de línea (atajos de teclado) ----

  void selectNext() {
    if (_items.isEmpty) return;
    final current = _selectedIndex;
    _selectedIndex = current == null
        ? 0
        : (current + 1).clamp(0, _items.length - 1);
    notifyListeners();
  }

  void selectPrevious() {
    if (_items.isEmpty) return;
    final current = _selectedIndex;
    _selectedIndex = current == null
        ? _items.length - 1
        : (current - 1).clamp(0, _items.length - 1);
    notifyListeners();
  }

  void incrementSelected() {
    final index = _selectedIndex;
    if (index == null) return;
    increment(index);
  }

  void decrementSelected() {
    final index = _selectedIndex;
    if (index == null) return;
    decrement(index);
  }

  void _clampSelection() {
    if (_items.isEmpty) {
      _selectedIndex = null;
      return;
    }
    final selected = _selectedIndex;
    if (selected == null) return;
    if (selected >= _items.length) _selectedIndex = _items.length - 1;
  }

  /// Quita la línea [index] y la devuelve para poder restaurarla (deshacer).
  CartItem? removeItem(int index) {
    if (index < 0 || index >= _items.length) return null;
    final removed = _items.removeAt(index);
    if (changeCents < 0) _receivedCents = null;
    _clampSelection();
    notifyListeners();
    return removed;
  }

  /// Vuelve a insertar una línea quitada en la posición [index].
  void restoreItem(int index, CartItem item) {
    final position = index.clamp(0, _items.length);
    _items.insert(position, item);
    _selectedIndex = position;
    notifyListeners();
  }

  /// Agrega un artículo libre ("Varios": copias, impresiones, servicios) que no
  /// existe en el catálogo. Se guarda en el historial sin afectar existencias.
  void addCustomItem({
    required String name,
    required int priceCents,
    int quantity = 1,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || priceCents <= 0 || quantity < 1) {
      _events.add(
        PosEvent(PosEventType.error, 'Datos del artículo incompletos.'),
      );
      return;
    }
    final product = Product(
      barcode: '',
      name: trimmed,
      priceCents: priceCents,
      usesInventory: false,
      createdAt: DateTime.now(),
    );
    _items.add(CartItem(product: product, quantity: quantity));
    _selectedIndex = _items.length - 1;
    _events.add(PosEvent(PosEventType.info, '$trimmed agregado.'));
    notifyListeners();
  }

  /// Cambia la forma de pago de la venta. Al pasar a tarjeta/transferencia se
  /// limpia el monto recibido (se cobra exacto, sin cambio).
  void setPaymentMethod(PaymentMethod method) {
    if (_paymentMethod == method) return;
    _paymentMethod = method;
    if (method.isElectronic) _receivedCents = null;
    notifyListeners();
  }

  void setPaymentReference(String value) {
    _paymentReference = value;
    notifyListeners();
  }

  /// Monto recibido exacto, ingresado como texto en pesos.
  void setReceivedFromText(String raw) {
    _receivedCents = pesitosToCents(raw);
    notifyListeners();
  }

  /// Monto recibido en billetes/moneda (botones rápidos).
  void setReceived(int cents) {
    _receivedCents = cents;
    notifyListeners();
  }

  void clearCart() {
    _items.clear();
    _receivedCents = null;
    _selectedIndex = null;
    _paymentMethod = PaymentMethod.cash;
    _paymentReference = '';
    notifyListeners();
  }

  /// Cobra la venta actual. Devuelve el resultado para mostrar el cambio.
  Future<SaleResult?> charge() async {
    if (!canCharge) {
      _events.add(
        PosEvent(
          PosEventType.error,
          isCash ? 'Recibido insuficiente.' : 'Agrega artículos a la venta.',
        ),
      );
      return null;
    }

    _selling = true;
    notifyListeners();
    try {
      final result = await _db.completeSale(
        items: List.of(_items),
        // En tarjeta/transferencia el cobro es exacto (sin cambio).
        paidCents: isCash ? _receivedCents! : totalCents,
        paymentMethod: _paymentMethod,
        paymentReference: _paymentReference,
        lineAmounts: lineAmounts,
        enforceStockLimit: strictStockBlocking,
      );
      _items.clear();
      _receivedCents = null;
      _selectedIndex = null;
      _paymentMethod = PaymentMethod.cash;
      _paymentReference = '';
      notifyListeners();
      return result;
    } catch (error) {
      _events.add(PosEvent(PosEventType.error, 'No se pudo cobrar: $error'));
      return null;
    } finally {
      _selling = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _settingsController?.removeListener(_onSettingsChanged);
    _events.close();
    super.dispose();
  }
}
