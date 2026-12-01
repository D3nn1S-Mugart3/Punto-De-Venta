import 'dart:io';

import 'package:path/path.dart' as p;

import 'app_paths.dart';

/// Registro simple a archivo, dentro de `%APPDATA%\...\logs\`.
///
/// Nunca lanza: si no se puede escribir el registro, la aplicación continúa.
/// El archivo se rota al superar 1 MB y se conservan los últimos 5 archivos.
class AppLogger {
  AppLogger._();
  static final AppLogger instance = AppLogger._();

  static const _fileName = 'app.log';
  static const _maxBytes = 1024 * 1024; // 1 MB por archivo
  static const _maxFiles = 5;

  String? _directoryPath;
  File? _file;

  /// Ruta del archivo de registro activo (se muestra al usuario si algo falla).
  String? get logFilePath => _file?.path;

  /// Carpeta donde se guardan los registros.
  String? get logDirectoryPath => _directoryPath;

  /// Prepara la carpeta y el archivo de registro. No lanza.
  Future<void> init() async {
    try {
      final dir = await AppPaths.logsDir();
      _directoryPath = dir.path;
      final file = File(p.join(dir.path, _fileName));
      _file = file;
      _rotateIfNeeded(file);
      info('— Sesión iniciada —');
    } catch (_) {
      // Sin registro disponible; la aplicación sigue funcionando.
    }
  }

  void info(String message) => _write('INFO', message);

  void warning(String message) => _write('AVISO', message);

  void error(String message, [Object? error, StackTrace? stack]) {
    final buffer = StringBuffer(message);
    if (error != null) buffer.write('\n  $error');
    if (stack != null) buffer.write('\n$stack');
    _write('ERROR', buffer.toString());
  }

  void _write(String level, String message) {
    final file = _file;
    if (file == null) return;
    try {
      file.writeAsStringSync(
        '${DateTime.now().toIso8601String()} [$level] $message\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Ignorado a propósito: el registro no debe tumbar la aplicación.
    }
  }

  /// Rota `app.log` → `app.1.log` → ... → `app.4.log` cuando supera el límite.
  void _rotateIfNeeded(File file) {
    final dir = _directoryPath;
    if (dir == null) return;
    try {
      if (!file.existsSync() || file.lengthSync() < _maxBytes) return;
      for (var i = _maxFiles - 1; i >= 1; i--) {
        final target = File(p.join(dir, 'app.$i.log'));
        if (target.existsSync()) target.deleteSync();
        final source = File(
          p.join(dir, i == 1 ? _fileName : 'app.${i - 1}.log'),
        );
        if (!source.existsSync()) continue;
        source.renameSync(target.path);
      }
    } catch (_) {
      // Si falla la rotación se sigue escribiendo en el archivo actual.
    }
  }
}
