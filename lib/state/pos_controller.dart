import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/database.dart';
import '../core/money.dart';
import '../models.dart';
import '../repositories.dart';
import 'business_settings_controller.dart';

enum PosEventType { info, error, success }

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

  List<CartItem> get items => List.unmodifiable(_items);
  int? get receivedCents => _receivedCents;
  bool get selling => _selling;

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

  int get changeCents => (_receivedCents ?? 0) - totalCents;

  bool get hasEnoughChange => (_receivedCents ?? 0) >= totalCents;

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

    if (existing != null) {
      if (product.stock < existing.quantity + quantity) {
        _stockError(product);
        return;
      }
      existing.quantity += quantity;
    } else {
      if (product.stock < quantity) {
        _stockError(product);
        return;
      }
      _items.add(CartItem(product: product, quantity: quantity));
    }

    _events.add(PosEvent(PosEventType.info, '${product.name} agregado.'));
    notifyListeners();
  }

  void _stockError(Product product) {
    _events.add(
      PosEvent(
        PosEventType.error,
        'Sin existencias suficientes de ${product.name}.',
      ),
    );
  }

  void setQuantity(int index, int quantity) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (quantity < 1) return;
    if (quantity > item.product.stock) quantity = item.product.stock;
    if (item.quantity == quantity) return;
    item.quantity = quantity;
    notifyListeners();
  }

  void increment(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (item.product.stock < item.quantity + 1) {
      _stockError(item.product);
      return;
    }
    item.quantity += 1;
    notifyListeners();
  }

  void decrement(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (item.quantity <= 1) return;
    item.quantity -= 1;
    notifyListeners();
  }

  void removeItem(int index) {
    if (index < 0 || index >= _items.length) return;
    _items.removeAt(index);
    if (changeCents < 0) _receivedCents = null;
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
    notifyListeners();
  }

  /// Cobra la venta actual. Devuelve el resultado para mostrar el cambio.
  Future<SaleResult?> charge() async {
    if (!canCharge) {
      _events.add(PosEvent(PosEventType.error, 'Recibido insuficiente.'));
      return null;
    }

    _selling = true;
    notifyListeners();
    try {
      final result = await _db.completeSale(
        items: List.of(_items),
        paidCents: _receivedCents!,
        lineAmounts: lineAmounts,
      );
      _items.clear();
      _receivedCents = null;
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
