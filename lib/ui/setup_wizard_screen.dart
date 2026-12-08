import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../repositories.dart';
import '../state/business_settings_controller.dart';
import 'app_theme.dart';

/// Asistente de primera ejecución: registra los datos del negocio y la cuenta
/// del administrador. Al terminar, la configuración queda marcada como
/// completada y la aplicación continúa con el inicio de sesión habitual.
class SetupWizardScreen extends StatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  State<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends State<SetupWizardScreen> {
  final _businessName = TextEditingController();
  final _businessType = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _taxId = TextEditingController();
  final _adminName = TextEditingController(text: 'Administrador');
  final _adminUser = TextEditingController(text: 'admin');
  final _adminPassword = TextEditingController();
  final _adminPasswordConfirm = TextEditingController();

  int _step = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _businessName.dispose();
    _businessType.dispose();
    _address.dispose();
    _phone.dispose();
    _taxId.dispose();
    _adminName.dispose();
    _adminUser.dispose();
    _adminPassword.dispose();
    _adminPasswordConfirm.dispose();
    super.dispose();
  }

  void _next() {
    if (_businessName.text.trim().isEmpty) {
      setState(() => _error = 'Escribe el nombre del comercio.');
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  Future<void> _finish() async {
    if (_adminName.text.trim().isEmpty) {
      setState(() => _error = 'Escribe el nombre del administrador.');
      return;
    }
    if (_adminUser.text.trim().isEmpty) {
      setState(() => _error = 'Escribe el usuario del administrador.');
      return;
    }
    if (_adminPassword.text.isEmpty) {
      setState(() => _error = 'Escribe una contraseña para el administrador.');
      return;
    }
    if (_adminPassword.text != _adminPasswordConfirm.text) {
      setState(() => _error = 'Las contraseñas no coinciden.');
      return;
    }

    final settingsController = context.read<BusinessSettingsController>();
    final users = context.read<UserRepository>();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await settingsController.save(
        BusinessSettings(
          businessName: _businessName.text.trim(),
          businessType: _businessType.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          taxId: _taxId.text.trim(),
          isConfigured: true,
        ),
      );

      final username = _adminUser.text.trim();
      final existing = await users.byUsername(username);
      if (existing != null) {
        await users.update(
          existing.id,
          fullName: _adminName.text.trim(),
          role: UserRole.admin,
          active: true,
          password: _adminPassword.text,
        );
      } else {
        await users.create(
          fullName: _adminName.text.trim(),
          username: username,
          password: _adminPassword.text,
          role: UserRole.admin,
        );
      }
      // `settingsController` notifica al guardar; la app continúa con el login.
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanMessage(error);
      });
    }
  }

  static String _cleanMessage(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('Invalid argument(s): ', '');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(theme),
                    const SizedBox(height: 20),
                    if (_step == 0) _businessStep(theme) else _adminStep(theme),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _actions(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          LucideIcons.store,
          size: 36,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          'Configura tu negocio',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Antes de empezar, registra los datos del comercio y la cuenta de '
          'administrador.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Paso ${_step + 1} de 2 · '
          '${_step == 0 ? 'Datos del negocio' : 'Cuenta de administrador'}',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _businessStep(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _businessName,
          autofocus: true,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Nombre del comercio *',
            prefixIcon: Icon(LucideIcons.store),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _businessType,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Giro o tipo de negocio',
            hintText: 'Abarrotes, papelería, farmacia…',
            prefixIcon: Icon(LucideIcons.shapes),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _address,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Dirección',
            prefixIcon: Icon(LucideIcons.mapPin),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Teléfono',
            prefixIcon: Icon(LucideIcons.phone),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _taxId,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'RFC / identificación fiscal',
            prefixIcon: Icon(LucideIcons.idCard),
          ),
        ),
      ],
    );
  }

  Widget _adminStep(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _adminName,
          autofocus: true,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Nombre del administrador *',
            prefixIcon: Icon(LucideIcons.userRound),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminUser,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Usuario *',
            prefixIcon: Icon(LucideIcons.atSign),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminPassword,
          enabled: !_busy,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Contraseña *',
            prefixIcon: Icon(LucideIcons.lock),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminPasswordConfirm,
          enabled: !_busy,
          obscureText: true,
          onSubmitted: (_) => _finish(),
          decoration: const InputDecoration(
            labelText: 'Confirmar contraseña *',
            prefixIcon: Icon(LucideIcons.lock),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.info,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Esta cuenta servirá para entrar y administrar el sistema. '
                  'Puedes cambiarla después desde Ajustes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actions() {
    return Row(
      children: [
        if (_step == 1) ...[
          OutlinedButton.icon(
            onPressed: _busy ? null : () => setState(() => _step = 0),
            icon: const Icon(LucideIcons.arrowLeft),
            label: const Text('Atrás'),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : (_step == 0 ? _next : _finish),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(_step == 0 ? LucideIcons.arrowRight : LucideIcons.check),
            label: Text(_step == 0 ? 'Siguiente' : 'Guardar y continuar'),
          ),
        ),
      ],
    );
  }
}
