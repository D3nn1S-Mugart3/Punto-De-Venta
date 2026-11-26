import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../models.dart';
import '../state/business_settings_controller.dart';
import 'app_theme.dart';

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
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _taxId = TextEditingController();
  final _footer = TextEditingController();
  final _taxRate = TextEditingController();

  _CurrencyOption _currency = _currencies.first;
  TaxMode _taxMode = TaxMode.included;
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
    _address.text = settings.address;
    _phone.text = settings.phone;
    _email.text = settings.email;
    _taxId.text = settings.taxId;
    _footer.text = settings.ticketFooter;
    _taxRate.text = (settings.taxRateBasisPoints / 100).toStringAsFixed(2);
    _taxMode = settings.taxMode;
    _currency = _currencies.firstWhere(
      (currency) => currency.code == settings.currencyCode,
      orElse: () => _currencies.first,
    );
    _initialized = true;
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _email.dispose();
    _taxId.dispose();
    _footer.dispose();
    _taxRate.dispose();
    super.dispose();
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
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'El nombre es obligatorio.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _address,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Dirección',
                        prefixIcon: Icon(Icons.location_on_outlined),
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
                              prefixIcon: Icon(Icons.phone_outlined),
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
                              prefixIcon: Icon(Icons.email_outlined),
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
                              prefixIcon: Icon(Icons.badge_outlined),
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
                        prefixIcon: Icon(Icons.currency_exchange),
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
                              prefixIcon: Icon(Icons.percent),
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
                    Text('Ticket', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _footer,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Mensaje al pie',
                        prefixIcon: Icon(Icons.receipt_long_outlined),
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
                        icon: const Icon(Icons.save_outlined),
                        label: Text(
                          _saving ? 'Guardando…' : 'Guardar configuración',
                        ),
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
