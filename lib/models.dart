enum StockStatus { outOfStock, low, available }

enum TaxMode { included, added }

class BusinessSettings {
  const BusinessSettings({
    this.businessName = 'Punto de Venta',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.taxId = '',
    this.ticketFooter = '¡Gracias por su compra!',
    this.currencyCode = 'MXN',
    this.currencySymbol = r'$',
    this.locale = 'es_MX',
    this.decimalDigits = 2,
    this.taxRateBasisPoints = 0,
    this.taxMode = TaxMode.included,
  });

  final String businessName;
  final String address;
  final String phone;
  final String email;
  final String taxId;
  final String ticketFooter;
  final String currencyCode;
  final String currencySymbol;
  final String locale;
  final int decimalDigits;
  final int taxRateBasisPoints;
  final TaxMode taxMode;

  double get taxRatePercent => taxRateBasisPoints / 100;

  Map<String, Object?> toMap() => {
    'businessName': businessName,
    'address': address,
    'phone': phone,
    'email': email,
    'taxId': taxId,
    'ticketFooter': ticketFooter,
    'currencyCode': currencyCode,
    'currencySymbol': currencySymbol,
    'locale': locale,
    'decimalDigits': decimalDigits,
    'taxRateBasisPoints': taxRateBasisPoints,
    'taxMode': taxMode.name,
  };

  factory BusinessSettings.fromMap(Map<String, Object?> map) =>
      BusinessSettings(
        businessName: map['businessName'] as String? ?? 'Punto de Venta',
        address: map['address'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        email: map['email'] as String? ?? '',
        taxId: map['taxId'] as String? ?? '',
        ticketFooter:
            map['ticketFooter'] as String? ?? '¡Gracias por su compra!',
        currencyCode: map['currencyCode'] as String? ?? 'MXN',
        currencySymbol: map['currencySymbol'] as String? ?? r'$',
        locale: map['locale'] as String? ?? 'es_MX',
        decimalDigits: map['decimalDigits'] as int? ?? 2,
        taxRateBasisPoints: map['taxRateBasisPoints'] as int? ?? 0,
        taxMode: TaxMode.values.firstWhere(
          (mode) => mode.name == map['taxMode'],
          orElse: () => TaxMode.included,
        ),
      );
}

class SaleLineAmounts {
  const SaleLineAmounts({
    required this.subtotalCents,
    required this.taxCents,
    required this.totalCents,
  });

  final int subtotalCents;
  final int taxCents;
  final int totalCents;
}

/// Modelo de un producto del catálogo. Los precios se guardan en centavos
/// (enteros) para evitar errores de punto flotante con dinero.
class Product {
  static const lowStockThreshold = 5;

  const Product({
    this.id,
    required this.barcode,
    required this.name,
    required this.priceCents,
    this.stock = 0,
    this.active = true,
    this.imagePath,
    required this.createdAt,
  });

  final int? id;
  final String barcode;
  final String name;
  final int priceCents;
  final int stock;
  final bool active;

  /// Ruta absoluta al archivo de imagen del producto (si existe).
  final String? imagePath;
  final DateTime createdAt;

  double get price => priceCents / 100;

  StockStatus get stockStatus => switch (stock) {
    <= 0 => StockStatus.outOfStock,
    <= lowStockThreshold => StockStatus.low,
    _ => StockStatus.available,
  };

