import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/money.dart';
import '../core/reports.dart';
import 'app_theme.dart';

const _seriesColors = <Color>[
  AppColors.information,
  AppColors.primary,
  AppColors.warning,
  AppColors.success,
  AppColors.danger,
];

Color _seriesColor(int index) => _seriesColors[index % _seriesColors.length];

/// Estado vacío reutilizable para cualquier gráfica.
Widget emptyChart(String message, ThemeData theme) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          LucideIcons.chartNoAxesCombined,
          size: 34,
          color: theme.colorScheme.outline,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    ),
  ),
);

/// Etiqueta corta para los ejes (p. ej. `$1.2k`).
String _shortMoney(int cents) {
  final pesos = cents / 100;
  final abs = pesos.abs();
  final symbol = MoneyFormatSettings.symbol;
  if (abs >= 1000) {
    final k = pesos / 1000;
    return '$symbol${k.toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
  }
  return '$symbol${pesos.toStringAsFixed(0)}';
}

/// Línea de venta (azul) contra utilidad (verde) a lo largo del periodo.
Widget salesProfitLineChart({
  required List<TrendPoint> points,
  required ThemeData theme,
}) {
  if (points.isEmpty) {
    return emptyChart('Sin ventas en el periodo seleccionado.', theme);
  }

  var maxValue = 0;
  for (final point in points) {
    maxValue = math.max(maxValue, math.max(point.revenueCents, point.profitCents));
  }
  final maxY = maxValue == 0 ? 100.0 : maxValue * 1.2;

  final interval = (points.length / 8).ceil().clamp(1, 999);

  List<FlSpot> spots(int Function(TrendPoint) pick) => [
    for (var i = 0; i < points.length; i++)
      FlSpot(i.toDouble(), pick(points[i]).toDouble()),
  ];

  return LineChart(
    LineChartData(
      minY: 0,
      maxY: maxY,
      minX: 0,
      maxX: (points.length - 1).toDouble(),
      lineBarsData: [
        LineChartBarData(
          spots: spots((p) => p.revenueCents),
          color: AppColors.information,
          barWidth: 3,
          isCurved: true,
          preventCurveOverShooting: true,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            color: AppColors.information.withAlpha(24),
          ),
        ),
        LineChartBarData(
          spots: spots((p) => p.profitCents),
          color: AppColors.success,
          barWidth: 3,
          isCurved: true,
          preventCurveOverShooting: true,
          dotData: const FlDotData(show: false),
        ),
      ],
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) =>
            const FlLine(color: AppColors.border, strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 56,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(
                _shortMoney(value.round()),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: interval.toDouble(),
            getTitlesWidget: (value, meta) {
              final index = value.round();
              if (index < 0 || index >= points.length) {
                return const SizedBox.shrink();
              }
              return SideTitleWidget(
                meta: meta,
                child: Text(
                  points[index].label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => AppColors.text,
          getTooltipItems: (spots) => [
            for (final spot in spots)
              LineTooltipItem(
                '${spot.barIndex == 0 ? 'Venta' : 'Utilidad'} '
                '${formatCents(spot.y.round())}',
                const TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Barras del importe vendido por hora del día (hora pico).
Widget hourlyBarChart({
  required List<HourPoint> points,
  required ThemeData theme,
}) {
  final total = points.fold<int>(0, (sum, p) => sum + p.revenueCents);
  if (total == 0) {
    return emptyChart('Sin ventas para calcular la hora pico.', theme);
  }

  final maxValue = points.fold<int>(0, (m, p) => math.max(m, p.revenueCents));
  final maxY = maxValue == 0 ? 100.0 : maxValue * 1.2;

  return BarChart(
    BarChartData(
      maxY: maxY,
      alignment: BarChartAlignment.spaceBetween,
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) =>
            const FlLine(color: AppColors.border, strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 52,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(
                _shortMoney(value.round()),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            interval: 3,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(
                '${value.toInt()}h',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
      ),
      barGroups: [
        for (final point in points)
          BarChartGroupData(
            x: point.hour,
            barRods: [
              BarChartRodData(
                toY: point.revenueCents.toDouble(),
                width: 10,
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
            ],
          ),
      ],
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipColor: (_) => AppColors.text,
          getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
            '${group.x}h\n${formatCents(rod.toY.round())}',
            const TextStyle(
              color: AppColors.onDark,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dona del importe vendido por forma de pago, con leyenda y realce al pasar
/// el puntero.
class PaymentDonutChart extends StatefulWidget {
  const PaymentDonutChart({super.key, required this.rows, required this.theme});

  final List<PaymentTotalRow> rows;
  final ThemeData theme;

  @override
  State<PaymentDonutChart> createState() => _PaymentDonutChartState();
}

class _PaymentDonutChartState extends State<PaymentDonutChart> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final rows = widget.rows;
    final total = rows.fold<int>(0, (sum, row) => sum + row.totalCents);
    if (total == 0) {
      return emptyChart('Sin ventas en el periodo seleccionado.', theme);
    }

    return Column(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 44,
              startDegreeOffset: -90,
              sections: [
                for (var i = 0; i < rows.length; i++)
                  PieChartSectionData(
                    value: rows[i].totalCents.toDouble(),
                    color: _seriesColor(i),
                    radius: _touched == i ? 62 : 54,
                    title: '${(rows[i].totalCents / total * 100).round()}%',
                    titleStyle: const TextStyle(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
              ],
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  final index =
                      response?.touchedSection?.touchedSectionIndex ?? -1;
                  if (index != _touched) {
                    setState(() => _touched = index);
                  }
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < rows.length; i++)
          _LegendRow(
            color: _seriesColor(i),
            label: rows[i].method.label,
            value:
                '${formatCents(rows[i].totalCents)} · '
                '${(rows[i].totalCents / total * 100).round()}%',
            theme: theme,
          ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
    required this.theme,
  });

  final Color color;
  final String label;
  final String value;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.text),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// Elemento del ranking de productos para las barras horizontales.
class RankBarItem {
  const RankBarItem({required this.label, required this.value, this.caption});

  final String label;
  final int value;
  final String? caption;
}

/// Barras horizontales para el ranking de productos (top y menos vendidos).
Widget horizontalRanking({
  required List<RankBarItem> items,
  required ThemeData theme,
  required String emptyMessage,
  Color color = AppColors.information,
}) {
  if (items.isEmpty) {
    return emptyChart(emptyMessage, theme);
  }

  final maxValue = items.fold<int>(0, (m, item) => math.max(m, item.value));
  final safeMax = maxValue == 0 ? 1 : maxValue;

  return ListView.separated(
    padding: EdgeInsets.zero,
    itemCount: items.length,
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, index) {
      final item = items[index];
      final ratio = item.value / safeMax;
      return Tooltip(
        message: '${item.label}\n${item.caption ?? formatCents(item.value)}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  item.caption ?? formatCents(item.value),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  Container(
                    height: 10,
                    width: constraints.maxWidth * ratio.clamp(0.02, 1.0),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
