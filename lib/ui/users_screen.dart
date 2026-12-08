import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../repositories.dart';
import 'app_theme.dart';

/// Gestión de usuarios y empleados: alta, edición e (in)activación.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late Future<List<AppUser>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<UserRepository>().getAll();
  }

  void _reload() {
    setState(() => _future = context.read<UserRepository>().getAll());
  }

  Future<void> _edit([AppUser? user]) async {
    final form = await showDialog<_UserForm>(
      context: context,
      builder: (_) => _UserEditorDialog(user: user),
    );
    if (form == null || !mounted) return;

    final users = context.read<UserRepository>();
    try {
      if (user == null) {
        await users.create(
          fullName: form.fullName,
          username: form.username,
          password: form.password,
          role: form.role,
          active: form.active,
        );
      } else {
        await users.update(
          user.id,
          fullName: form.fullName,
          role: form.role,
          active: form.active,
          password: form.password.isEmpty ? null : form.password,
        );
      }
      if (mounted) _reload();
    } catch (error) {
      if (mounted) _showMessage(_cleanMessage(error));
    }
  }

  Future<void> _toggle(AppUser user, bool active) async {
    try {
      await context.read<UserRepository>().setActive(user.id, active);
      if (mounted) _reload();
    } catch (error) {
      if (mounted) _showMessage(_cleanMessage(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static String _cleanMessage(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('Invalid argument(s): ', '');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios y empleados'),
        actions: [
          IconButton(
            onPressed: _reload,
            icon: const Icon(LucideIcons.rotateCw),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(LucideIcons.userPlus),
        label: const Text('Agregar usuario'),
      ),
      body: FutureBuilder<List<AppUser>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('No se pudieron cargar: ${snapshot.error}'));
          }
          final users = snapshot.data ?? const [];
          if (users.isEmpty) {
            return const Center(child: Text('Aún no hay usuarios registrados.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final user = users[index];
              return _UserTile(
                user: user,
                onEdit: () => _edit(user),
                onToggle: (value) => _toggle(user, value),
              );
            },
          );
        },
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.onEdit,
    required this.onToggle,
  });

  final AppUser user;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = user.active
        ? (user.isAdmin ? theme.colorScheme.primary : AppColors.muted)
        : theme.colorScheme.outline;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
            user.isAdmin ? LucideIcons.shieldCheck : LucideIcons.user,
            color: color,
          ),
        ),
        title: Text(
          user.fullName.isEmpty ? user.username : user.fullName,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: user.active ? AppColors.text : theme.colorScheme.outline,
          ),
        ),
        subtitle: Text('@${user.username} · ${user.role.label}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: user.active,
              onChanged: onToggle,
            ),
            IconButton(
              onPressed: onEdit,
              icon: const Icon(LucideIcons.pencil),
              tooltip: 'Editar',
            ),
          ],
        ),
      ),
    );
  }
}

class _UserForm {
  const _UserForm({
    required this.fullName,
    required this.username,
    required this.password,
    required this.role,
    required this.active,
  });

  final String fullName;
  final String username;
  final String password;
  final UserRole role;
  final bool active;
}

class _UserEditorDialog extends StatefulWidget {
  const _UserEditorDialog({this.user});

  /// Usuario a editar; `null` para crear uno nuevo.
  final AppUser? user;

  @override
  State<_UserEditorDialog> createState() => _UserEditorDialogState();
}

class _UserEditorDialogState extends State<_UserEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _username;
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();

  late UserRole _role;
  late bool _active;
  String? _error;

  bool get _isNew => widget.user == null;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _name = TextEditingController(text: user?.fullName ?? '');
    _username = TextEditingController(text: user?.username ?? '');
    _role = user?.role ?? UserRole.empleado;
    _active = user?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _passwordConfirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'El nombre es obligatorio.');
      return;
    }
    if (_isNew && _username.text.trim().isEmpty) {
      setState(() => _error = 'El usuario es obligatorio.');
      return;
    }
    if (_isNew && _password.text.isEmpty) {
      setState(() => _error = 'La contraseña es obligatoria.');
      return;
    }
    if (_password.text.isNotEmpty && _password.text != _passwordConfirm.text) {
      setState(() => _error = 'Las contraseñas no coinciden.');
      return;
    }
    Navigator.pop(
      context,
      _UserForm(
        fullName: _name.text.trim(),
        username: _username.text.trim(),
        password: _password.text,
        role: _role,
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(_isNew ? 'Nuevo usuario' : 'Editar usuario'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nombre *',
                prefixIcon: Icon(LucideIcons.userRound),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _username,
              enabled: _isNew,
              decoration: InputDecoration(
                labelText: 'Usuario *',
                prefixIcon: const Icon(LucideIcons.atSign),
                helperText: _isNew ? null : 'El usuario no se puede cambiar.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: _isNew ? 'Contraseña *' : 'Nueva contraseña',
                prefixIcon: const Icon(LucideIcons.lock),
                helperText: _isNew
                    ? null
                    : 'Déjala vacía para conservar la actual.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordConfirm,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirmar contraseña',
                prefixIcon: Icon(LucideIcons.lock),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'Rol',
                prefixIcon: Icon(LucideIcons.idCard),
              ),
              items: [
                for (final role in UserRole.values)
                  DropdownMenuItem(value: role, child: Text(role.label)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _role = value);
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: _active,
              onChanged: (value) => setState(() => _active = value),
              contentPadding: EdgeInsets.zero,
              title: const Text('Activo'),
              subtitle: const Text('Puede iniciar turno en el sistema.'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_isNew ? 'Crear' : 'Guardar'),
        ),
      ],
    );
  }
}