  Product copyWith({
    String? barcode,
    String? name,
    int? priceCents,
    int? stock,
    bool? active,
    String? imagePath,
  }) {
    return Product(
      id: id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      priceCents: priceCents ?? this.priceCents,
      stock: stock ?? this.stock,
      active: active ?? this.active,
      imagePath: imagePath ?? this.imagePath,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'barcode': barcode,
    'name': name,
    'price_cents': priceCents,
    'stock': stock,
    'active': active ? 1 : 0,
    'image_path': imagePath,
    'created_at': createdAt.toIso8601String(),
  };

  factory Product.fromMap(Map<String, Object?> map) => Product(
    id: map['id'] as int?,
    barcode: map['barcode'] as String? ?? '',
    name: map['name'] as String? ?? '',
    priceCents: map['price_cents'] as int? ?? 0,
    stock: map['stock'] as int? ?? 0,
    active: (map['active'] as int? ?? 1) == 1,
    imagePath: map['image_path'] as String?,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// Línea del carrito activo.
class CartItem {
  CartItem({required this.product, required this.quantity});

  final Product product;
  int quantity;

  int get lineTotalCents => product.priceCents * quantity;
}

/// Artículo congelado dentro de una venta guardada.
class SaleItem {
  const SaleItem({
    this.id,
    this.productId,
    required this.barcode,
    required this.name,
    required this.priceCents,
    required this.quantity,
    this.returnedQuantity = 0,
    this.subtotalCents,
    this.taxCents = 0,
    this.totalCents,
  });

  final int? id;
  final int? productId;
  final String barcode;
  final String name;
  final int priceCents;
  final int quantity;
  final int returnedQuantity;
  final int? subtotalCents;
  final int taxCents;
  final int? totalCents;

  int get returnableQuantity => quantity - returnedQuantity;

  int get lineSubtotalCents => subtotalCents ?? priceCents * quantity;

  int get lineTotalCents => totalCents ?? lineSubtotalCents + taxCents;

  Map<String, Object?> toMap() => {
    'product_id': productId,
    'barcode': barcode,
    'name': name,
    'price_cents': priceCents,
    'quantity': quantity,
    'subtotal_cents': lineSubtotalCents,
    'tax_cents': taxCents,
    'total_cents': lineTotalCents,
  };

  factory SaleItem.fromMap(Map<String, Object?> map) => SaleItem(
    id: map['id'] as int?,
    productId: map['product_id'] as int?,
    barcode: map['barcode'] as String? ?? '',
    name: map['name'] as String? ?? '',
    priceCents: map['price_cents'] as int? ?? 0,
    quantity: map['quantity'] as int? ?? 1,
    returnedQuantity: map['returned_quantity'] as int? ?? 0,
    subtotalCents: map['subtotal_cents'] as int?,
    taxCents: map['tax_cents'] as int? ?? 0,
    totalCents: map['total_cents'] as int?,
  );
}

enum SaleStatus { completed, partialReturn, returned, cancelled }

class SaleReturn {
  const SaleReturn({
    required this.id,
    required this.createdAt,
    required this.reason,
    required this.refundCents,
    required this.isCancellation,
  });

  final int id;
  final DateTime createdAt;
  final String reason;
  final int refundCents;
  final bool isCancellation;

  factory SaleReturn.fromMap(Map<String, Object?> map) => SaleReturn(
    id: map['id'] as int,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    reason: map['reason'] as String? ?? '',
    refundCents: map['refund_cents'] as int? ?? 0,
    isCancellation: (map['is_cancellation'] as int? ?? 0) == 1,
  );
}

/// Venta ya cobrada.
class Sale {
  const Sale({
    this.id,
    required this.createdAt,
    required this.totalCents,
    required this.paidCents,
    required this.changeCents,
    required this.items,
    this.status = SaleStatus.completed,
    this.cancellationReason,
    this.refundedCents = 0,
    this.returns = const [],
    int? subtotalCents,
    this.taxCents = 0,
  }) : _subtotalCents = subtotalCents;

  final int? id;
  final DateTime createdAt;
  final int totalCents;
  final int paidCents;
  final int changeCents;
  final List<SaleItem> items;
  final SaleStatus status;
  final String? cancellationReason;
  final int refundedCents;
  final List<SaleReturn> returns;
  final int taxCents;
  final int? _subtotalCents;

  int get subtotalCents =>
      _subtotalCents ??
      items.fold(0, (sum, item) => sum + item.lineSubtotalCents);

  Map<String, Object?> toMap() => {
    'id': id,
    'created_at': createdAt.toIso8601String(),
    'total_cents': totalCents,
    'paid_cents': paidCents,
    'change_cents': changeCents,
    'status': status.name,
    'cancellation_reason': cancellationReason,
    'refunded_cents': refundedCents,
    'subtotal_cents': subtotalCents,
    'tax_cents': taxCents,
  };

  factory Sale.fromMap(
    Map<String, Object?> map, [
    List<SaleItem> items = const [],
    List<SaleReturn> returns = const [],
  ]) => Sale(
    id: map['id'] as int?,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    totalCents: map['total_cents'] as int? ?? 0,
    paidCents: map['paid_cents'] as int? ?? 0,
    changeCents: map['change_cents'] as int? ?? 0,
    items: items,
    status: SaleStatus.values.firstWhere(
      (status) => status.name == map['status'],
      orElse: () => SaleStatus.completed,
    ),
    cancellationReason: map['cancellation_reason'] as String?,
    refundedCents: map['refunded_cents'] as int? ?? 0,
    returns: returns,
    subtotalCents: map['subtotal_cents'] as int?,
    taxCents: map['tax_cents'] as int? ?? 0,
  );
}

class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.contact,
    this.phone,
    this.email,
    this.active = true,
  });

  final int id;
  final String name;
  final String? contact;
  final String? phone;
  final String? email;
  final bool active;

