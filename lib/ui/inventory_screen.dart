import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/database.dart';
import '../core/money.dart';
import '../models.dart';
import '../repositories.dart';
import 'app_theme.dart';
import 'widgets.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late final AppDatabase _database;
  late final TabController _tabs;
  List<Product> _products = [];
  List<Supplier> _suppliers = [];
  List<InventoryMovement> _movements = [];
  bool _loading = true;
  int _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _tabs = TabController(length: 2, vsync: this);
    _database.dataChanges.addListener(_onDataChanged);
    _reload();
  }

  void _onDataChanged() => unawaited(_reload());

  @override
  void dispose() {
    _database.dataChanges.removeListener(_onDataChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_reloadGeneration;
    final productRepository = context.read<ProductRepository>();
    final inventory = context.read<InventoryRepository>();
    final products = await productRepository.getAll();
    final suppliers = await inventory.getSuppliers(activeOnly: false);
    final movements = await inventory.getMovements();
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _products = products;
      _suppliers = suppliers;
      _movements = movements;
      _loading = false;
    });
  }

  Future<void> _addSupplier() async {
    final name = TextEditingController();
    final contact = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    try {
      final form = await showDialog<List<String>>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Nuevo proveedor'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nombre *'),
                ),
                TextField(
                  controller: contact,
                  decoration: const InputDecoration(labelText: 'Contacto'),
                ),
                TextField(
                  controller: phone,
                  decoration: const InputDecoration(labelText: 'Teléfono'),
                ),
                TextField(
                  controller: email,
                  decoration: const InputDecoration(labelText: 'Correo'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                Navigator.pop(context, [
                  name.text,
                  contact.text,
                  phone.text,
                  email.text,
                ]);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      );
      if (form == null || !mounted) return;
      await context.read<InventoryRepository>().addSupplier(
        name: form[0],
        contact: form[1],
        phone: form[2],
        email: form[3],
      );
    } catch (error) {
      if (mounted) _showMessage('No se pudo guardar el proveedor: $error');
    } finally {
      name.dispose();
      contact.dispose();
      phone.dispose();
      email.dispose();
    }
  }

  Future<void> _recordMovement() async {
    if (_products.isEmpty) {
      _showMessage('Primero registra un producto.');
      return;
    }
    final activeSuppliers = _suppliers
        .where((supplier) => supplier.active)
        .toList();

    final quantity = TextEditingController();
    final cost = TextEditingController();
    final reason = TextEditingController();
    var kind = InventoryMovementKind.purchase;
    var productId = _products.first.id!;
    int? supplierId = activeSuppliers.isEmpty ? null : activeSuppliers.first.id;
    var error = '';
    final inventoryRepository = context.read<InventoryRepository>();

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Movimiento de inventario'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<InventoryMovementKind>(
                      segments: const [
                        ButtonSegment(
                          value: InventoryMovementKind.purchase,
                          label: Text('Entrada'),
                          icon: Icon(LucideIcons.squarePlus),
                        ),
                        ButtonSegment(
                          value: InventoryMovementKind.adjustment,
                          label: Text('Ajuste'),
                          icon: Icon(LucideIcons.slidersHorizontal),
                        ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (selection) => setDialogState(() {
                        kind = selection.first;
                        error = '';
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: productId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Producto'),
                      items: [
                        for (final product in _products)
                          DropdownMenuItem(
                            value: product.id,
                            child: Text(
                              '${product.name} · Stock ${product.stock}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => productId = value);
                        }
                      },
                    ),
                    if (kind == InventoryMovementKind.purchase) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: supplierId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Proveedor',
                        ),
                        items: [
                          for (final supplier in activeSuppliers)
                            DropdownMenuItem(
                              value: supplier.id,
                              child: Text(supplier.name),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => supplierId = value);
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: quantity,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: kind == InventoryMovementKind.purchase
                            ? 'Cantidad recibida'
                            : 'Existencia contada',
                      ),
                    ),
                    if (kind == InventoryMovementKind.purchase) ...[
                      const SizedBox(height: 12),
                      AmountField(controller: cost, label: 'Costo unitario'),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: reason,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: kind == InventoryMovementKind.purchase
                            ? 'Factura / motivo *'
                            : 'Motivo del ajuste *',
                      ),
                    ),
                    if (error.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  final parsedQuantity = int.tryParse(quantity.text.trim());
                  final parsedCost = pesitosToCents(cost.text);
                  final selectedSupplierId = supplierId;
                  if (parsedQuantity == null) {
                    setDialogState(
                      () => error = 'Completa producto y cantidad.',
                    );
                    return;
                  }
                  try {
                    if (kind == InventoryMovementKind.purchase) {
                      if (selectedSupplierId == null || parsedCost == null) {
                        setDialogState(
                          () => error =
                              'Selecciona proveedor e ingresa el costo.',
                        );
                        return;
                      }
                      await inventoryRepository.receivePurchase(
                        productId: productId,
                        supplierId: selectedSupplierId,
                        quantity: parsedQuantity,
                        unitCostCents: parsedCost,
                        reason: reason.text,
                      );
                    } else {
                      await inventoryRepository.adjustStock(
                        productId: productId,
                        countedStock: parsedQuantity,
                        reason: reason.text,
                      );
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  } catch (exception) {
                    setDialogState(() => error = exception.toString());
                  }
                },
                child: const Text('Guardar movimiento'),
              ),
            ],
          ),
        ),
      );
    } finally {
      quantity.dispose();
      cost.dispose();
      reason.dispose();
    }
  }

  Future<void> _setSupplierActive(Supplier supplier, bool active) async {
    try {
      await context.read<InventoryRepository>().setSupplierActive(
        supplier.id,
        active,
      );
    } catch (error) {
      _showMessage('No se pudo actualizar el proveedor: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 520;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario y proveedores'),
        actions: [
          if (compact) ...[
            IconButton(
              tooltip: 'Agregar proveedor',
              onPressed: _addSupplier,
              icon: const Icon(LucideIcons.userPlus),
            ),
            IconButton.filledTonal(
              tooltip: 'Registrar compra o ajuste',
              onPressed: _recordMovement,
              icon: const Icon(LucideIcons.squarePlus),
            ),
            const SizedBox(width: 4),
          ] else ...[
            TextButton.icon(
              onPressed: _addSupplier,
              icon: const Icon(LucideIcons.userPlus),
              label: const Text('Proveedor'),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _recordMovement,
                icon: const Icon(LucideIcons.squarePlus),
                label: const Text('Compra / ajuste'),
              ),
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Movimientos'),
            Tab(text: 'Proveedores'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [_movementList(theme), _supplierList(theme)],
            ),
    );
  }

  Widget _movementList(ThemeData theme) {
    if (_movements.isEmpty) {
      return Center(
        child: Text(
          'Aún no hay movimientos de inventario.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _movements.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final movement = _movements[index];
        final isIncrease = movement.quantityDelta > 0;
        final color = isIncrease ? AppColors.success : theme.colorScheme.error;
        final kindLabel = switch (movement.kind) {
          InventoryMovementKind.purchase => 'Entrada de compra',
          InventoryMovementKind.adjustment => 'Ajuste',
          InventoryMovementKind.sale => 'Venta',
          InventoryMovementKind.returnItem => 'Devolución',
        };
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.1),
              child: Icon(isIncrease ? LucideIcons.plus : LucideIcons.minus, color: color),
            ),
            title: Text('${movement.productName} · $kindLabel'),
            subtitle: Text(
              '${DateFormat('dd/MM/yyyy HH:mm').format(movement.createdAt.toLocal())}'
              ' · ${movement.reason}'
              '${movement.supplierName == null ? '' : ' · ${movement.supplierName}'}'
              '${movement.reference == null ? '' : ' · ${movement.reference}'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${movement.quantityDelta > 0 ? '+' : ''}${movement.quantityDelta}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Stock ${movement.stockAfter}',
                  style: theme.textTheme.bodySmall,
                ),
                if (movement.unitCostCents != null)
                  Text(
                    '${formatCents(movement.unitCostCents!)} c/u',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _supplierList(ThemeData theme) {
    if (_suppliers.isEmpty) {
      return Center(
        child: Text(
          'Aún no hay proveedores registrados.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _suppliers.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final supplier = _suppliers[index];
        return Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(LucideIcons.store)),
            title: Text(supplier.name),
            subtitle: Text(
              [supplier.contact, supplier.phone, supplier.email]
                  .whereType<String>()
                  .where((value) => value.isNotEmpty)
                  .join(' · '),
            ),
            trailing: Switch(
              value: supplier.active,
              onChanged: (value) => _setSupplierActive(supplier, value),
            ),
          ),
        );
      },
    );
  }
}
