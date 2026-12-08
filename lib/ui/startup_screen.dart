import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../repositories.dart';
import '../state/business_settings_controller.dart';
import '../state/cash_controller.dart';
import '../state/session_controller.dart';
import 'app_theme.dart';
import 'home_shell.dart';
import 'setup_wizard_screen.dart';
import 'widgets.dart';

/// Decide si la aplicación muestra el arranque de turno o el sistema.
class AppEntry extends StatefulWidget {
  const AppEntry({super.key});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  bool _started = false;

  @override
  Widget build(BuildContext context) {
    if (_started) return const HomeShell();

    final settings = context.watch<BusinessSettingsController>();
    if (settings.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Primera ejecución: se pide configurar el negocio antes de iniciar sesión.
    if (!settings.isConfigured) return const SetupWizardScreen();

    return StartupScreen(onStarted: () => setState(() => _started = true));
  }
}

/// Arranque del turno: valida el usuario y pide el efectivo inicial de caja.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, required this.onStarted});

  final VoidCallback onStarted;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

enum _StartupStep { credentials, opening }

class _StartupScreenState extends State<StartupScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _amountController = TextEditingController();

  _StartupStep _step = _StartupStep.credentials;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _access() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Ingresa tu usuario y contraseña.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final user = await context.read<UserRepository>().authenticate(
      username,
      password,
    );
    if (!mounted) return;

    if (user == null) {
      setState(() {
        _busy = false;
        _error = 'Usuario o contraseña incorrectos.';
      });
      return;
    }

    // Se guarda el usuario activo para aplicar permisos (p. ej. abrir cajón).
    context.read<SessionController>().signIn(user);

    // Si ya existe un turno abierto no se pide el fondo inicial.
    final cash = context.read<CashController>();
    try {
      await cash.refresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'No se pudo leer el estado de caja. Intenta de nuevo.';
      });
      return;
    }
    if (!mounted) return;

    if (cash.activeSession != null) {
      widget.onStarted();
      return;
    }

    setState(() {
      _busy = false;
      _step = _StartupStep.opening;
    });
  }

  Future<void> _startShift() async {
    final cents = pesitosToCents(_amountController.text);
    if (cents == null) {
      setState(() => _error = 'Ingresa un monto válido.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await context.read<CashController>().openRegister(cents);
      if (!mounted) return;
      widget.onStarted();
    } catch (exception) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = exception.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  void _exit() => exit(0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: _step == _StartupStep.credentials
                    ? _credentialsForm(theme)
                    : _openingForm(theme),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _credentialsForm(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          theme,
          icon: LucideIcons.store,
          title: 'Comenzar nuevo turno',
          subtitle: 'Por favor, ingresa tu usuario para continuar.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _usernameController,
          autofocus: true,
          enabled: !_busy,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Usuario',
            prefixIcon: Icon(LucideIcons.userRound),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          enabled: !_busy,
          obscureText: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _access(),
          decoration: const InputDecoration(
            labelText: 'Contraseña',
            prefixIcon: Icon(LucideIcons.lock),
          ),
        ),
        _errorText(theme),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _access,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.logIn),
                label: const Text('Acceder'),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _exit,
              icon: const Icon(LucideIcons.logOut),
              label: const Text('Salir'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _firstTimeHint(theme),
      ],
    );
  }

  Widget _openingForm(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          theme,
          icon: LucideIcons.shoppingCart,
          title: '¿Efectivo inicial en Caja?',
          subtitle: 'Ingresa el monto con el que comienza el turno de caja.',
        ),
        const SizedBox(height: 24),
        AmountField(
          controller: _amountController,
          autofocus: true,
          label: 'Efectivo inicial',
          hint: '0.00',
          prefix: const Icon(LucideIcons.dollarSign),
          onEnter: _startShift,
        ),
        _errorText(theme),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _busy ? null : _startShift,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.play),
          label: const Text('Comenzar turno'),
        ),
      ],
    );
  }

  Widget _header(
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 36, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }

  Widget _errorText(ThemeData theme) {
    if (_error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        _error!,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
    );
  }

  Widget _firstTimeHint(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.info, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Si entras por primera vez, usa el usuario «admin» '
              'y la clave «12345».',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
