enum StockStatus { outOfStock, low, available }

enum TaxMode { included, added }

/// Forma de pago de una venta. **Solo el efectivo** entra al saldo del cajón;
/// tarjeta y transferencia se registran pero no suman al dinero en caja.
enum PaymentMethod {
  cash,
  card,
  transfer;

  String get label => switch (this) {
    PaymentMethod.cash => 'Efectivo',
    PaymentMethod.card => 'Tarjeta',
    PaymentMethod.transfer => 'Transferencia',
  };

  /// Métodos que se cobran fuera del POS (terminal / banco) y no dan cambio.
  bool get isElectronic => this != PaymentMethod.cash;

  static PaymentMethod fromName(String? name) => PaymentMethod.values.firstWhere(
    (method) => method.name == name,
    orElse: () => PaymentMethod.cash,
  );
}

/// Método configurado para abrir físicamente el cajón de dinero ("No venta").
enum CashDrawerMethod {
  none,
  printer,
  serial;

  String get label => switch (this) {
    CashDrawerMethod.none => 'Sin cajón de dinero',
    CashDrawerMethod.printer => 'Impresora térmica (ESC/POS)',
    CashDrawerMethod.serial => 'Puerto serie / USB (COM)',
  };

  static CashDrawerMethod fromName(String? name) =>
      CashDrawerMethod.values.firstWhere(
        (method) => method.name == name,
        orElse: () => CashDrawerMethod.none,
      );
}

class BusinessSettings {
  const BusinessSettings({
    this.businessName = 'Punto de Venta',
    this.businessType = '',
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
    this.isConfigured = false,
    this.autoOpenRegister = false,
    this.strictStockBlocking = false,
    this.drawerMethod = CashDrawerMethod.none,
    this.drawerPrinterName = '',
    this.drawerPortName = 'COM1',
    this.drawerBaudRate = 9600,
  });

  final String businessName;

  /// Giro o tipo de negocio (abarrotes, papelería, farmacia, etc.).
  final String businessType;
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

  /// Verdadero cuando ya se completó la configuración inicial del negocio.
  final bool isConfigured;

  /// Si es verdadero, al cobrar se abre la caja automáticamente (con saldo en
  /// cero) cuando no hay un turno abierto.
  final bool autoOpenRegister;

  /// Si es verdadero, la venta impide vender más piezas que la existencia
  /// disponible de un producto que usa inventario. Cuando es falso (por
  /// defecto), solo se advierte y la existencia puede quedar en negativo.
  final bool strictStockBlocking;

  /// Cómo se abre el cajón de dinero ("No venta").
  final CashDrawerMethod drawerMethod;

  /// Nombre exacto de la impresora de Windows que abre el cajón.
  final String drawerPrinterName;

  /// Puerto serie del cajón, por ejemplo `COM3`.
  final String drawerPortName;

  /// Velocidad del puerto serie del cajón.
  final int drawerBaudRate;

  bool get hasCashDrawer => drawerMethod != CashDrawerMethod.none;

  double get taxRatePercent => taxRateBasisPoints / 100;

  Map<String, Object?> toMap() => {
    'businessName': businessName,
    'businessType': businessType,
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
    'isConfigured': isConfigured,
    'autoOpenRegister': autoOpenRegister,
    'strictStockBlocking': strictStockBlocking,
    'drawerMethod': drawerMethod.name,
    'drawerPrinterName': drawerPrinterName,
    'drawerPortName': drawerPortName,
    'drawerBaudRate': drawerBaudRate,
  };

