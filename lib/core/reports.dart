import '../models.dart';

/// Periodo seleccionable para el reporte de ganancias.
enum ReportPeriod {
  today,
  week,
  month,
  year,
  custom;

  String get label => switch (this) {
    ReportPeriod.today => 'Hoy',
    ReportPeriod.week => 'Semana',
    ReportPeriod.month => 'Mes',
    ReportPeriod.year => 'Año',
    ReportPeriod.custom => 'Personalizado',
  };
}

/// Rango de fechas semiabierto `[start, end)`: incluye `start`, excluye `end`.
class DateRange {
  const DateRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);

  /// Rango anterior de la misma duración, justo antes de este.
  DateRange get previous => DateRange(start.subtract(duration), start);

  /// Rango legible para mostrar, p. ej. `02/12/2026 – 02/12/2026`.
  String get label {
    String fmt(DateTime value) =>
        '${value.day.toString().padLeft(2, '0')}/'
        '${value.month.toString().padLeft(2, '0')}/${value.year}';
    final lastDay = end.subtract(const Duration(days: 1));
    return '${fmt(start)} – ${fmt(lastDay)}';
  }
}

/// Calcula el rango de fechas de un periodo.
///
/// [now] es la referencia (normalmente `DateTime.now()`). Para
/// [ReportPeriod.custom] se usa [custom]; si es nulo, cae al día en curso.
DateRange rangeForPeriod(
  ReportPeriod period,
  DateTime now, {
  DateRange? custom,
}) {
  final today = DateTime(now.year, now.month, now.day);
  switch (period) {
    case ReportPeriod.today:
      return DateRange(today, today.add(const Duration(days: 1)));
    case ReportPeriod.week:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return DateRange(monday, monday.add(const Duration(days: 7)));
    case ReportPeriod.month:
      final first = DateTime(now.year, now.month, 1);
      return DateRange(first, DateTime(now.year, now.month + 1, 1));
    case ReportPeriod.year:
      return DateRange(DateTime(now.year, 1, 1), DateTime(now.year + 1, 1, 1));
    case ReportPeriod.custom:
      return custom ?? DateRange(today, today.add(const Duration(days: 1)));
  }
}

/// Franja horaria agregada (una por hora con ventas).
///
/// Los importes ya vienen netos de devoluciones y sin las ventas canceladas.
class SalesBucketRow {
  const SalesBucketRow({
    required this.bucket,
    required this.revenueCents,
    required this.costCents,
    required this.noCostRevenueCents,
    required this.salesCount,
  });

  /// Inicio de la hora (p. ej. 2026-12-02 14:00).
  final DateTime bucket;

  /// Importe vendido (neto de devoluciones), en centavos.
  final int revenueCents;

  /// Costo de los artículos con costo conocido, en centavos.
  final int costCents;

  /// Importe de las líneas **sin costo registrado**, en centavos.
  ///
  /// Se separa para no inflar la utilidad de las ventas antiguas cuyo costo es 0.
  final int noCostRevenueCents;

  /// Número de ventas de la franja.
  final int salesCount;

  /// Utilidad: excluye las líneas sin costo para no inflarla.
  int get profitCents => revenueCents - noCostRevenueCents - costCents;
}

/// Totales del periodo.
class ReportTotals {
  const ReportTotals({
    required this.revenueCents,
    required this.profitCents,
    required this.salesCount,
    required this.noCostRevenueCents,
  });

  final int revenueCents;
  final int profitCents;
  final int salesCount;
  final int noCostRevenueCents;

  static const empty = ReportTotals(
    revenueCents: 0,
    profitCents: 0,
    salesCount: 0,
    noCostRevenueCents: 0,
  );

  int get averageTicketCents =>
      salesCount == 0 ? 0 : (revenueCents / salesCount).round();
}

/// Suma las franjas horarias para obtener los totales del periodo.
ReportTotals totalsFromBuckets(Iterable<SalesBucketRow> rows) {
  var revenue = 0;
  var profit = 0;
  var count = 0;
  var noCost = 0;
  for (final row in rows) {
    revenue += row.revenueCents;
    profit += row.profitCents;
    count += row.salesCount;
    noCost += row.noCostRevenueCents;
  }
  return ReportTotals(
    revenueCents: revenue,
    profitCents: profit,
    salesCount: count,
    noCostRevenueCents: noCost,
  );
}

