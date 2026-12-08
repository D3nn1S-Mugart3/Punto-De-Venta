import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../models.dart';
import '../state/cash_controller.dart';
import 'app_theme.dart';
import 'widgets.dart';

/// Control del cajón de efectivo: saldo, apertura, ingresos y retiros.
class CashScreen extends StatefulWidget {
  const CashScreen({super.key});

  @override
  State<CashScreen> createState() => _CashScreenState();
}

enum _CashAction { apertura, ingreso, retiro, cierre }

class _CashScreenState extends State<CashScreen> {
  Future<void> _runDialog(_CashAction action) async {
    final controller = context.read<CashController>();
    final isOpen = action == _CashAction.apertura;
    final isClose = action == _CashAction.cierre;

    final amountText = TextEditingController();
    final noteText = TextEditingController();
    String? error;

    await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> submit() async {
              final cents = pesitosToCents(amountText.text);
              if (cents == null ||
                  cents < 0 ||
                  (!isOpen && !isClose && cents == 0)) {
                setDialogState(() => error = 'Ingresa un monto válido.');
                return;
              }
              try {
                switch (action) {
                  case _CashAction.apertura:
                    await controller.openRegister(cents);
                  case _CashAction.ingreso:
                    await controller.ingress(cents, note: noteText.text.trim());
                  case _CashAction.retiro:
                    await controller.withdraw(
                      cents,
                      note: noteText.text.trim(),
                    );
                  case _CashAction.cierre:
                    await controller.closeRegister(cents);
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (exception) {
                setDialogState(() {
                  error = exception.toString().replaceFirst('Bad state: ', '');
                });
              }
            }

            return AlertDialog(
              title: Text(switch (action) {
                _CashAction.apertura => 'Apertura de caja',
                _CashAction.ingreso => 'Ingreso de efectivo',
                _CashAction.retiro => 'Retiro / conteo de caja',
                _CashAction.cierre => 'Cierre de turno',
              }),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isOpen)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Este será el fondo inicial del nuevo turno.',
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.primary,
                        ),
                      ),
                    ),
                  if (isClose) ...[
                    _closeSummary(
                      Theme.of(dialogContext),
                      controller,
                      amountText.text,
                    ),
                    const SizedBox(height: 12),
                  ],
                  AmountField(
                    controller: amountText,
                    label: isClose ? 'Efectivo contado' : 'Monto',
                    onChanged: isClose ? (_) => setDialogState(() {}) : null,
                  ),
                  if (!isOpen && !isClose) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteText,
                      decoration: const InputDecoration(
                        labelText: 'Nota (opcional)',
                        prefixIcon: Icon(LucideIcons.banknote),
                      ),
                    ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(onPressed: submit, child: const Text('Aplicar')),
              ],
            );
          },
        );
      },
    );
    amountText.dispose();
    noteText.dispose();
  }

  Widget _closeSummary(
    ThemeData theme,
    CashController cash,
    String countedText,
  ) {
    final expectedCents = cash.balanceCents;
    final countedCents = pesitosToCents(countedText);
    final differenceCents = countedCents == null
        ? null
        : countedCents - expectedCents;
    final differenceColor = differenceCents == null || differenceCents == 0
        ? AppColors.success
        : theme.colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _summaryRow('Efectivo esperado en cajón', expectedCents),
        ..._methodBreakdown(theme, cash.salesByPaymentMethod),
        if (countedCents != null) ...[
          const SizedBox(height: 6),
          _summaryRow('Efectivo contado', countedCents),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(child: Text('Diferencia')),
              Text(
                differenceCents == 0
                    ? formatCents(0)
                    : '${differenceCents! > 0 ? '+' : '-'}'
                          '${formatCents(differenceCents.abs())}',
                style: TextStyle(
                  color: differenceColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _summaryRow(String label, int cents) => Row(
    children: [
      Expanded(child: Text(label)),
      Text(
        formatCents(cents),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ],
  );

  /// Filas del desglose de ventas por forma de pago del turno abierto.
  List<Widget> _methodBreakdown(
    ThemeData theme,
    Map<PaymentMethod, int> totals,
  ) {
    final entries = [
      for (final method in PaymentMethod.values)
        if ((totals[method] ?? 0) > 0) MapEntry(method, totals[method]!),
    ];
    if (entries.isEmpty) {
      return [
        Text(
          'Sin ventas registradas en este turno.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ];
    }
    return [
      for (final entry in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Ventas en ${entry.key.label.toLowerCase()}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Text(
                formatCents(entry.value),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Total vendido',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              formatCents(totals.values.fold(0, (sum, value) => sum + value)),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cash = context.watch<CashController>();
    final compact = MediaQuery.sizeOf(context).width < 480;

    Widget actionButton({
      required VoidCallback? onPressed,
      required IconData icon,
      required String label,
      required String compactLabel,
    }) =>
        Expanded(
          child: compact
              ? FilledButton.tonal(
                  onPressed: onPressed,
                  child: Text(compactLabel),
                )
              : FilledButton.tonalIcon(
                  onPressed: onPressed,
                  icon: Icon(icon),
                  label: Text(label),
                ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Caja')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.panel),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dinero en el cajero',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatCents(cash.balanceCents),
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _sessionPanel(theme, cash),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                actionButton(
                  onPressed: cash.activeSession == null
                      ? () => _runDialog(_CashAction.apertura)
                      : null,
                  icon: LucideIcons.logIn,
                  label: 'Apertura',
                  compactLabel: 'Abrir',
                ),
                const SizedBox(width: 8),
                actionButton(
                  onPressed: cash.activeSession != null
                      ? () => _runDialog(_CashAction.ingreso)
                      : null,
                  icon: LucideIcons.squarePlus,
                  label: 'Ingreso',
                  compactLabel: 'Ingreso',
                ),
                const SizedBox(width: 8),
                actionButton(
                  onPressed: cash.activeSession != null
                      ? () => _runDialog(_CashAction.retiro)
                      : null,
                  icon: LucideIcons.circleMinus,
                  label: 'Retiro',
                  compactLabel: 'Retiro',
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: cash.loading
                ? const Center(child: CircularProgressIndicator())
                : cash.transactions.isEmpty
                ? Center(
                    child: Text(
                      'Sin movimientos registrados.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: cash.transactions.length,
                    itemBuilder: (context, index) =>
                        _txTile(theme, cash.transactions[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sessionPanel(ThemeData theme, CashController cash) {
    final session = cash.activeSession;
    final lastClosed = cash.sessions.cast<CashSession?>().firstWhere(
      (item) => item?.closedAt != null,
      orElse: () => null,
    );
    final sessionColor = session == null
        ? AppColors.warning
        : AppColors.success;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                session == null ? LucideIcons.lock : LucideIcons.unlock,
                color: sessionColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  session == null ? 'No hay turno abierto' : 'Turno abierto',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: sessionColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (session != null)
                FilledButton.tonalIcon(
                  onPressed: () => _runDialog(_CashAction.cierre),
                  icon: const Icon(LucideIcons.logOut),
                  label: const Text('Cerrar turno'),
                ),
            ],
          ),
          if (session != null) ...[
            const SizedBox(height: 8),
            Text(
              'Abierto: ${DateFormat('dd/MM/yyyy HH:mm').format(session.openedAt.toLocal())}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 20,
              runSpacing: 4,
              children: [
                Text('Fondo inicial: ${formatCents(session.openingCents)}'),
                Text(
                  'Efectivo esperado en cajón: ${formatCents(cash.balanceCents)}',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Ventas del turno por forma de pago',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            ..._methodBreakdown(theme, cash.salesByPaymentMethod),
          ] else ...[
            const SizedBox(height: 4),
            Text(
              lastClosed == null
                  ? 'Abre caja para empezar a vender y registrar movimientos.'
                  : 'Último cierre: esperado ${formatCents(lastClosed.expectedCents ?? 0)}, '
                        'contado ${formatCents(lastClosed.countedCents ?? 0)}, '
                        'diferencia ${formatCents(lastClosed.differenceCents ?? 0)}.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _txTile(ThemeData theme, CashTransaction tx) {
    final isCashOut =
        tx.kind == CashKind.retiro ||
        tx.kind == CashKind.cierre ||
        tx.kind == CashKind.devolucion;
    final color = isCashOut ? theme.colorScheme.error : AppColors.success;
    final date = DateFormat('dd/MM/yyyy HH:mm').format(tx.createdAt.toLocal());

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(switch (tx.kind) {
            CashKind.apertura => LucideIcons.logIn,
            CashKind.ingreso => LucideIcons.circlePlus,
            CashKind.retiro => LucideIcons.circleMinus,
            CashKind.venta => LucideIcons.shoppingCart,
            CashKind.cierre => LucideIcons.logOut,
            CashKind.devolucion => LucideIcons.undo2,
          }, color: color),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                tx.kind.label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${isCashOut ? '-' : '+'}${formatCents(tx.amountCents)}',
              style: theme.textTheme.titleMedium?.copyWith(color: color),
            ),
          ],
        ),
        subtitle: Text(
          [
            date,
            if (tx.note != null && tx.note!.isNotEmpty) tx.note!,
            'Saldo: ${formatCents(tx.balanceAfterCents)}',
          ].join('  ·  '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
