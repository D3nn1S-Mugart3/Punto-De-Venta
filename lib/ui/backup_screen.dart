import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../core/backup.dart';
import '../core/database.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.onRestored});

  final VoidCallback onRestored;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _working = false;

  BackupService get _backupService =>
      BackupService(database: context.read<AppDatabase>());

  Future<void> _exportBackup() async {
    setState(() => _working = true);
    try {
      final bytes = await _backupService.createBackup();
      if (!mounted) return;

      final now = DateTime.now();
      final stamp =
          '${now.year}${_twoDigits(now.month)}${_twoDigits(now.day)}_'
          '${_twoDigits(now.hour)}${_twoDigits(now.minute)}';
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Guardar respaldo del punto de venta',
        fileName: 'punto_venta_$stamp.zip',
        bytes: bytes,
      );
      if (!mounted || uri == null) return;
      _showMessage('Respaldo guardado en ${uri.toFilePath()}');
    } catch (error) {
      if (mounted) _showMessage('No se pudo crear el respaldo: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restoreBackup() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Seleccionar respaldo del punto de venta',
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (!mounted || files.isEmpty) return;
      final path = files.first.path;
      if (path == null) {
        _showMessage('No se pudo leer el archivo seleccionado.');
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Restaurar respaldo'),
          content: Text(
            'Se reemplazarán los productos, ventas y movimientos de caja '
            'actuales con los datos de "${p.basename(path)}". '
            'Esta acción no se puede deshacer. ¿Continuar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Restaurar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      setState(() => _working = true);
      final bytes = await File(path).readAsBytes();
      await _backupService.restoreBackup(bytes);
      widget.onRestored();
      if (mounted) _showMessage('Respaldo restaurado correctamente.');
    } catch (error) {
      if (mounted) _showMessage('No se pudo restaurar el respaldo: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Respaldo y recuperación')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              Icon(
                LucideIcons.archiveRestore,
                size: 52,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Protege los datos del negocio',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'La copia incluye productos, existencias, ventas, movimientos '
                'de caja y fotos. Guarda el archivo en una memoria externa o '
                'en una ubicación segura fuera de este equipo.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _working ? null : _exportBackup,
                icon: const Icon(LucideIcons.download),
                label: const Text('Exportar respaldo'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _working ? null : _restoreBackup,
                icon: const Icon(LucideIcons.archiveRestore),
                label: const Text('Restaurar desde archivo'),
              ),
              if (_working) ...[
                const SizedBox(height: 20),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