/// Punto de la tendencia (venta vs. utilidad).
class TrendPoint {
  const TrendPoint({
    required this.label,
    required this.revenueCents,
    required this.profitCents,
  });

  final String label;
  final int revenueCents;
  final int profitCents;
}

/// Agrupa las franjas horarias para dibujar la tendencia:
/// por hora (Hoy), por día (Semana/Mes/Personalizado) o por mes (Año).
List<TrendPoint> trendFromBuckets(
  List<SalesBucketRow> rows,
  ReportPeriod period,
) {
  final grouped = <String, ({DateTime key, int revenue, int profit})>{};
  for (final row in rows) {
    final key = switch (period) {
      ReportPeriod.today => DateTime(
        row.bucket.year,
        row.bucket.month,
        row.bucket.day,
        row.bucket.hour,
      ),
      ReportPeriod.year => DateTime(row.bucket.year, row.bucket.month, 1),
      _ => DateTime(row.bucket.year, row.bucket.month, row.bucket.day),
    };
    final mapKey = key.toIso8601String();
    final current = grouped[mapKey];
    grouped[mapKey] = (
      key: key,
      revenue: (current?.revenue ?? 0) + row.revenueCents,
      profit: (current?.profit ?? 0) + row.profitCents,
    );
  }
  final entries = grouped.values.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return [
    for (final entry in entries)
      TrendPoint(
        label: _trendLabel(entry.key, period),
        revenueCents: entry.revenue,
        profitCents: entry.profit,
      ),
  ];
}

String _trendLabel(DateTime key, ReportPeriod period) {
  switch (period) {
    case ReportPeriod.today:
      return '${key.hour.toString().padLeft(2, '0')}h';
    case ReportPeriod.year:
      return _monthAbbr(key.month);
    default:
      return '${key.day.toString().padLeft(2, '0')}/'
          '${key.month.toString().padLeft(2, '0')}';
  }
}

const _monthNames = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String _monthAbbr(int month) => _monthNames[month - 1];

/// Importe vendido por hora del día (0–23) para el gráfico de hora pico.
List<HourPoint> hourlyFromBuckets(List<SalesBucketRow> rows) {
  final totals = List<int>.filled(24, 0);
  for (final row in rows) {
    totals[row.bucket.hour] += row.revenueCents;
  }
  return [
    for (var hour = 0; hour < 24; hour++)
      HourPoint(hour: hour, revenueCents: totals[hour]),
  ];
}

/// Importe vendido en una hora del día.
class HourPoint {
  const HourPoint({required this.hour, required this.revenueCents});

  final int hour;
  final int revenueCents;
}

/// Total vendido por forma de pago.
class PaymentTotalRow {
  const PaymentTotalRow({required this.method, required this.totalCents});

  final PaymentMethod method;
  final int totalCents;
}

/// Producto dentro del ranking de ventas.
class ProductSalesRow {
  const ProductSalesRow({
    required this.productId,
    required this.barcode,
    required this.name,
    required this.quantity,
    required this.revenueCents,
    required this.profitCents,
  });

  final int? productId;
  final String barcode;
  final String name;
  final int quantity;
  final int revenueCents;
  final int profitCents;
}

/// Valor del inventario a costo en un momento dado (no depende del periodo).
class InventoryValuation {
  const InventoryValuation({
    required this.valueCents,
    required this.productsWithCost,
    required this.productsMissingCost,
  });

  /// Suma de existencia × costo de los productos con costo conocido.
  final int valueCents;

  /// Productos con existencia y costo registrado.
  final int productsWithCost;

  /// Productos con existencia pero **sin costo**: no se pueden valorar.
  final int productsMissingCost;

  static const empty = InventoryValuation(
    valueCents: 0,
    productsWithCost: 0,
    productsMissingCost: 0,
  );
}

/// Producto dentro del desglose del valor del inventario.
class InventoryValueRow {
  const InventoryValueRow({
    required this.name,
    required this.stock,
    required this.valueCents,
  });

  final String name;
  final int stock;
  final int valueCents;
}

/// Variación relativa de [current] respecto a [previous].
///
/// Devuelve `null` cuando no hay base de comparación (`previous == 0`).
double? percentChange(int current, int previous) {
  if (previous == 0) return null;
  return (current - previous) / previous;
}

/// Formatea una variación relativa como `+12%`, `-3%` o `0%`.
String formatPercentChange(double value) {
  final rounded = (value * 100).round();
  final sign = rounded > 0 ? '+' : '';
  return '$sign$rounded%';
}
