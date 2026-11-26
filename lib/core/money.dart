import 'package:intl/intl.dart';

import '../models.dart';

abstract final class MoneyFormatSettings {
  static String locale = 'es_MX';
  static String symbol = r'$';
  static int decimalDigits = 2;

  static void configure(BusinessSettings settings) {
    locale = settings.locale;
    symbol = settings.currencySymbol;
    decimalDigits = settings.decimalDigits;
  }
}

/// Formatea una cantidad en centavos como moneda, p. ej. `$1,234.56`.
String formatCents(int cents, {BusinessSettings? settings}) {
  final fmt = NumberFormat.currency(
    locale: settings?.locale ?? MoneyFormatSettings.locale,
    symbol: settings?.currencySymbol ?? MoneyFormatSettings.symbol,
    decimalDigits: settings?.decimalDigits ?? MoneyFormatSettings.decimalDigits,
  );
  return fmt.format(cents / 100);
}

/// Convierte un monto en pesos (ingresado como texto) a centavos.
///
/// Acepta formatos como "12.50", "12,50", "$1,234.56" o "1234".
/// Devuelve `null` si el texto no es un monto válido.
int? pesitosToCents(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'[\s$€MXN]'), '');
  if (text.isEmpty) return null;

  var hasDot = text.contains('.');
  var hasComma = text.contains(',');

  if (hasDot && hasComma) {
    // La más próxima al final es el separador decimal.
    final dotPos = text.lastIndexOf('.');
    final commaPos = text.lastIndexOf(',');
    if (dotPos > commaPos) {
      text = text.replaceAll(',', '');
    } else {
      text = text.replaceAll('.', '');
      text = text.replaceAll(',', '.');
    }
  } else if (hasComma) {
    text = text.replaceAll('.', '').replaceAll(',', '.');
  } else if (hasDot) {
    final parts = text.split('.');
    if (parts.length > 2) {
      // Varios puntos: tratar como separador de miles.
      text = text.replaceAll('.', '');
    }
  }

  final amount = double.tryParse(text);
  if (amount == null || amount < 0) return null;
  return (amount * 100).round();
}
