import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return products.where((product) {
    final matchesQuery =
        normalizedQuery.isEmpty ||
        product.name.toLowerCase().contains(normalizedQuery) ||
        product.barcode.toLowerCase().contains(normalizedQuery);
    final matchesStock = switch (stockFilter) {
      null => true,
      ProductStockFilter.outOfStock =>
        product.stockStatus == StockStatus.outOfStock,
      ProductStockFilter.low => product.stockStatus == StockStatus.low,
      ProductStockFilter.sufficient =>
        product.stockStatus == StockStatus.available,
    };
    return matchesQuery && matchesStock;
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
  List<Product> _products = [];
  List<Product> _allProducts = [];
  String _query = '';
  ProductStockFilter? _stockFilter;
  ProductCatalogView _catalogView = ProductCatalogView.list;
  bool _loading = true;
  int _reloadGeneration = 0;

  /// Clave en la tabla `meta` donde se recuerda la vista del catálogo.
  static const _catalogViewKey = 'products_catalog_view';

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _database.dataChanges.addListener(_onDataChanged);
    unawaited(_loadCatalogView());
    _reload();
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

  void _onDataChanged() => unawaited(_reload());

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos'),
        actions: [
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
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              autofocus: true,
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
    final outOfStockCount = _allProducts
        .where((product) => product.stockStatus == StockStatus.outOfStock)
        .length;
    final lowCount = _allProducts
        .where((product) => product.stockStatus == StockStatus.low)
        .length;
    final sufficientCount = _allProducts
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
      onSelected: (value) => setState(() {
        _stockFilter = value ? filter : null;
        _products = filterProducts(
          _allProducts,
          query: _query,
          stockFilter: _stockFilter,
        );
      }),
    );
  }

  Widget _productTile(ThemeData theme, Product product) {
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
    final (color, label, icon) = switch (product.stockStatus) {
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

  /// Miniatura del producto; un ícono genérico si no tiene foto.
  Widget _productThumb(String? imagePath, {double size = 44}) {
    if (imagePath == null || imagePath.isEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.inventory_2_outlined),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.image),
      child: Image.file(
        File(imagePath),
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
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late bool _active;
  String? _imagePath;
  String? _imageSourcePath;
  String? _error;

  bool get isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _barcode = TextEditingController(text: p?.barcode ?? '');
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(
      text: p == null ? '' : (p.priceCents / 100).toStringAsFixed(2),
    );
    _stock = TextEditingController(text: p == null ? '0' : '${p.stock}');
    _active = p?.active ?? true;
    _imagePath = p?.imagePath;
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
        if (_imagePath != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.control),
            child: Image.file(
              File(_imagePath!),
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
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final barcode = _barcode.text.trim();
    final name = _name.text.trim();
    final priceCents = pesitosToCents(_price.text);
    final stock = int.tryParse(_stock.text.trim()) ?? 0;

    setState(() => _error = null);
    if (barcode.isEmpty) {
      setState(() => _error = 'El código de barras es obligatorio.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _error = 'El nombre es obligatorio.');
      return;
    }
    if (priceCents == null || priceCents < 0) {
      setState(() => _error = 'Precio no válido.');
      return;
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
      stock: stock < 0 ? 0 : stock,
      active: _active,
      imagePath: imagePath,
      createdAt: widget.initial?.createdAt ?? DateTime.now(),
    );
    Navigator.pop(context, product);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(isEditing ? 'Editar producto' : 'Nuevo producto'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _barcode,
              autofocus: true,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                labelText: 'Código de barras',
                hintText: 'Escanea o teclea el código',
                prefixIcon: Icon(Icons.qr_code_2),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                prefixIcon: Icon(Icons.production_quantity_limits),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AmountField(
                    controller: _price,
                    label: 'Precio',
                    prefix: const Icon(Icons.attach_money),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _stock,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Existencia inicial / solo lectura',
                      prefixIcon: Icon(Icons.inventory_2_outlined),
                      helperText:
                          'Los cambios posteriores se registran en Inventario',
                    ),
                    readOnly: isEditing,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}
