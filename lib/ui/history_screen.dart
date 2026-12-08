import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../core/database.dart';
import '../core/receipt.dart';
import '../models.dart';
import '../repositories.dart';
import '../state/business_settings_controller.dart';
import 'app_theme.dart';

/// Historial de ventas cobradas.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final AppDatabase _database;
  List<Sale> _sales = [];
  bool _loading = true;
  int _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _database.dataChanges.addListener(_onDataChanged);
    _reload();
  }

  void _onDataChanged() => unawaited(_reload());

  @override
  void dispose() {
    _database.dataChanges.removeListener(_onDataChanged);
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_reloadGeneration;
    final sales = await context.read<SaleRepository>().getAll();
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _sales = sales;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('Historial de ventas (${_sales.length})'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _reload,
            icon: const Icon(LucideIcons.rotateCw),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sales.isEmpty
          ? Center(
              child: Text(
                'Aún no hay ventas registradas.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _sales.length,
              itemBuilder: (context, index) => _saleCard(theme, _sales[index]),
            ),
    );
  }

  Future<void> _reprint(Sale sale) async {
    final messenger = ScaffoldMessenger.of(context);
    final settings = context.read<BusinessSettingsController>().settings;
    try {
      final path = await saveSaleTicket(sale, settings: settings);
      await openTicket(path);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Ticket guardado: $path'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo generar el ticket: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _returnItems(Sale sale) async {
    final repository = context.read<SaleRepository>();
    final reasonController = TextEditingController();
    final quantityControllers = <int, TextEditingController>{
      for (final item in sale.items)
        if (item.id != null && item.returnableQuantity > 0)
          item.id!: TextEditingController(text: '0'),
    };
    String? error;
    try {
      final refund = await showDialog<int>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text('Devolver artículos · Venta #${sale.id}'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in sale.items)
                      if (item.id != null && item.returnableQuantity > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${item.name} · quedan ${item.returnableQuantity}',
                                ),
                              ),
                              SizedBox(
                                width: 110,
                                child: TextField(
                                  controller: quantityControllers[item.id],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Cantidad',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    TextField(
                      controller: reasonController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Motivo de devolución *',
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  final quantities = <int, int>{};
                  var invalid = false;
                  for (final entry in quantityControllers.entries) {
                    final quantity = int.tryParse(entry.value.text.trim());
                    if (quantity == null || quantity < 0) {
                      invalid = true;
                      break;
                    }
                    if (quantity > 0) quantities[entry.key] = quantity;
                  }
                  if (invalid || quantities.isEmpty) {
                    setDialogState(() {
                      error =
                          'Ingresa al menos una cantidad válida para devolver.';
                    });
                    return;
                  }
                  try {
                    final refund = await repository.returnItems(
                      saleId: sale.id!,
                      quantitiesBySaleItemId: quantities,
                      reason: reasonController.text,
                    );
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, refund);
                    }
                  } catch (exception) {
                    setDialogState(() => error = exception.toString());
                  }
                },
                child: const Text('Registrar devolución'),
              ),
            ],
          ),
        ),
      );
      if (refund != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reembolso registrado: ${formatCents(refund)}'),
          ),
        );
      }
    } finally {
      reasonController.dispose();
      for (final controller in quantityControllers.values) {
        controller.dispose();
      }
    }
  }

  Future<void> _cancelSale(Sale sale) async {
    final repository = context.read<SaleRepository>();
    final reasonController = TextEditingController();
    String? error;
    try {
      final refund = await showDialog<int>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text('Cancelar venta #${sale.id}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Se reembolsarán ${formatCents(sale.totalCents)} y se '
                  'repondrán todas las existencias de esta venta.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  autofocus: true,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Motivo de cancelación *',
                  ),
                ),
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
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Volver'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                ),
                onPressed: () async {
                  try {
                    final refund = await repository.cancel(
                      saleId: sale.id!,
                      reason: reasonController.text,
                    );
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, refund);
                    }
                  } catch (exception) {
                    setDialogState(() => error = exception.toString());
                  }
                },
                child: const Text('Cancelar venta y reembolsar'),
              ),
            ],
          ),
        ),
      );
      if (refund != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Venta cancelada. Reembolso: ${formatCents(refund)}'),
          ),
        );
      }
    } finally {
      reasonController.dispose();
    }
  }

  String _statusLabel(SaleStatus status) => switch (status) {
    SaleStatus.completed => 'Completada',
    SaleStatus.partialReturn => 'Devolución parcial',
    SaleStatus.returned => 'Devuelta',
    SaleStatus.cancelled => 'Cancelada',
  };

  Widget _saleCard(ThemeData theme, Sale sale) {
    final date = DateFormat(
      'dd/MM/yyyy  HH:mm',
    ).format(sale.createdAt.toLocal());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        shape: const Border(),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: const Icon(LucideIcons.receiptText),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                'Venta #${sale.id}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Imprimir ticket',
              visualDensity: VisualDensity.compact,
              onPressed: () => _reprint(sale),
              icon: const Icon(LucideIcons.printer, size: 20),
            ),
            Text(
              formatCents(sale.totalCents),
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        subtitle: Text(
          '$date   ·   ${_statusLabel(sale.status)}   ·   '
          '${sale.paymentMethod == PaymentMethod.cash ? 'Efectivo' : sale.paymentMethod.label}'
          '${sale.paymentMethod == PaymentMethod.cash ? ' · Recibido: ${formatCents(sale.paidCents)}' : ''}',
          style: theme.textTheme.bodySmall,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          const Divider(),
          for (final item in sale.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.quantity} × ${item.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(formatCents(item.lineTotalCents)),
                ],
              ),
            ),
          const Divider(),
          for (final refund in sale.returns)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${refund.isCancellation ? 'Cancelación' : 'Devolución'} · '
                      '${DateFormat('dd/MM/yyyy HH:mm').format(refund.createdAt.toLocal())}\n'
                      '${refund.reason}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  Text(
                    formatCents(refund.refundCents),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          if (sale.returns.isNotEmpty) const Divider(),
          if (sale.refundedCents > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Expanded(child: Text('Reembolsado:')),
                  Text(formatCents(sale.refundedCents)),
                ],
              ),
            ),
          if (sale.status == SaleStatus.completed ||
              sale.status == SaleStatus.partialReturn)
            Wrap(
              spacing: 8,
              children: [
                if (sale.items.any((item) => item.returnableQuantity > 0))
                  OutlinedButton.icon(
                    onPressed: () => _returnItems(sale),
                    icon: const Icon(LucideIcons.undo2),
                    label: const Text('Devolver artículos'),
                  ),
                if (sale.status == SaleStatus.completed)
                  TextButton.icon(
                    onPressed: () => _cancelSale(sale),
                    icon: const Icon(LucideIcons.circleX),
                    label: const Text('Cancelar venta'),
                  ),
              ],
            ),
          if (sale.status == SaleStatus.cancelled &&
              sale.cancellationReason != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Motivo de cancelación: ${sale.cancellationReason}'),
            ),
          const Divider(),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Forma de pago:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(sale.paymentMethod.label),
            ],
          ),
          if ((sale.paymentReference ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Referencia:',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(sale.paymentReference!.trim()),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  sale.paymentMethod == PaymentMethod.cash
                      ? 'Cambio entregado:'
                      : 'Recibido (cobro exacto):',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                formatCents(
                  sale.paymentMethod == PaymentMethod.cash
                      ? sale.changeCents
                      : sale.paidCents,
                ),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
