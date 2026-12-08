import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/database.dart';
import '../core/money.dart';
import '../core/reports.dart';
import '../models.dart';
import '../repositories.dart';
import 'app_theme.dart';
import 'reports_charts.dart';

/// Auditoría de ganancias: venta y utilidad por periodo, ranking de productos,
/// formas de pago y hora pico.
///
/// Reglas: se excluyen las ventas canceladas, se restan las devoluciones y las
/// líneas **sin costo registrado** se muestran aparte para no inflar la
/// utilidad. El costo y la utilidad se muestran únicamente aquí, nunca en la
/// pantalla de Venta.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final AppDatabase _database;
  late final ReportRepository _reports;

  ReportPeriod _period = ReportPeriod.month;
  DateRange? _customRange;

  bool _loading = true;
  int _generation = 0;

  ReportTotals _totals = ReportTotals.empty;
  ReportTotals _previous = ReportTotals.empty;
  List<TrendPoint> _trend = const [];
  List<HourPoint> _hourly = const [];
  List<PaymentTotalRow> _payments = const [];
  List<ProductSalesRow> _topProducts = const [];
  List<ProductSalesRow> _bottomProducts = const [];
  List<Product> _inactive = const [];
  InventoryValuation _inventory = InventoryValuation.empty;
  List<InventoryValueRow> _inventoryBreakdown = const [];

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _reports = context.read<ReportRepository>();
    _database.dataChanges.addListener(_onDataChanged);
    unawaited(_reload());
  }

  void _onDataChanged() => unawaited(_reload());

  @override
  void dispose() {
    _database.dataChanges.removeListener(_onDataChanged);
    super.dispose();
  }

  DateRange get _range =>
      rangeForPeriod(_period, DateTime.now(), custom: _customRange);

  Future<void> _reload() async {
    final generation = ++_generation;
    final range = _range;
    if (!_loading) setState(() => _loading = true);

    final results = await Future.wait([
      _reports.salesBuckets(range),
      _reports.salesBuckets(range.previous),
      _reports.paymentTotals(range),
      _reports.productSales(range, limit: 10),
      _reports.productSales(range, limit: 10, ascending: true),
      _reports.inactiveProductsWithStock(range, limit: 10),
      _reports.inventoryValuation(),
      _reports.inventoryValueByProduct(),
    ]);

    if (!mounted || generation != _generation) return;

    final buckets = results[0] as List<SalesBucketRow>;
    final previousBuckets = results[1] as List<SalesBucketRow>;
    setState(() {
      _totals = totalsFromBuckets(buckets);
      _previous = totalsFromBuckets(previousBuckets);
      _trend = trendFromBuckets(buckets, _period);
      _hourly = hourlyFromBuckets(buckets);
      _payments = results[2] as List<PaymentTotalRow>;
      _topProducts = results[3] as List<ProductSalesRow>;
      _bottomProducts = results[4] as List<ProductSalesRow>;
      _inactive = results[5] as List<Product>;
      _inventory = results[6] as InventoryValuation;
      _inventoryBreakdown = results[7] as List<InventoryValueRow>;
      _loading = false;
    });
  }

  void _selectPeriod(ReportPeriod period) {
    setState(() {
      _period = period;
      if (period == ReportPeriod.custom && _customRange == null) {
        final today = DateTime.now();
        _customRange = DateRange(
          DateTime(today.year, today.month, today.day).subtract(
            const Duration(days: 29),
          ),
          DateTime(
            today.year,
            today.month,
            today.day,
          ).add(const Duration(days: 1)),
        );
      }
    });
    unawaited(_reload());
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _customRange ?? DateRange(today, today.add(const Duration(days: 1)));
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: current.start,
        end: current.end.subtract(const Duration(days: 1)),
      ),
      helpText: 'Selecciona el rango',
    );
    if (picked == null) return;
    setState(() {
      _period = ReportPeriod.custom;
      _customRange = DateRange(
        DateTime(picked.start.year, picked.start.month, picked.start.day),
        DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
        ).add(const Duration(days: 1)),
      );
    });
    unawaited(_reload());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _reload,
            icon: const Icon(LucideIcons.rotateCw),
          ),
        ],
      ),
      body: Column(
        children: [
          _periodBar(theme),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _content(theme),
          ),
        ],
      ),
    );
  }

  Widget _periodBar(ThemeData theme) {
    final range = _range;
    final compact = MediaQuery.sizeOf(context).width < 600;
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<ReportPeriod>(
                    value: _period,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Periodo'),
                    items: [
                      for (final period in ReportPeriod.values)
                        DropdownMenuItem(
                          value: period,
                          child: Text(period.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _selectPeriod(value);
                    },
                  ),
                ),
                if (_period == ReportPeriod.custom) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Elegir fechas',
                    onPressed: _pickCustomRange,
                    icon: const Icon(LucideIcons.calendarDays),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${range.label} · antes: ${range.previous.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          SegmentedButton<ReportPeriod>(
            showSelectedIcon: false,
            segments: [
              for (final period in ReportPeriod.values)
                ButtonSegment(value: period, label: Text(period.label)),
            ],
            selected: {_period},
            onSelectionChanged: (values) => _selectPeriod(values.first),
          ),
          const SizedBox(width: 16),
          if (_period == ReportPeriod.custom)
            OutlinedButton.icon(
              onPressed: _pickCustomRange,
              icon: const Icon(LucideIcons.calendarDays, size: 18),
              label: const Text('Elegir fechas'),
            ),
          const Spacer(),
          Flexible(
            child: Text(
              '${range.label}  ·  antes: ${range.previous.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(ThemeData theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 900;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _kpiWrap(theme),
            const SizedBox(height: 16),
            _comparisonCard(theme),
            if (_totals.noCostRevenueCents > 0) ...[
              const SizedBox(height: 16),
              _noCostNote(theme),
            ],
            const SizedBox(height: 16),
            if (twoColumns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: _chartCard(
                      theme,
                      'Venta vs. utilidad',
                      child: SizedBox(
                        height: 280,
                        child: salesProfitLineChart(points: _trend, theme: theme),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: _chartCard(
                      theme,
                      'Formas de pago',
                      child: SizedBox(
                        height: 280,
                        child: PaymentDonutChart(rows: _payments, theme: theme),
                      ),
                    ),
                  ),
                ],
              )
            else ...[
              _chartCard(
                theme,
                'Venta vs. utilidad',
                child: SizedBox(
                  height: 280,
                  child: salesProfitLineChart(points: _trend, theme: theme),
                ),
              ),
              const SizedBox(height: 16),
              _chartCard(
                theme,
                'Formas de pago',
                child: SizedBox(
                  height: 280,
                  child: PaymentDonutChart(rows: _payments, theme: theme),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _chartCard(
              theme,
              'Hora pico',
              child: SizedBox(
                height: 260,
                child: hourlyBarChart(points: _hourly, theme: theme),
              ),
            ),
            const SizedBox(height: 16),
            if (twoColumns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _rankingCard(
                      theme,
                      'Más vendidos',
                      _topProducts,
                      color: AppColors.information,
                      emptyMessage: 'Sin ventas de productos en el periodo.',
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _rankingCard(
                      theme,
                      'Menos vendidos',
                      _bottomProducts,
                      color: AppColors.warning,
                      emptyMessage: 'Sin ventas de productos en el periodo.',
                    ),
                  ),
                ],
              )
            else ...[
              _rankingCard(
                theme,
                'Más vendidos',
                _topProducts,
                color: AppColors.information,
                emptyMessage: 'Sin ventas de productos en el periodo.',
              ),
              const SizedBox(height: 16),
              _rankingCard(
                theme,
                'Menos vendidos',
                _bottomProducts,
                color: AppColors.warning,
                emptyMessage: 'Sin ventas de productos en el periodo.',
              ),
            ],
            const SizedBox(height: 16),
            _inactiveCard(theme),
            const SizedBox(height: 16),
            _inventoryCard(theme),
          ],
        );
      },
    );
  }

  Widget _kpiWrap(ThemeData theme) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _KpiCard(
          title: 'Venta total',
          value: formatCents(_totals.revenueCents),
          icon: LucideIcons.banknote,
          color: AppColors.information,
          change: percentChange(_totals.revenueCents, _previous.revenueCents),
          subtitle: 'Antes: ${formatCents(_previous.revenueCents)}',
        ),
        _KpiCard(
          title: 'Utilidad',
          value: formatCents(_totals.profitCents),
          icon: LucideIcons.trendingUp,
          color: AppColors.success,
          change: percentChange(_totals.profitCents, _previous.profitCents),
          subtitle: 'Antes: ${formatCents(_previous.profitCents)}',
        ),
        _KpiCard(
          title: 'Ventas',
          value: '${_totals.salesCount}',
          icon: LucideIcons.receiptText,
          color: AppColors.primary,
          change: percentChange(_totals.salesCount, _previous.salesCount),
          subtitle: 'Antes: ${_previous.salesCount}',
        ),
        _KpiCard(
          title: 'Ticket promedio',
          value: formatCents(_totals.averageTicketCents),
          icon: LucideIcons.shoppingBag,
          color: AppColors.warning,
          change: percentChange(
            _totals.averageTicketCents,
            _previous.averageTicketCents,
          ),
          subtitle: 'Antes: ${formatCents(_previous.averageTicketCents)}',
        ),
      ],
    );
  }

  Widget _noCostNote(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withAlpha(20),
        borderRadius: BorderRadius.circular(AppRadii.panel),
        border: Border.all(color: AppColors.warning.withAlpha(70)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.info, size: 20, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Este periodo incluye ${formatCents(_totals.noCostRevenueCents)} '
              'en ventas sin costo registrado (productos antiguos o sin costo '
              'capturado). Ese importe no se cuenta en la utilidad para no '
              'inflarla; registra el costo de esos productos para verlos.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartCard(ThemeData theme, String title, {required Widget child}) {
    return _Card(
      title: title,
      theme: theme,
      child: child,
    );
  }

  Widget _rankingCard(
    ThemeData theme,
    String title,
    List<ProductSalesRow> rows, {
    required Color color,
    required String emptyMessage,
  }) {
    return _Card(
      title: title,
      theme: theme,
      child: SizedBox(
        height: 280,
        child: horizontalRanking(
          theme: theme,
          color: color,
          emptyMessage: emptyMessage,
          items: [
            for (final row in rows)
              RankBarItem(
                label: row.name.isEmpty ? row.barcode : row.name,
                value: row.quantity,
                caption: '${row.quantity} u · ${formatCents(row.revenueCents)}',
              ),
          ],
        ),
      ),
    );
  }

  Widget _inactiveCard(ThemeData theme) {
    return _Card(
      title: 'Con existencia sin movimiento',
      theme: theme,
      child: SizedBox(
        height: 280,
        child: horizontalRanking(
          theme: theme,
          color: AppColors.danger,
          emptyMessage:
              'Todos los productos con existencia tuvieron movimiento.',
          items: [
            for (final product in _inactive)
              RankBarItem(
                label: product.name,
                value: product.stock,
                caption: '${product.stock} u en existencia',
              ),
          ],
        ),
      ),
    );
  }

  Widget _comparisonCard(ThemeData theme) {
    return _Card(
      title: 'Comparación con el periodo anterior',
      theme: theme,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.4),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(1),
          4: FlexColumnWidth(0.9),
        },
        border: const TableBorder(
          horizontalInside: BorderSide(color: AppColors.border),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              _cell(theme, 'Concepto', header: true, align: TextAlign.left),
              _cell(theme, 'Actual', header: true),
              _cell(theme, 'Anterior', header: true),
              _cell(theme, 'Diferencia', header: true),
              _cell(theme, 'Cambio', header: true),
            ],
          ),
          _moneyRow(
            theme,
            'Venta total',
            _totals.revenueCents,
            _previous.revenueCents,
          ),
          _moneyRow(
            theme,
            'Utilidad',
            _totals.profitCents,
            _previous.profitCents,
          ),
          _countRow(theme, 'Ventas', _totals.salesCount, _previous.salesCount),
          _moneyRow(
            theme,
            'Ticket promedio',
            _totals.averageTicketCents,
            _previous.averageTicketCents,
          ),
        ],
      ),
    );
  }

  TableRow _moneyRow(
    ThemeData theme,
    String label,
    int current,
    int previous,
  ) {
    final diff = current - previous;
    return TableRow(
      children: [
        _cell(theme, label, align: TextAlign.left),
        _cell(theme, formatCents(current)),
        _cell(theme, formatCents(previous)),
        _cell(theme, _signedMoney(diff), color: _changeColor(theme, diff)),
        _cell(
          theme,
          _changeLabel(percentChange(current, previous)),
          color: _changeColor(theme, diff),
        ),
      ],
    );
  }

  TableRow _countRow(ThemeData theme, String label, int current, int previous) {
    final diff = current - previous;
    return TableRow(
      children: [
        _cell(theme, label, align: TextAlign.left),
        _cell(theme, '$current'),
        _cell(theme, '$previous'),
        _cell(
          theme,
          '${diff > 0 ? '+' : ''}$diff',
          color: _changeColor(theme, diff),
        ),
        _cell(
          theme,
          _changeLabel(percentChange(current, previous)),
          color: _changeColor(theme, diff),
        ),
      ],
    );
  }

  Color _changeColor(ThemeData theme, int diff) {
    if (diff > 0) return AppColors.success;
    if (diff < 0) return AppColors.danger;
    return theme.colorScheme.outline;
  }

  String _changeLabel(double? change) =>
      change == null ? '—' : formatPercentChange(change);

  String _signedMoney(int cents) {
    if (cents == 0) return formatCents(0);
    final sign = cents > 0 ? '+' : '-';
    return '$sign${formatCents(cents.abs())}';
  }

  Widget _cell(
    ThemeData theme,
    String text, {
    bool header = false,
    TextAlign align = TextAlign.right,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Text(
        text,
        textAlign: align,
        style: header
            ? theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.outline,
                fontWeight: FontWeight.w600,
              )
            : theme.textTheme.bodyMedium?.copyWith(
                color: color ?? AppColors.text,
                fontWeight: color != null ? FontWeight.w600 : null,
              ),
      ),
    );
  }

  Widget _inventoryCard(ThemeData theme) {
    final inventory = _inventory;
    return _Card(
      title: 'Valor del inventario a costo (actual)',
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCents(inventory.valueCents),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${inventory.productsWithCost} producto(s) con existencia y '
                  'costo registrado.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            ],
          ),
          if (inventory.productsMissingCost > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${inventory.productsMissingCost} producto(s) con existencia sin '
              'costo no se pueden valorar; captura su costo para incluirlos.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.warning,
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 240,
            child: horizontalRanking(
              theme: theme,
              color: AppColors.primary,
              emptyMessage: 'Sin productos con existencia y costo registrado.',
              items: [
                for (final row in _inventoryBreakdown)
                  RankBarItem(
                    label: row.name,
                    value: row.valueCents,
                    caption: '${row.stock} u · ${formatCents(row.valueCents)}',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta base con título y contenido, usada por todas las gráficas.
class _Card extends StatelessWidget {
  const _Card({required this.title, required this.theme, required this.child});

  final String title;
  final ThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de indicador con valor, comparación contra el periodo anterior.
class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.subtitle,
    this.change,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String subtitle;
  final double? change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withAlpha(28),
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.outline,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _changeChip(theme),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _changeChip(ThemeData theme) {
    if (change == null) {
      return Text(
        'sin base previa',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      );
    }
    final value = change!;
    final positive = value > 0;
    final color = value == 0
        ? theme.colorScheme.outline
        : positive
        ? AppColors.success
        : AppColors.danger;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          value == 0
              ? LucideIcons.minus
              : positive
              ? LucideIcons.arrowUp
              : LucideIcons.arrowDown,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 2),
        Text(
          formatPercentChange(value),
          style: theme.textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
