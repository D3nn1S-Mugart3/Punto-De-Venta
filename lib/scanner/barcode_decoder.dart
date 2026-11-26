import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing_lib/common.dart';
import 'package:zxing_lib/zxing.dart';

/// Decodificador de códigos de barras a partir de bytes de una imagen
/// (JPEG/PNG). Usa una portación pura Dart de ZXing, por lo que funciona en
/// escritorio sin librerías nativas.
class BarcodeDecoder {
  static const _possibleFormats = [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.upcE,
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.code93,
    BarcodeFormat.itf,
  ];

  /// Intenta extraer el texto de un código de barras. Devuelve `null` si no
  /// logra decodificarlo.
  static String? decode(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    // Reduce la imagen para acelerar la decodificación manteniendo suficiente
    // detalle para la cámara web.
    final targetWidth = decoded.width > 900 ? 900 : decoded.width;
    final resized = img.copyResize(
      decoded,
      width: targetWidth,
      maintainAspect: true,
      interpolation: img.Interpolation.average,
    );

    final rgb = resized.convert(numChannels: 3);
    final data = rgb.getBytes(order: img.ChannelOrder.rgb);

    final width = rgb.width;
    final height = rgb.height;
    final pixels = Int32List(width * height);
    for (var i = 0, j = 0; i < pixels.length; i++, j += 3) {
      pixels[i] = data[j] << 16 | data[j + 1] << 8 | data[j + 2];
    }

    final source = RGBLuminanceSource(width, height, pixels);
    final bitmap = BinaryBitmap(GlobalHistogramBinarizer(source));
    final reader = MultiFormatReader();

    try {
      final result = reader.decode(
        bitmap,
        const DecodeHint(
          tryHarder: true,
          possibleFormats: _possibleFormats,
        ),
      );
      final text = result.text.trim();
      return text.isEmpty ? null : text;
    } on ReaderException {
      return null;
    }
  }
}