  factory Supplier.fromMap(Map<String, Object?> map) => Supplier(
    id: map['id'] as int,
    name: map['name'] as String? ?? '',
    contact: map['contact'] as String?,
    phone: map['phone'] as String?,
    email: map['email'] as String?,
    active: (map['active'] as int? ?? 1) == 1,
  );
}

enum InventoryMovementKind { purchase, adjustment, sale, returnItem }

class InventoryMovement {
  const InventoryMovement({
    required this.id,
    required this.createdAt,
    required this.kind,
    required this.productName,
    required this.barcode,
    required this.quantityDelta,
    required this.stockAfter,
    required this.reason,
    this.supplierName,
    this.unitCostCents,
    this.reference,
  });

  final int id;
  final DateTime createdAt;
  final InventoryMovementKind kind;
  final String productName;
  final String barcode;
  final int quantityDelta;
  final int stockAfter;
  final String reason;
  final String? supplierName;
  final int? unitCostCents;
  final String? reference;

  factory InventoryMovement.fromMap(Map<String, Object?> map) =>
      InventoryMovement(
        id: map['id'] as int,
        createdAt:
            DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        kind: InventoryMovementKind.values.firstWhere(
          (kind) => kind.name == map['kind'],
          orElse: () => InventoryMovementKind.adjustment,
        ),
        productName: map['product_name'] as String? ?? '',
        barcode: map['barcode'] as String? ?? '',
        quantityDelta: map['quantity_delta'] as int? ?? 0,
        stockAfter: map['stock_after'] as int? ?? 0,
        reason: map['reason'] as String? ?? '',
        supplierName: map['supplier_name'] as String?,
        unitCostCents: map['unit_cost_cents'] as int?,
        reference: map['reference'] as String?,
      );
}

enum CashKind {
  apertura,
  ingreso,
  retiro,
  venta,
  cierre,
  devolucion;

  String get label => switch (this) {
    CashKind.apertura => 'Apertura',
    CashKind.ingreso => 'Ingreso',
    CashKind.retiro => 'Retiro',
    CashKind.venta => 'Venta',
    CashKind.cierre => 'Cierre de turno',
    CashKind.devolucion => 'Reembolso',
  };

  static CashKind fromName(String name) => CashKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => CashKind.ingreso,
  );
}

class CashSession {
  const CashSession({
    required this.id,
    required this.openedAt,
    required this.openingCents,
    this.closedAt,
    this.expectedCents,
    this.countedCents,
    this.differenceCents,
  });

  final int id;
  final DateTime openedAt;
  final int openingCents;
  final DateTime? closedAt;
  final int? expectedCents;
  final int? countedCents;
  final int? differenceCents;

  bool get isOpen => closedAt == null;

  factory CashSession.fromMap(Map<String, Object?> map) => CashSession(
    id: map['id'] as int,
    openedAt:
        DateTime.tryParse(map['opened_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    openingCents: map['opening_cents'] as int? ?? 0,
    closedAt: DateTime.tryParse(map['closed_at'] as String? ?? ''),
    expectedCents: map['expected_cents'] as int?,
    countedCents: map['counted_cents'] as int?,
    differenceCents: map['difference_cents'] as int?,
  );
}

/// Usuario del sistema que inicia turno.
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.fullName,
    this.active = true,
  });

  final int id;
  final String username;
  final String fullName;
  final bool active;

  factory AppUser.fromMap(Map<String, Object?> map) => AppUser(
    id: map['id'] as int,
    username: map['username'] as String? ?? '',
    fullName: map['full_name'] as String? ?? '',
    active: (map['active'] as int? ?? 1) == 1,
  );
}

/// Movimiento del cajón de efectivo.
class CashTransaction {
  const CashTransaction({
    this.id,
    required this.createdAt,
    required this.kind,
    required this.amountCents,
    required this.balanceAfterCents,
    this.note,
  });

  final int? id;
  final DateTime createdAt;
  final CashKind kind;
  final int amountCents;
  final int balanceAfterCents;
  final String? note;

  Map<String, Object?> toMap() => {
    'id': id,
    'created_at': createdAt.toIso8601String(),
    'kind': kind.name,
    'amount_cents': amountCents,
    'balance_after_cents': balanceAfterCents,
    'note': note,
  };

  factory CashTransaction.fromMap(Map<String, Object?> map) => CashTransaction(
    id: map['id'] as int?,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    kind: CashKind.fromName(map['kind'] as String? ?? 'ingreso'),
    amountCents: map['amount_cents'] as int? ?? 0,
    balanceAfterCents: map['balance_after_cents'] as int? ?? 0,
    note: map['note'] as String?,
  );
}
