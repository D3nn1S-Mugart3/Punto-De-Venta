import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../hardware/cash_drawer_service.dart';
import '../models.dart';
import '../repositories.dart';
import '../state/business_settings_controller.dart';
import 'app_theme.dart';
import 'users_screen.dart';

class _CurrencyOption {
  const _CurrencyOption({
    required this.code,
    required this.symbol,
    required this.locale,
    required this.label,
    this.decimalDigits = 2,
  });

  final String code;
  final String symbol;
  final String locale;
  final String label;
  final int decimalDigits;
}

const _currencies = [
  _CurrencyOption(
    code: 'MXN',
    symbol: r'$',
    locale: 'es_MX',
    label: 'Peso mexicano (MXN)',
  ),
  _CurrencyOption(
    code: 'USD',
    symbol: r'US$',
    locale: 'en_US',
    label: 'Dólar estadounidense (USD)',
  ),
  _CurrencyOption(
    code: 'EUR',
    symbol: '€',
    locale: 'es_ES',
    label: 'Euro (EUR)',
  ),
  _CurrencyOption(
    code: 'COP',
    symbol: r'$',
    locale: 'es_CO',
    label: 'Peso colombiano (COP)',
  ),
  _CurrencyOption(
    code: 'ARS',
    symbol: r'$',
    locale: 'es_AR',
    label: 'Peso argentino (ARS)',
  ),
  _CurrencyOption(
    code: 'CLP',
    symbol: r'$',
    locale: 'es_CL',
    label: 'Peso chileno (CLP)',
    decimalDigits: 0,
  ),
];

class BusinessSettingsScreen extends StatefulWidget {
  const BusinessSettingsScreen({super.key});

  @override
  State<BusinessSettingsScreen> createState() => _BusinessSettingsScreenState();
}

