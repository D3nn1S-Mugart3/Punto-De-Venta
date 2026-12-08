import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../core/database.dart';
import '../core/product_images.dart';
import '../models.dart';
import '../repositories.dart';
import 'app_theme.dart';
import 'inventory_screen.dart';
import 'widgets.dart';

enum ProductStockFilter { outOfStock, low, sufficient }

enum ProductCatalogView { list, grid }

List<Product> filterProducts(
  Iterable<Product> products, {
  String query = '',
  ProductStockFilter? stockFilter,
  int? departmentId,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return products.where((product) {
    final matchesQuery =
        normalizedQuery.isEmpty ||
        product.name.toLowerCase().contains(normalizedQuery) ||
        product.barcode.toLowerCase().contains(normalizedQuery);
    final matchesDepartment =
        departmentId == null || product.departmentId == departmentId;
    // Los productos sin inventario tienen `stockStatus` nulo y quedan fuera de
    // cualquier filtro de stock (agotados / bajo / suficiente).
    final status = product.stockStatus;
    final matchesStock = switch (stockFilter) {
      null => true,
      ProductStockFilter.outOfStock => status == StockStatus.outOfStock,
      ProductStockFilter.low => status == StockStatus.low,
      ProductStockFilter.sufficient => status == StockStatus.available,
    };
    return matchesQuery && matchesDepartment && matchesStock;
  }).toList();
}

/// Gestión del catálogo de productos (CRUD y búsqueda).
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  late final AppDatabase _database;
  late final DepartmentRepository? _departmentRepository;
  List<Product> _products = [];
  List<Product> _allProducts = [];
  List<Department> _departments = const [];
  String _query = '';
  ProductStockFilter? _stockFilter;
  int? _departmentFilter;
  ProductCatalogView _catalogView = ProductCatalogView.list;
  bool _loading = true;
  int _reloadGeneration = 0;

  /// Clave en la tabla `meta` donde se recuerda la vista del catálogo.
  static const _catalogViewKey = 'products_catalog_view';

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _departmentRepository = context.read<DepartmentRepository?>();
    _database.dataChanges.addListener(_onDataChanged);
    unawaited(_loadCatalogView());
    unawaited(_loadDepartments());
    _reload();
  }

  /// Carga los departamentos para el filtro; `null` sin provider (pruebas).
  Future<void> _loadDepartments() async {
    final repository = _departmentRepository;
    if (repository == null) return;
    final departments = await repository.getAll();
    if (!mounted) return;
    setState(() => _departments = departments);
  }

  /// Recupera la vista de catálogo guardada (lista o cuadrícula).
  Future<void> _loadCatalogView() async {
    final stored = await _database.readMeta(_catalogViewKey);
    if (!mounted || stored == null) return;
    if (stored == ProductCatalogView.grid.name) {
      setState(() => _catalogView = ProductCatalogView.grid);
    }
  }

  /// Cambia la vista del catálogo y la deja guardada para la próxima sesión.
  void _setCatalogView(ProductCatalogView view) {
    if (view == _catalogView) return;
    setState(() => _catalogView = view);
    unawaited(_database.writeMeta(_catalogViewKey, view.name));
  }

  void _onDataChanged() {
    unawaited(_reload());
    unawaited(_loadDepartments());
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _database.dataChanges.removeListener(_onDataChanged);
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_reloadGeneration;
    final repo = context.read<ProductRepository>();
    final allProducts = await repo.getAll();
    if (!mounted || generation != _reloadGeneration) return;
    final products = filterProducts(
      allProducts,
      query: _query,
      stockFilter: _stockFilter,
      departmentId: _departmentFilter,
    );
    setState(() {
      _allProducts = allProducts;
      _products = products;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final repo = context.read<ProductRepository>();
    final product = await showDialog<Product>(
      context: context,
      builder: (_) => const ProductEditor(),
    );
    if (product == null || !mounted) return;
    await repo.insert(product);
  }

  Future<void> _edit(Product product) async {
    final repo = context.read<ProductRepository>();
    final updated = await showDialog<Product>(
      context: context,
      builder: (_) => ProductEditor(initial: product),
    );
    if (updated == null || !mounted) return;
    await repo.update(updated);
    if (product.imagePath != updated.imagePath) {
      await deleteProductImage(product.imagePath);
    }
  }

  Future<void> _delete(Product product) async {
    final repo = context.read<ProductRepository>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Eliminar producto',
      message: '¿Eliminar "${product.name}" del catálogo?',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await repo.delete(product.id!);
    await deleteProductImage(product.imagePath);
    messenger.showSnackBar(
      SnackBar(
        content: Text('${product.name} eliminado'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 520;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos'),
        actions: [
          if (compact) ...[
            IconButton(
              tooltip: 'Inventario',
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const InventoryScreen()),
              ),
              icon: const Icon(Icons.inventory_2_outlined),
            ),
            IconButton.filledTonal(
              tooltip: 'Nuevo producto',
              onPressed: _create,
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 4),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const InventoryScreen()),
                ),
                icon: const Icon(Icons.history),
                label: const Text('Inventario'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add),
                label: const Text('Nuevo producto'),
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              autofocus: !Platform.isAndroid && !Platform.isIOS,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o código de barras…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                          _reload();
                          _searchFocus.requestFocus();
                        },
                      ),
                filled: true,
                fillColor: theme.colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
              ),
              onChanged: (value) {
                setState(() => _query = value);
                _reload();
              },
            ),
          ),
          if (!_loading && _allProducts.isNotEmpty) _catalogControls(theme),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                ? Center(
                    child: Text(
                      _allProducts.isEmpty
                          ? 'Sin productos. Crea uno con "Nuevo producto".'
                          : 'No hay productos con estos filtros.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  )
                : _catalogView == ProductCatalogView.list
                ? ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) =>
                        _productTile(theme, _products[index]),
                  )
                : _productGrid(theme),
          ),
        ],
      ),
    );
  }

  Widget _catalogControls(ThemeData theme) {
    // Los conteos respetan el filtro de departamento; los productos sin
    // inventario (`stockStatus` nulo) no cuentan en ningún estado.
    final scope = _departmentFilter == null
        ? _allProducts
        : _allProducts
              .where((product) => product.departmentId == _departmentFilter)
              .toList();
    final outOfStockCount = scope
        .where((product) => product.stockStatus == StockStatus.outOfStock)
        .length;
    final lowCount = scope
        .where((product) => product.stockStatus == StockStatus.low)
        .length;
    final sufficientCount = scope
        .where((product) => product.stockStatus == StockStatus.available)
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.panel),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _departmentFilterControl(theme),
                _stockFilterChip(
                  theme,
                  filter: ProductStockFilter.outOfStock,
                  label: 'Agotados',
                  count: outOfStockCount,
                  color: AppColors.danger,
                  icon: Icons.remove_shopping_cart_outlined,
                ),
                _stockFilterChip(
                  theme,
                  filter: ProductStockFilter.low,
                  label: 'Stock bajo',
                  count: lowCount,
                  color: AppColors.warning,
                  icon: Icons.warning_amber_rounded,
                ),
                _stockFilterChip(
                  theme,
                  filter: ProductStockFilter.sufficient,
                  label: 'Suficiente',
                  count: sufficientCount,
                  color: AppColors.success,
                  icon: Icons.check_circle_outline,
                ),
                Text(
                  _stockFilter == null
                      ? 'Todos · ${_products.length}'
                      : '${_products.length} resultados',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
            SegmentedButton<ProductCatalogView>(
              segments: const [
                ButtonSegment(
                  value: ProductCatalogView.list,
                  icon: Icon(Icons.view_list_outlined),
                  tooltip: 'Vista de lista',
                ),
                ButtonSegment(
                  value: ProductCatalogView.grid,
                  icon: Icon(Icons.grid_view_outlined),
                  tooltip: 'Vista de cuadrícula',
                ),
              ],
              selected: {_catalogView},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  _setCatalogView(selection.first),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stockFilterChip(
    ThemeData theme, {
    required ProductStockFilter filter,
    required String label,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    final selected = _stockFilter == filter;
    return FilterChip(
      avatar: Icon(
        icon,
        size: 17,
        color: selected ? color : theme.colorScheme.outline,
      ),
      label: Text('$label ($count)'),
      selected: selected,
      showCheckmark: false,
      backgroundColor: color.withValues(alpha: 0.06),
      selectedColor: color.withValues(alpha: 0.16),
      side: BorderSide(color: selected ? color : color.withValues(alpha: 0.25)),
      labelStyle: TextStyle(
        color: selected ? color : theme.colorScheme.onSurface,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (value) {
        _stockFilter = value ? filter : null;
        _applyFilters();
      },
    );
  }

  /// Vuelve a calcular la lista visible con la búsqueda, el estado de stock y
  /// el departamento seleccionados.
  void _applyFilters() {
    setState(() {
      _products = filterProducts(
        _allProducts,
        query: _query,
        stockFilter: _stockFilter,
        departmentId: _departmentFilter,
      );
    });
  }

  /// Filtro por departamento; se oculta si todavía no hay departamentos.
  Widget _departmentFilterControl(ThemeData theme) {
    if (_departments.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 220,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Departamento',
          prefixIcon: Icon(Icons.folder_outlined),
          isDense: true,
          border: OutlineInputBorder(),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int?>(
            value: _departmentFilter,
            isExpanded: true,
            isDense: true,
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Todos los departamentos'),
              ),
              for (final department in _departments)
                DropdownMenuItem<int?>(
                  value: department.id,
                  child: Text(
                    department.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              _departmentFilter = value;
              _applyFilters();
            },
          ),
        ),
      ),
    );
  }

  Widget _productTile(ThemeData theme, Product product) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return _mobileProductTile(theme, product);
    }
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        onTap: () => _edit(product),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _productThumb(product.imagePath, size: 52),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!product.active) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.block,
                            size: 16,
                            color: theme.colorScheme.error,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      product.barcode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _stockBadge(product),
                ),
              ),
              const SizedBox(width: 10),
              _profitChip(theme, product),
              const SizedBox(width: 10),
              SizedBox(
                width: 100,
                child: Text(
                  formatCents(product.priceCents),
                  textAlign: TextAlign.right,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Editar producto',
                onPressed: () => _edit(product),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Eliminar producto',
                onPressed: () => _delete(product),
                color: theme.colorScheme.error,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobileProductTile(ThemeData theme, Product product) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        onTap: () => _edit(product),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _productThumb(product.imagePath, size: 48),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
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
                            if (!product.active) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.block,
                                size: 16,
                                color: theme.colorScheme.error,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          product.barcode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Opciones del producto',
                    onSelected: (value) {
                      if (value == 'edit') _edit(product);
                      if (value == 'delete') _delete(product);
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Editar')),
                      PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [_stockBadge(product), _profitChip(theme, product)],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'Precio de venta',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        formatCents(product.priceCents),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _productGrid(ThemeData theme) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 340,
        mainAxisExtent: 228,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index];
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _productThumb(product.imagePath, size: 64),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            formatCents(product.priceCents),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _stockBadge(product),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadii.control),
                      ),
                      child: Text(
                        'Ganancia ${product.profitPercent}%',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!product.active)
                      Text(
                        'Inactivo',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                const Divider(height: 1),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.barcode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar producto',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _edit(product),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Eliminar producto',
                      visualDensity: VisualDensity.compact,
                      color: theme.colorScheme.error,
                      onPressed: () => _delete(product),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _stockBadge(Product product) {
    final status = product.stockStatus;
    final (color, label, icon) = switch (status) {
      null => (
        Theme.of(context).colorScheme.outline,
        'Sin inventario',
        Icons.miscellaneous_services_outlined,
      ),
      StockStatus.outOfStock => (
        AppColors.danger,
        'Agotado',
        Icons.remove_shopping_cart_outlined,
      ),
      StockStatus.low => (
        AppColors.warning,
        'Bajo: ${product.stock}',
        Icons.warning_amber_rounded,
      ),
      StockStatus.available => (
        AppColors.success,
        'Stock: ${product.stock}',
        Icons.inventory_2_outlined,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Ganancia sobre el costo (%) del producto. Se muestra solo en el catálogo
  /// (en Venta no se expone esta información).
  Widget _profitChip(ThemeData theme, Product product) {
    return SizedBox(
      width: 72,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            'Ganancia',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          Text(
            '${product.profitPercent}%',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  /// Miniatura del producto; un ícono genérico si no tiene foto o si el
  /// archivo no se encuentra.
  Widget _productThumb(String? imagePath, {double size = 44}) {
    final resolved = resolveProductImagePath(imagePath);
    if (resolved == null) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.inventory_2_outlined),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.image),
      child: Image.file(
        File(resolved),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => CircleAvatar(
          backgroundColor: Theme.of(
            context,
          ).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image_outlined),
        ),
      ),
    );
  }
}

/// Diálogo para crear o editar un producto. El campo de código acepta el
/// código de barras del escáner directamente (el escáner lo escribe y envía
/// Enter).
class ProductEditor extends StatefulWidget {
  const ProductEditor({super.key, this.initial});

  final Product? initial;

  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  late final TextEditingController _barcode;
  late final TextEditingController _name;
  late final TextEditingController _cost;
  late final TextEditingController _profit;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _minStock;
  late final TextEditingController _wholesalePrice;
  late final TextEditingController _wholesaleMinQuantity;
  late bool _active;
  late bool _usesInventory;
  late bool _sellsByWeight;
  int? _departmentId;
  List<Department> _departments = const [];
  int _currentStock = 0;
  String? _imagePath;
  String? _imageSourcePath;
  String? _error;

  /// Bandera que evita bucles de actualización entre los campos de costo,
  /// ganancia y precio (mientras un campo se recalcula no se dispara otro).
  bool _syncing = false;

  /// Valor sentinela del dropdown de departamento para "crear uno nuevo".
  static const int _newDepartmentSentinel = -1;

  bool get isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _barcode = TextEditingController(text: p?.barcode ?? '');
    _name = TextEditingController(text: p?.name ?? '');
    _cost = TextEditingController(
      text: p == null || p.costCents == 0 ? '' : _centsToText(p.costCents),
    );
    _profit = TextEditingController(text: '${p?.profitPercent ?? 20}');
    _price = TextEditingController(
      text: p == null ? '' : _centsToText(p.priceCents),
    );
    _currentStock = p?.stock ?? 0;
    _stock = TextEditingController(
      text: p == null ? '0' : '${p.stock}',
    );
    _minStock = TextEditingController(text: '${p?.minStock ?? 0}');
    _wholesalePrice = TextEditingController(
      text: p?.wholesalePriceCents == null
          ? ''
          : _centsToText(p!.wholesalePriceCents!),
    );
    _wholesaleMinQuantity = TextEditingController(
      text: p?.wholesaleMinQuantity == null ? '' : '${p!.wholesaleMinQuantity}',
    );
    _active = p?.active ?? true;
    _usesInventory = p?.usesInventory ?? true;
    _sellsByWeight = p?.sellsByWeight ?? false;
    _departmentId = p?.departmentId;
    _imagePath = p?.imagePath;
    unawaited(_loadDepartments());
  }

  static String _centsToText(int cents) => (cents / 100).toStringAsFixed(2);

  /// Lee el repositorio de departamentos; `null` en entornos sin provider
  /// (por ejemplo, pruebas de widget aisladas).
  DepartmentRepository? get _departmentRepository =>
      context.read<DepartmentRepository?>();

  Future<void> _loadDepartments() async {
    final repository = _departmentRepository;
    if (repository == null) return;
    final departments = await repository.getAll();
    if (!mounted) return;
    setState(() => _departments = departments);
  }

  Future<void> _pickPhoto() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Seleccionar foto del producto',
        type: FileType.image,
      );
      if (files.isEmpty) return;
      final source = files.first.path;
      if (source == null) return;
      if (!mounted) return;
      setState(() {
        _imagePath = source;
        _imageSourcePath = source;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo cargar la imagen.');
      }
    }
  }

  void _removePhoto() {
    if (_imagePath == null) return;
    setState(() {
      _imagePath = null;
      _imageSourcePath = null;
    });
  }

  Widget _photoSection(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (resolveProductImagePath(_imagePath) case final path?)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.control),
            child: Image.file(
              File(path),
              width: 72,
              height: 72,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 72,
                height: 72,
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.broken_image_outlined),
              ),
            ),
          )
        else
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: Icon(
              Icons.add_a_photo_outlined,
              color: theme.colorScheme.outline,
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Seleccionar foto'),
              ),
              if (_imagePath != null)
                TextButton.icon(
                  onPressed: _removePhoto,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Quitar foto'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _barcode.dispose();
    _name.dispose();
    _cost.dispose();
    _profit.dispose();
    _price.dispose();
    _stock.dispose();
    _minStock.dispose();
    _wholesalePrice.dispose();
    _wholesaleMinQuantity.dispose();
    super.dispose();
  }

  int get _costCents => pesitosToCents(_cost.text) ?? 0;

  /// Recalcula el precio de venta a partir del costo y el porcentaje de
  /// ganancia. Solo actualiza el campo de precio (no dispara su `onChanged`).
  void _recomputePriceFromCost() {
    if (_syncing) return;
    final cost = _costCents;
    final profit = int.tryParse(_profit.text.trim());
    if (cost <= 0 || profit == null) return;
    _syncing = true;
    _price.text = _centsToText(
      Pricing.priceFromCost(costCents: cost, profitPercent: profit),
    );
    _syncing = false;
  }

  /// Recalcula el porcentaje de ganancia a partir del precio de venta.
  /// Solo actualiza el campo de ganancia (no dispara su `onChanged`).
  void _recomputeProfitFromPrice() {
    if (_syncing) return;
    final cost = _costCents;
    final price = pesitosToCents(_price.text);
    if (cost <= 0 || price == null) return;
    final profit = Pricing.profitPercentFromPrice(
      costCents: cost,
      priceCents: price,
    );
    if (profit == null) return;
    _syncing = true;
    _profit.text = '$profit';
    _syncing = false;
  }

  Future<void> _createDepartment() async {
    final repository = _departmentRepository;
    if (repository == null) return;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nuevo departamento'),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nombre del departamento'),
            onSubmitted: (value) {
              final trimmed = value.trim();
              if (trimmed.isNotEmpty) Navigator.pop(dialogContext, trimmed);
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final trimmed = controller.text.trim();
              if (trimmed.isEmpty) return;
              Navigator.pop(dialogContext, trimmed);
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    try {
      final id = await repository.insert(Department(name: name));
      await _loadDepartments();
      if (!mounted) return;
      setState(() => _departmentId = id);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'No se pudo crear el departamento: $error');
      }
    }
  }

  /// Ajusta la existencia de un producto existente registrando el movimiento
  /// en el historial de inventario (la existencia no se edita directo).
  Future<void> _adjustStock() async {
    final productId = widget.initial?.id;
    final repository = context.read<InventoryRepository?>();
    if (productId == null || repository == null) return;
    final quantity = TextEditingController(text: '$_currentStock');
    final reason = TextEditingController();
    var error = '';
    try {
      final newStock = await showDialog<int>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Ajustar inventario'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: quantity,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Existencia nueva',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Motivo del ajuste *',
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
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  final parsed = int.tryParse(quantity.text.trim());
                  if (parsed == null || parsed < 0) {
                    setDialogState(
                      () => error = 'Ingresa una existencia válida (0 o más).',
                    );
                    return;
                  }
                  try {
                    await repository.adjustStock(
                      productId: productId,
                      countedStock: parsed,
                      reason: reason.text,
                    );
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, parsed);
                    }
                  } catch (exception) {
                    setDialogState(() => error = exception.toString());
                  }
                },
                child: const Text('Guardar ajuste'),
              ),
            ],
          ),
        ),
      );
      if (newStock != null && mounted) {
        setState(() {
          _currentStock = newStock;
          _stock.text = '$newStock';
        });
      }
    } finally {
      quantity.dispose();
      reason.dispose();
    }
  }

  Future<void> _save() async {
    final barcode = _barcode.text.trim();
    final name = _name.text.trim();
    final priceCents = pesitosToCents(_price.text);
    final costCents = _cost.text.trim().isEmpty
        ? 0
        : pesitosToCents(_cost.text);
    final profitPercent = int.tryParse(_profit.text.trim());
    final minStock = int.tryParse(_minStock.text.trim()) ?? 0;
    final stock = isEditing
        ? _currentStock
        : (_usesInventory ? (int.tryParse(_stock.text.trim()) ?? 0) : 0);
    final wholesalePriceCents = _wholesalePrice.text.trim().isEmpty
        ? null
        : pesitosToCents(_wholesalePrice.text);
    final wholesaleMinQuantity = _wholesaleMinQuantity.text.trim().isEmpty
        ? null
        : int.tryParse(_wholesaleMinQuantity.text.trim());

    setState(() => _error = null);
    if (barcode.isEmpty) {
      setState(() => _error = 'El código de barras es obligatorio.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _error = 'El nombre es obligatorio.');
      return;
    }
    if (priceCents == null) {
      setState(() => _error = 'El precio de venta no es válido.');
      return;
    }
    if (priceCents <= 0) {
      setState(() => _error = 'El precio de venta debe ser mayor a 0.');
      return;
    }
    if (costCents == null) {
      setState(() => _error = 'El costo no es válido.');
      return;
    }
    if (costCents < 0) {
      setState(() => _error = 'El costo no puede ser negativo.');
      return;
    }
    if (stock < 0) {
      setState(() => _error = 'La existencia no puede ser negativa.');
      return;
    }
    if (minStock < 0) {
      setState(() => _error = 'El stock mínimo no puede ser negativo.');
      return;
    }
    if (wholesalePriceCents != null && wholesalePriceCents <= 0) {
      setState(() => _error = 'El precio de mayoreo debe ser mayor a 0.');
      return;
    }
    if (wholesaleMinQuantity != null && wholesaleMinQuantity <= 0) {
      setState(
        () => _error = 'La cantidad mínima de mayoreo debe ser mayor a 0.',
      );
      return;
    }

    final repository = context.read<ProductRepository?>();
    if (repository != null) {
      final owner = await repository.byBarcode(barcode);
      if (!mounted) return;
      if (owner != null && owner.id != widget.initial?.id) {
        setState(
          () => _error =
              'El código "$barcode" ya lo usa el producto "${owner.name}".',
        );
        return;
      }
    }

    var imagePath = _imagePath;
    final imageSourcePath = _imageSourcePath;
    if (imageSourcePath != null) {
      imagePath = await storeProductImage(imageSourcePath);
      if (!mounted) {
        if (imagePath != null) await deleteProductImage(imagePath);
        return;
      }
      if (imagePath == null) {
        setState(() => _error = 'No se pudo guardar la foto del producto.');
        return;
      }
    }

    final product = Product(
      id: widget.initial?.id,
      barcode: barcode,
      name: name,
      priceCents: priceCents,
      stock: stock,
      active: _active,
      imagePath: imagePath,
      costCents: costCents,
      profitPercent: profitPercent ?? widget.initial?.profitPercent ?? 20,
      minStock: minStock,
      usesInventory: _usesInventory,
      sellsByWeight: _sellsByWeight,
      departmentId: _departmentId,
      wholesalePriceCents: wholesalePriceCents,
      wholesaleMinQuantity: wholesaleMinQuantity,
      createdAt: widget.initial?.createdAt ?? DateTime.now(),
    );
    Navigator.pop(context, product);
  }

  /// Texto bajo el precio: utilidad por pieza o aviso si el precio no cubre el
  /// costo (no bloquea el guardado).
  Widget _profitHint(ThemeData theme) {
    final cost = _costCents;
    final price = pesitosToCents(_price.text) ?? 0;
    if (cost <= 0 || price <= 0) return const SizedBox.shrink();
    final profit = Pricing.unitProfitCents(costCents: cost, priceCents: price);
    if (price <= cost) {
      return Text(
        'El precio es menor o igual al costo: pierdes '
        '${formatCents(-profit)} por pieza.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return Text(
      'Ganas ${formatCents(profit)} por pieza',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.outline,
      ),
    );
  }

  Widget _wholesaleSection(ThemeData theme) {
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 8),
        initiallyExpanded: widget.initial?.wholesalePriceCents != null,
        title: const Text('Precio de mayoreo (opcional)'),
        subtitle: const Text(
          'Se aplica automáticamente al alcanzar la cantidad mínima',
        ),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AmountField(
                  controller: _wholesalePrice,
                  label: 'Precio de mayoreo',
                  prefix: const Icon(Icons.sell_outlined),
                  onEnter: _save,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _wholesaleMinQuantity,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad mínima',
                    prefixIcon: Icon(Icons.numbers),
                  ),
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _departmentField() {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Departamento',
        prefixIcon: Icon(Icons.folder_outlined),
        filled: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _departmentId,
          isExpanded: true,
          isDense: true,
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Sin departamento'),
            ),
            for (final department in _departments)
              DropdownMenuItem<int?>(
                value: department.id,
                child: Text(department.name, overflow: TextOverflow.ellipsis),
              ),
            const DropdownMenuItem<int?>(
              value: _newDepartmentSentinel,
              child: Text('＋ Crear departamento…'),
            ),
          ],
          onChanged: (value) {
            if (value == _newDepartmentSentinel) {
              unawaited(_createDepartment());
              return;
            }
            setState(() => _departmentId = value);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: AlertDialog(
        title: Text(isEditing ? 'Editar producto' : 'Nuevo producto'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _barcode,
                  autofocus: !isEditing,
                  textInputAction: TextInputAction.done,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Código de barras',
                    hintText: 'Escanea o teclea el código',
                    prefixIcon: Icon(Icons.qr_code_2),
                  ),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _name,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    prefixIcon: Icon(Icons.production_quantity_limits),
                  ),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AmountField(
                        controller: _cost,
                        label: 'Costo',
                        prefix: const Icon(Icons.shopping_cart_outlined),
                        onEnter: _save,
                        onChanged: (_) =>
                            setState(_recomputePriceFromCost),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _profit,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Ganancia sobre costo (%)',
                          prefixIcon: Icon(Icons.trending_up),
                        ),
                        onChanged: (_) =>
                            setState(_recomputePriceFromCost),
                        onSubmitted: (_) => _save(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AmountField(
                  controller: _price,
                  label: 'Precio de venta',
                  prefix: const Icon(Icons.attach_money),
                  onEnter: _save,
                  onChanged: (_) => setState(_recomputeProfitFromPrice),
                ),
                const SizedBox(height: 6),
                _profitHint(theme),
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _usesInventory,
                  onChanged: (value) =>
                      setState(() => _usesInventory = value ?? true),
                  title: const Text('Usa inventario'),
                  subtitle: const Text(
                    'Desmárcalo para servicios (copias, impresiones): '
                    'no descuenta ni valida existencias.',
                  ),
                ),
                if (_usesInventory) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _stock,
                          readOnly: isEditing,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: isEditing
                                ? 'Existencia actual'
                                : 'Existencia inicial',
                            prefixIcon: const Icon(
                              Icons.inventory_2_outlined,
                            ),
                            helperText: isEditing
                                ? 'Ajusta con el botón de la derecha'
                                : 'Cantidad con la que inicia el producto',
                            helperMaxLines: 2,
                          ),
                          onSubmitted: (_) => _save(),
                        ),
                      ),
                      if (isEditing) ...[
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: OutlinedButton.icon(
                            onPressed: _adjustStock,
                            icon: const Icon(Icons.tune, size: 18),
                            label: const Text('Ajustar inventario'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _minStock,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Stock mínimo',
                      prefixIcon: Icon(Icons.production_quantity_limits),
                      helperText: 'Alimenta el filtro "Stock bajo" del catálogo',
                      helperMaxLines: 2,
                    ),
                    onSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 12),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Se vende', style: theme.textTheme.labelLarge),
                ),
                const SizedBox(height: 6),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Por pieza'),
                      icon: Icon(Icons.category_outlined),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('A granel'),
                      icon: Icon(Icons.scale_outlined),
                    ),
                  ],
                  selected: {_sellsByWeight},
                  onSelectionChanged: (selection) =>
                      setState(() => _sellsByWeight = selection.first),
                ),
                const SizedBox(height: 4),
                Text(
                  'A granel permite vender cantidades con decimales.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
                const SizedBox(height: 12),
                _departmentField(),
                const SizedBox(height: 4),
                _wholesaleSection(theme),
                const SizedBox(height: 8),
                _photoSection(context),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Producto activo'),
                  subtitle: const Text('Desactívalo para impedir su venta'),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: _save, child: const Text('Guardar')),
        ],
      ),
    );
  }
}
