import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Captura códigos de barras provenientes de un escáner USB tipo "teclado".
///
/// El escáner se comporta como un teclado: escribe los dígitos del código y
/// finaliza con la tecla Enter. Este servicio escucha las teclas a nivel
/// global (HardwareKeyboard) y entrega el código completo cuando llega Enter.
///
/// Para no interferir con la escritura manual, ignora la captura cuando un
/// campo de texto tiene el foco (ahí se usa el evento `onSubmitted`).
class UsbScanService {
  /// Instancia única usada por la aplicación.
  static final UsbScanService instance = UsbScanService();

  UsbScanService();

  final StringBuffer _buffer = StringBuffer();
  DateTime _firstCharTime = DateTime.now();
  bool _attached = false;

  /// Se invoca con cada código de barras detectado. Quien lo consume decide
  /// qué hacer; solo debe haber un consumidor activo a la vez.
  ValueChanged<String>? onBarcode;

  void attach() {
    if (_attached) return;
    _attached = true;
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  void detach() {
    if (!_attached) return;
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _attached = false;
    _buffer.clear();
  }

  bool get isAttached => _attached;

  static bool _textEditingInFocus() {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null) return false;
    // El nodo con foco de un TextField es un `Focus` interno de EditableText,
    // así que hay que comprobar también sus ancestros.
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Devuelve `true` cuando la tecla fue consumida por el escáner.
  bool _handleKey(KeyEvent event) {
    // Sin un consumidor activo (p. ej. fuera de la pestaña Venta) el servicio
    // no debe tocar ninguna tecla: se deja que todo fluya a los campos de texto.
    if (onBarcode == null) return false;
    if (event is! KeyDownEvent) return false;
    if (_textEditingInFocus()) return false;

    final hardware = HardwareKeyboard.instance;
    if (hardware.isControlPressed ||
        hardware.isAltPressed ||
        hardware.isMetaPressed) {
      return false;
    }

    final logical = event.logicalKey;

    if (logical == LogicalKeyboardKey.enter ||
        logical == LogicalKeyboardKey.numpadEnter) {
      final code = _buffer.toString().trim();
      _buffer.clear();
      if (code.isNotEmpty) {
        onBarcode?.call(code);
      }
      return true;
    }

    if (logical == LogicalKeyboardKey.backspace) {
      final current = _buffer.toString();
      if (current.isNotEmpty) {
        _buffer.write(current.substring(0, current.length - 1));
      }
      return true;
    }

    final character = event.character;
    if (character == null || character.isEmpty) {
      return false;
    }

    // Si hubo una pausa larga entre caracteres, descarta lo acumulado:
    // es una persona tecleando suelta, no un escaneo continuo.
    final now = DateTime.now();
    if (_buffer.isNotEmpty &&
        now.difference(_firstCharTime).inMilliseconds > 700) {
      _buffer.clear();
    }
    _firstCharTime = now;
    _buffer.write(character);
    return true;
  }
}