class _BusinessSettingsScreenState extends State<BusinessSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _businessType = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _taxId = TextEditingController();
  final _footer = TextEditingController();
  final _taxRate = TextEditingController();
  final _drawerPrinterName = TextEditingController();
  final _drawerPortName = TextEditingController();

  _CurrencyOption _currency = _currencies.first;
  TaxMode _taxMode = TaxMode.included;
  bool _autoOpenRegister = false;
  bool _strictStockBlocking = false;
  CashDrawerMethod _drawerMethod = CashDrawerMethod.none;
  int _drawerBaudRate = 9600;
  bool _testingDrawer = false;
  List<DrawerEvent> _drawerEvents = const [];
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final controller = context.read<BusinessSettingsController>();
    if (controller.loading) return;
    final settings = controller.settings;
    _name.text = settings.businessName;
    _businessType.text = settings.businessType;
    _address.text = settings.address;
    _phone.text = settings.phone;
    _email.text = settings.email;
    _taxId.text = settings.taxId;
    _footer.text = settings.ticketFooter;
    _taxRate.text = (settings.taxRateBasisPoints / 100).toStringAsFixed(2);
    _taxMode = settings.taxMode;
    _autoOpenRegister = settings.autoOpenRegister;
    _strictStockBlocking = settings.strictStockBlocking;
    _drawerMethod = settings.drawerMethod;
    _drawerPrinterName.text = settings.drawerPrinterName;
    _drawerPortName.text = settings.drawerPortName;
    _drawerBaudRate = settings.drawerBaudRate;
    _currency = _currencies.firstWhere(
      (currency) => currency.code == settings.currencyCode,
      orElse: () => _currencies.first,
    );
    _initialized = true;
    unawaited(_loadDrawerEvents());
  }

  @override
  void dispose() {
    _name.dispose();
    _businessType.dispose();
    _address.dispose();
    _phone.dispose();
    _email.dispose();
    _taxId.dispose();
    _footer.dispose();
    _taxRate.dispose();
    _drawerPrinterName.dispose();
    _drawerPortName.dispose();
    super.dispose();
  }

  Future<void> _loadDrawerEvents() async {
    try {
      final events = await context.read<CashDrawerRepository>().recent(
        limit: 6,
      );
      if (mounted) setState(() => _drawerEvents = events);
    } catch (_) {
      // La auditoría es informativa; si falla no se interrumpe la pantalla.
    }
  }

  /// Prueba la apertura del cajón con los valores actuales del formulario.
  Future<void> _testDrawer() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _testingDrawer = true);
    try {
      await context.read<CashDrawerService>().open(_previewSettings());
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Se envió la orden de apertura al cajón.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadDrawerEvents();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el cajón: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _testingDrawer = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final taxRate = pesitosToCents(_taxRate.text);
    if (taxRate == null || taxRate > 10000) {
      setState(() => _error = 'La tasa debe estar entre 0% y 100%.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<BusinessSettingsController>().save(
        BusinessSettings(
          businessName: _name.text.trim(),
          businessType: _businessType.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          taxId: _taxId.text.trim(),
          ticketFooter: _footer.text.trim(),
          currencyCode: _currency.code,
          currencySymbol: _currency.symbol,
          locale: _currency.locale,
          decimalDigits: _currency.decimalDigits,
          taxRateBasisPoints: taxRate,
          taxMode: _taxMode,
          isConfigured: true,
          autoOpenRegister: _autoOpenRegister,
          strictStockBlocking: _strictStockBlocking,
          drawerMethod: _drawerMethod,
          drawerPrinterName: _drawerPrinterName.text.trim(),
          drawerPortName: _drawerPortName.text.trim(),
          drawerBaudRate: _drawerBaudRate,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuración guardada.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'No se pudo guardar: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  BusinessSettings _previewSettings() {
    final taxRate = pesitosToCents(_taxRate.text) ?? 0;
    return BusinessSettings(
      businessName: _name.text.trim().isEmpty
          ? 'Nombre del comercio'
          : _name.text.trim(),
      businessType: _businessType.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      taxId: _taxId.text.trim(),
      ticketFooter: _footer.text.trim(),
      currencyCode: _currency.code,
      currencySymbol: _currency.symbol,
      locale: _currency.locale,
      decimalDigits: _currency.decimalDigits,
      taxRateBasisPoints: taxRate,
      taxMode: _taxMode,
      autoOpenRegister: _autoOpenRegister,
      strictStockBlocking: _strictStockBlocking,
      drawerMethod: _drawerMethod,
      drawerPrinterName: _drawerPrinterName.text.trim(),
      drawerPortName: _drawerPortName.text.trim(),
      drawerBaudRate: _drawerBaudRate,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<BusinessSettingsController>();
    final theme = Theme.of(context);

    if (controller.loading && !_initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final preview = _previewSettings();
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración del comercio')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Datos del comercio',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _name,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Nombre del comercio *',
                        prefixIcon: Icon(LucideIcons.store),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'El nombre es obligatorio.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _businessType,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Giro o tipo de negocio',
                        hintText: 'Abarrotes, papelería, farmacia…',
                        prefixIcon: Icon(LucideIcons.shapes),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _address,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Dirección',
                        prefixIcon: Icon(LucideIcons.mapPin),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 360,
                          child: TextFormField(
                            controller: _phone,
                            onChanged: (_) => setState(() {}),
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Teléfono',
                              prefixIcon: Icon(LucideIcons.phone),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 420,
                          child: TextFormField(
                            controller: _email,
                            onChanged: (_) => setState(() {}),
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Correo',
                              prefixIcon: Icon(LucideIcons.mail),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 360,
                          child: TextFormField(
                            controller: _taxId,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Identificación fiscal',
                              prefixIcon: Icon(LucideIcons.idCard),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'Moneda e impuesto',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<_CurrencyOption>(
                      initialValue: _currency,
                      decoration: const InputDecoration(
                        labelText: 'Moneda',
                        prefixIcon: Icon(LucideIcons.arrowLeftRight),
                      ),
                      items: [
                        for (final option in _currencies)
                          DropdownMenuItem(
                            value: option,
                            child: Text(option.label),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _currency = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 220,
                          child: TextFormField(
                            controller: _taxRate,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Tasa de impuesto (%)',
                              hintText: '0 para no aplicar impuesto',
                              prefixIcon: Icon(LucideIcons.percent),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        SegmentedButton<TaxMode>(
                          segments: const [
                            ButtonSegment(
                              value: TaxMode.included,
                              label: Text('Incluido en precio'),
                            ),
                            ButtonSegment(
                              value: TaxMode.added,
                              label: Text('Sumar al cobrar'),
                            ),
                          ],
                          selected: {_taxMode},
                          onSelectionChanged: (selection) =>
                              setState(() => _taxMode = selection.first),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'La tasa se aplica a ventas nuevas. Verifica la tasa y el tratamiento fiscal que corresponden a tu negocio.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text('Caja', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      value: _autoOpenRegister,
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _autoOpenRegister = value),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Abrir caja automáticamente al cobrar'),
                      subtitle: const Text(
                        'Si no hay un turno abierto, la caja se abre sola '
                        '(con saldo en cero) al cobrar. Desactívalo para abrir '
                        'la caja manualmente desde la sección Caja.',
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text('Inventario', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      value: _strictStockBlocking,
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _strictStockBlocking = value),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bloqueo estricto de existencias'),
                      subtitle: const Text(
                        'Si está activado, la venta no permite vender más '
                        'piezas que la existencia disponible. Desactivado (por '
                        'defecto), solo se advierte al cajero y la existencia '
                        'puede quedar en negativo.',
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text('Cajón de dinero', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      'Permite abrir el cajón físico para dar cambio sin '
                      'registrar una venta ("No venta"). Solo los '
                      'administradores pueden abrirlo desde la pantalla Venta.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<CashDrawerMethod>(
                      initialValue: _drawerMethod,
                      decoration: const InputDecoration(
                        labelText: 'Conexión del cajón',
                        prefixIcon: Icon(LucideIcons.shoppingCart),
                      ),
                      items: [
                        for (final method in CashDrawerMethod.values)
                          DropdownMenuItem(
                            value: method,
                            child: Text(method.label),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _drawerMethod = value);
                        }
                      },
                    ),
                    if (_drawerMethod == CashDrawerMethod.printer) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _drawerPrinterName,
                        decoration: const InputDecoration(
                          labelText: 'Nombre de la impresora',
                          hintText: 'Ej.: POS-80C (tal como aparece en Windows)',
                          prefixIcon: Icon(LucideIcons.printer),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    if (_drawerMethod == CashDrawerMethod.serial) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 220,
                            child: TextFormField(
                              controller: _drawerPortName,
                              decoration: const InputDecoration(
                                labelText: 'Puerto (COM)',
                                hintText: 'COM3',
                                prefixIcon: Icon(LucideIcons.plug),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: DropdownButtonFormField<int>(
                              initialValue: _drawerBaudRate,
                              decoration: const InputDecoration(
                                labelText: 'Velocidad (baudios)',
                                prefixIcon: Icon(LucideIcons.gauge),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 9600,
                                  child: Text('9600'),
                                ),
                                DropdownMenuItem(
                                  value: 19200,
                                  child: Text('19200'),
                                ),
                                DropdownMenuItem(
                                  value: 38400,
                                  child: Text('38400'),
                                ),
                                DropdownMenuItem(
                                  value: 115200,
                                  child: Text('115200'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _drawerBaudRate = value);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_drawerMethod != CashDrawerMethod.none) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _testingDrawer ? null : _testDrawer,
                          icon: _testingDrawer
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(LucideIcons.circlePlay),
                          label: const Text('Probar apertura'),
                        ),
                      ),
                    ],
                    if (_drawerEvents.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Últimas aperturas',
                        style: theme.textTheme.titleSmall,
                      ),
                      for (final event in _drawerEvents)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            event.success
                                ? LucideIcons.circleCheck
                                : LucideIcons.circleAlert,
                            color: event.success
                                ? AppColors.success
                                : theme.colorScheme.error,
                          ),
                          title: Text(
                            '${event.username.isEmpty ? '—' : event.username}'
                            ' · ${DateFormat('dd/MM/yyyy HH:mm').format(event.createdAt)}',
                          ),
                          subtitle: Text(
                            event.success
                                ? event.method.label
                                : (event.detail ?? event.method.label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    const SizedBox(height: 28),
                    Text('Ticket', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _footer,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Mensaje al pie',
                        prefixIcon: Icon(LucideIcons.receiptText),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    _TicketPreview(settings: preview),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(LucideIcons.save),
                        label: Text(
                          _saving ? 'Guardando…' : 'Guardar configuración',
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'Usuarios y empleados',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Administra quién puede iniciar turno. Asigna el rol de '
                      'administrador o empleado, y activa o desactiva cuentas.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const UsersScreen(),
                          ),
                        ),
                        icon: const Icon(LucideIcons.userCog),
                        label: const Text('Gestionar usuarios'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketPreview extends StatelessWidget {
  const _TicketPreview({required this.settings});

  final BusinessSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const sampleSubtotal = 10000;
    final taxCents = settings.taxMode == TaxMode.included
        ? (sampleSubtotal *
                  settings.taxRateBasisPoints /
                  (10000 + settings.taxRateBasisPoints))
              .round()
        : (sampleSubtotal * settings.taxRateBasisPoints / 10000).round();
    final totalCents = settings.taxMode == TaxMode.included
        ? sampleSubtotal
        : sampleSubtotal + taxCents;

    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppRadii.panel),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            settings.businessName,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          for (final line in [
            settings.address,
            settings.phone,
            settings.email,
            settings.taxId,
          ])
            if (line.trim().isNotEmpty)
              Text(
                line,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
          const Divider(height: 20),
          Text('Producto de ejemplo', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          if (settings.taxRateBasisPoints > 0) ...[
            _previewRow(
              settings.taxMode == TaxMode.included ? 'Subtotal' : 'Subtotal',
              formatCents(
                settings.taxMode == TaxMode.included
                    ? sampleSubtotal - taxCents
                    : sampleSubtotal,
                settings: settings,
              ),
            ),
            _previewRow(
              'Impuesto (${settings.taxRatePercent}%)',
              formatCents(taxCents, settings: settings),
            ),
          ],
          _previewRow(
            'TOTAL',
            formatCents(totalCents, settings: settings),
            bold: true,
          ),
          if (settings.ticketFooter.trim().isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              settings.ticketFooter,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _previewRow(String label, String value, {bool bold = false}) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(fontWeight: bold ? FontWeight.w700 : null),
        ),
      ),
      Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null)),
    ],
  );
}
