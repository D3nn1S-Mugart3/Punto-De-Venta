import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../models.dart';

/// Error al abrir el cajón de dinero, con un mensaje apto para el usuario.
class CashDrawerException implements Exception {
  CashDrawerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abre físicamente el cajón de dinero ("No venta").
///
/// Soporta dos conexiones, configurables desde Ajustes:
///  - Impresora térmica ESC/POS de Windows (envía el pulso por el spooler).
///  - Puerto serie / adaptador USB-serie (envía el pulso por el puerto COM).
class CashDrawerService {
  const CashDrawerService();

  /// Comando ESC/POS que dispara el pulso del cajón: `ESC p 0 25 250`.
  static const List<int> _openCommand = [0x1B, 0x70, 0x00, 0x19, 0xFA];

  /// Envía el comando de apertura con la configuración indicada.
  ///
  /// Lanza [CashDrawerException] con un mensaje claro cuando no hay un
  /// dispositivo configurado o cuando falla la comunicación.
  Future<void> open(BusinessSettings settings) async {
    if (!Platform.isWindows) {
      throw CashDrawerException(
        'La apertura del cajón solo está disponible en Windows.',
      );
    }
    switch (settings.drawerMethod) {
      case CashDrawerMethod.none:
        throw CashDrawerException(
          'Configura el cajón de dinero en Ajustes → Cajón de dinero.',
        );
      case CashDrawerMethod.printer:
        final printer = settings.drawerPrinterName.trim();
        if (printer.isEmpty) {
          throw CashDrawerException(
            'Indica el nombre de la impresora del cajón en Ajustes.',
          );
        }
        _openViaPrinter(printer);
      case CashDrawerMethod.serial:
        final port = settings.drawerPortName.trim();
        if (port.isEmpty) {
          throw CashDrawerException(
            'Indica el puerto (COM) del cajón en Ajustes.',
          );
        }
        _openViaSerial(port, settings.drawerBaudRate);
    }
  }

  /// Abre el cajón a través del spooler de impresión (datos RAW ESC/POS).
  void _openViaPrinter(String printerName) {
    using((arena) {
      final phPrinter = arena<Pointer<Utf16>>();
      final opened = OpenPrinter(arena.pcwstr(printerName), phPrinter, nullptr);
      final handle = PRINTER_HANDLE(phPrinter.value);
      if (opened.error != ERROR_SUCCESS || !handle.isValid) {
        throw CashDrawerException(
          'No se encontró la impresora "$printerName" '
          '(código ${opened.error}).',
        );
      }
      try {
        final docInfo = arena<DOC_INFO_1>();
        docInfo.ref
          ..pDocName = arena.pwstr('No venta')
          ..pOutputFile = PWSTR(nullptr)
          ..pDatatype = arena.pwstr('RAW');

        if (StartDocPrinter(handle, 1, docInfo) == 0) {
          throw CashDrawerException(
            'La impresora "$printerName" rechazó el trabajo del cajón.',
          );
        }
        if (!StartPagePrinter(handle)) {
          EndDocPrinter(handle);
          throw CashDrawerException(
            'No se pudo preparar la impresora "$printerName".',
          );
        }

        final buffer = _commandBuffer(arena);
        final written = arena<Uint32>();
        final ok = WritePrinter(
          handle,
          buffer,
          _openCommand.length,
          written,
        );
        EndPagePrinter(handle);
        EndDocPrinter(handle);
        if (!ok) {
          throw CashDrawerException(
            'La impresora "$printerName" no aceptó el comando del cajón.',
          );
        }
      } finally {
        ClosePrinter(handle);
      }
    });
  }

  /// Abre el cajón a través de un puerto serie (`\\.\COMx`).
  void _openViaSerial(String portName, int baudRate) {
    final path = portName.startsWith(r'\\.\') ? portName : '\\\\.\\$portName';
    using((arena) {
      final created = CreateFile(
        arena.pcwstr(path),
        GENERIC_READ | GENERIC_WRITE,
        FILE_SHARE_READ | FILE_SHARE_WRITE,
        nullptr,
        OPEN_EXISTING,
        FILE_ATTRIBUTE_NORMAL,
        null,
      );
      final handle = created.value;
      if (created.error != ERROR_SUCCESS || !handle.isValid) {
        throw CashDrawerException(
          'No se pudo abrir el puerto "$portName" (código ${created.error}).',
        );
      }
      try {
        final dcb = arena<DCB>();
        if (GetCommState(handle, dcb).error != ERROR_SUCCESS) {
          throw CashDrawerException(
            'No se pudo leer la configuración del puerto "$portName".',
          );
        }
        dcb.ref
          ..DCBlength = sizeOf<DCB>()
          ..BaudRate = baudRate
          ..ByteSize = 8
          ..Parity = NOPARITY
          ..StopBits = ONESTOPBIT
          ..fBinary = 1
          ..fParity = 0;
        if (SetCommState(handle, dcb).error != ERROR_SUCCESS) {
          throw CashDrawerException(
            'No se pudo configurar el puerto "$portName".',
          );
        }

        final buffer = _commandBuffer(arena);
        final written = arena<Uint32>();
        final wrote = WriteFile(
          handle,
          buffer,
          _openCommand.length,
          written,
          nullptr,
        );
        FlushFileBuffers(handle);
        if (wrote.error != ERROR_SUCCESS) {
          throw CashDrawerException(
            'No se pudo enviar el comando al cajón en "$portName".',
          );
        }
      } finally {
        handle.close();
      }
    });
  }

  Pointer<Uint8> _commandBuffer(Arena arena) {
    final buffer = arena<Uint8>(_openCommand.length);
    for (var i = 0; i < _openCommand.length; i++) {
      buffer[i] = _openCommand[i];
    }
    return buffer;
  }
}