  factory BusinessSettings.fromMap(Map<String, Object?> map) =>
      BusinessSettings(
        businessName: map['businessName'] as String? ?? 'Punto de Venta',
        businessType: map['businessType'] as String? ?? '',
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
        isConfigured: map['isConfigured'] as bool? ?? false,
        autoOpenRegister: map['autoOpenRegister'] as bool? ?? false,
        strictStockBlocking: map['strictStockBlocking'] as bool? ?? false,
        drawerMethod: CashDrawerMethod.fromName(map['drawerMethod'] as String?),
        drawerPrinterName: map['drawerPrinterName'] as String? ?? '',
        drawerPortName: map['drawerPortName'] as String? ?? 'COM1',
        drawerBaudRate: map['drawerBaudRate'] as int? ?? 9600,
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
  const Product({
    this.id,
    required this.barcode,
    required this.name,
    required this.priceCents,
    this.stock = 0,
    this.active = true,
    this.imagePath,
    this.costCents = 0,
    this.profitPercent = 20,
    this.minStock = 0,
    this.usesInventory = true,
    this.sellsByWeight = false,
    this.departmentId,
    this.wholesalePriceCents,
    this.wholesaleMinQuantity,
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

  /// Precio de compra por pieza, en centavos.
  final int costCents;

  /// Porcentaje de ganancia aplicado sobre el costo.
  final int profitPercent;

  /// Existencia mínima deseada; alimenta el filtro "Stock bajo".
  final int minStock;

  /// Si es falso (servicios como copias o impresiones) la venta no descuenta
  /// ni valida existencias.
  final bool usesInventory;

  /// Si es verdadero la cantidad se puede vender con decimales (granel).
  final bool sellsByWeight;

  /// Departamento (categoría) al que pertenece, o `null`.
  final int? departmentId;

  /// Precio de mayoreo por pieza, en centavos, o `null` si no aplica.
  final int? wholesalePriceCents;

  /// Cantidad mínima a partir de la cual se aplica el precio de mayoreo.
  final int? wholesaleMinQuantity;

  final DateTime createdAt;

  double get price => priceCents / 100;

  /// Estado de existencias del producto, o `null` si no usa inventario
  /// (servicios, copias, impresiones): esos productos no entran en los filtros
  /// de stock ni en sus conteos.
  ///
  /// "Bajo" significa que la existencia ya llegó a su **stock mínimo**
  /// (`minStock`) sin agotarse: `0 < existencia <= minStock`.
  StockStatus? get stockStatus {
    if (!usesInventory) return null;
    return switch (stock) {
      <= 0 => StockStatus.outOfStock,
      _ when stock <= minStock => StockStatus.low,
      _ => StockStatus.available,
    };
  }

  Product copyWith({
    String? barcode,
    String? name,
    int? priceCents,
    int? stock,
    bool? active,
    String? imagePath,
    int? costCents,
    int? profitPercent,
    int? minStock,
    bool? usesInventory,
    bool? sellsByWeight,
    int? departmentId,
    int? wholesalePriceCents,
    int? wholesaleMinQuantity,
  }) {
    return Product(
      id: id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      priceCents: priceCents ?? this.priceCents,
      stock: stock ?? this.stock,
      active: active ?? this.active,
      imagePath: imagePath ?? this.imagePath,
      costCents: costCents ?? this.costCents,
      profitPercent: profitPercent ?? this.profitPercent,
      minStock: minStock ?? this.minStock,
      usesInventory: usesInventory ?? this.usesInventory,
      sellsByWeight: sellsByWeight ?? this.sellsByWeight,
      departmentId: departmentId ?? this.departmentId,
      wholesalePriceCents: wholesalePriceCents ?? this.wholesalePriceCents,
      wholesaleMinQuantity: wholesaleMinQuantity ?? this.wholesaleMinQuantity,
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
    'cost_cents': costCents,
    'profit_percent': profitPercent,
    'min_stock': minStock,
    'uses_inventory': usesInventory ? 1 : 0,
    'sells_by_weight': sellsByWeight ? 1 : 0,
    'department_id': departmentId,
    'wholesale_price_cents': wholesalePriceCents,
    'wholesale_min_quantity': wholesaleMinQuantity,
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
    costCents: map['cost_cents'] as int? ?? 0,
    profitPercent: map['profit_percent'] as int? ?? 20,
    minStock: map['min_stock'] as int? ?? 0,
    usesInventory: (map['uses_inventory'] as int? ?? 1) == 1,
    sellsByWeight: (map['sells_by_weight'] as int? ?? 0) == 1,
    departmentId: map['department_id'] as int?,
    wholesalePriceCents: map['wholesale_price_cents'] as int?,
    wholesaleMinQuantity: map['wholesale_min_quantity'] as int?,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// Departamento (categoría) del catálogo de productos.
class Department {
  const Department({this.id, required this.name, this.active = true});

  final int? id;
  final String name;
  final bool active;

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'active': active ? 1 : 0,
  };

  factory Department.fromMap(Map<String, Object?> map) => Department(
    id: map['id'] as int?,
    name: map['name'] as String? ?? '',
    active: (map['active'] as int? ?? 1) == 1,
  );
}

/// Cálculos puros de costo, ganancia, precio de venta y mayoreo. Todo se
/// resuelve con enteros (centavos) para no depender de `double`.
abstract final class Pricing {
  /// Precio de venta a partir del costo y el porcentaje de ganancia sobre el
  /// costo. Devuelve 0 cuando el costo es 0 (no hay base de cálculo).
  static int priceFromCost({
    required int costCents,
    required int profitPercent,
  }) {
    if (costCents <= 0) return 0;
    return _roundDiv(costCents * (100 + profitPercent), 100);
  }

  /// Porcentaje de ganancia sobre el costo a partir del precio de venta.
  /// Devuelve `null` cuando el costo es 0 (no se puede calcular).
  static int? profitPercentFromPrice({
    required int costCents,
    required int priceCents,
  }) {
    if (costCents <= 0) return null;
    return _roundDiv((priceCents - costCents) * 100, costCents);
  }

  /// Utilidad por pieza, en centavos (precio menos costo).
  static int unitProfitCents({
    required int costCents,
    required int priceCents,
  }) => priceCents - costCents;

  /// Precio unitario a aplicar según la cantidad: usa el precio de mayoreo
  /// cuando la cantidad alcanza el mínimo configurado.
  static int unitPriceCents(Product product, int quantity) {
    final min = product.wholesaleMinQuantity;
    final wholesale = product.wholesalePriceCents;
    if (min != null && wholesale != null && min > 0 && quantity >= min) {
      return wholesale;
    }
    return product.priceCents;
  }

  /// Importe de una línea (precio unitario aplicable por la cantidad).
  static int lineTotalCents(Product product, int quantity) =>
      unitPriceCents(product, quantity) * quantity;

  /// División entera redondeando al más cercano (mitad hacia afuera de cero).
  static int _roundDiv(int numerator, int denominator) {
    final negative = numerator < 0;
    final magnitude = negative ? -numerator : numerator;
    final quotient = (magnitude + denominator ~/ 2) ~/ denominator;
    return negative ? -quotient : quotient;
  }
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
    this.unitCostCents = 0,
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

  /// Costo unitario vigente del producto al momento de la venta. Permite
  /// reportar utilidad de ventas pasadas sin que cambie si el costo se edita.
  final int unitCostCents;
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
    'unit_cost_cents': unitCostCents,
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
    unitCostCents: map['unit_cost_cents'] as int? ?? 0,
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
    this.paymentMethod = PaymentMethod.cash,
    this.paymentReference,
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

  /// Forma de pago con la que se cobró la venta (efectivo/tarjeta/transferencia).
  final PaymentMethod paymentMethod;

  /// Folio o últimos dígitos de la operación (opcional, tarjeta/transferencia).
  final String? paymentReference;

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
    'payment_method': paymentMethod.name,
    'payment_reference': paymentReference,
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
    paymentMethod: PaymentMethod.fromName(map['payment_method'] as String?),
    paymentReference: map['payment_reference'] as String?,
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

/// Rol del usuario dentro del sistema.
enum UserRole {
  admin,
  empleado;

  String get label => switch (this) {
    UserRole.admin => 'Administrador',
    UserRole.empleado => 'Empleado',
  };

  static UserRole fromName(String? name) => UserRole.values.firstWhere(
    (role) => role.name == name,
    orElse: () => UserRole.empleado,
  );
}

/// Usuario del sistema que inicia turno.
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.fullName,
    this.role = UserRole.empleado,
    this.active = true,
  });

  final int id;
  final String username;
  final String fullName;
  final UserRole role;
  final bool active;

  bool get isAdmin => role == UserRole.admin;

  factory AppUser.fromMap(Map<String, Object?> map) => AppUser(
    id: map['id'] as int,
    username: map['username'] as String? ?? '',
    fullName: map['full_name'] as String? ?? '',
    role: UserRole.fromName(map['role'] as String?),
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

/// Registro de auditoría de cada intento de apertura del cajón de dinero.
class DrawerEvent {
  const DrawerEvent({
    required this.id,
    required this.createdAt,
    required this.username,
    required this.method,
    required this.success,
    this.detail,
  });

  final int id;
  final DateTime createdAt;
  final String username;
  final CashDrawerMethod method;
  final bool success;
  final String? detail;

  factory DrawerEvent.fromMap(Map<String, Object?> map) => DrawerEvent(
    id: map['id'] as int? ?? 0,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    username: map['username'] as String? ?? '',
    method: CashDrawerMethod.fromName(map['method'] as String?),
    success: (map['success'] as int? ?? 1) == 1,
    detail: map['detail'] as String?,
  );
}
