import 'package:flutter/material.dart';

import '../core/money.dart';
import 'app_theme.dart';

/// Campo de texto numérico para montos en pesos.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.focusNode,
    this.onChanged,
    this.autofocus = false,
    this.label = 'Monto',
    this.hint = r'0.00',
    this.prefix,
    this.onSubmitted,
    this.textInputAction,
    this.onEnter,
    this.suffix,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final String label;
  final String hint;
  final Widget? prefix;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final VoidCallback? onEnter;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: const [],
      textInputAction: textInputAction ?? TextInputAction.done,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefix,
        suffixIcon: suffix,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      onChanged: onChanged,
      onSubmitted: (value) {
        onSubmitted?.call(value);
        onEnter?.call();
      },
    );
  }
}

/// Combina un conductor de texto en pesos con su valor ya parseado.
class MoneyFieldController {
  final TextEditingController text = TextEditingController();
  int? cents;

  void setCents(int? value) {
    cents = value;
    if (value == null) {
      text.clear();
    } else {
      final newValue = (value / 100).toStringAsFixed(2);
      if (text.text != newValue) text.text = newValue;
    }
  }

  void syncFromText() => cents = pesitosToCents(text.text);

  void dispose() => text.dispose();
}

Future<bool?> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}
