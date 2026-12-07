import 'dart:convert';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_inventory/services/filters.dart';

enum ChartGranularity {
  hourly4,
  daily,
  weekly,
  monthly,
  quarterly,
  yearly,
}

enum ChartKind { line, bar }

class ChartBucket {
  final DateTime start;
  final DateTime endExclusive;
  final String axisLabel;
  final String tooltipLabel;
  final double revenue;
  final double cost;

  const ChartBucket({
    required this.start,
    required this.endExclusive,
    required this.axisLabel,
    required this.tooltipLabel,
    required this.revenue,
    required this.cost,
  });
}

class ChartSeriesResult {
  final ChartGranularity granularity;
  final List<ChartBucket> buckets;
  final bool hasAnySale;
  final double maxRevenue;
  final double maxBarValue;
  final DateTime startDate;
  final DateTime endInclusive;

  const ChartSeriesResult({
    required this.granularity,
    required this.buckets,
    required this.hasAnySale,
    required this.maxRevenue,
    required this.maxBarValue,
    required this.startDate,
    required this.endInclusive,
  });

  String get granularityLabel {
    switch (granularity) {
      case ChartGranularity.hourly4:
        return '4-Hour';
      case ChartGranularity.daily:
        return 'Daily';
      case ChartGranularity.weekly:
        return 'Weekly';
      case ChartGranularity.monthly:
        return 'Monthly';
      case ChartGranularity.quarterly:
        return 'Quarterly';
      case ChartGranularity.yearly:
        return 'Yearly';
    }
  }
}

class _MutableBucket {
  final DateTime start;
  final DateTime endExclusive;
  final String axisLabel;
  final String tooltipLabel;
  double revenue = 0.0;
  double cost = 0.0;

  _MutableBucket({
    required this.start,
    required this.endExclusive,
    required this.axisLabel,
    required this.tooltipLabel,
  });

  ChartBucket freeze() => ChartBucket(
    start: start,
    endExclusive: endExclusive,
    axisLabel: axisLabel,
    tooltipLabel: tooltipLabel,
    revenue: revenue,
    cost: cost,
  );
}

class ChartAggregator {
  static final DateFormat _daySlashMonthFormat = DateFormat('dd/MM');
  static final DateFormat _dayShortMonthFormat = DateFormat('dd MMM');
  static final DateFormat _dayShortMonthYearFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _shortMonthFormat = DateFormat('MMM');
  static final DateFormat _shortMonthYearFormat = DateFormat("MMM ''yy");
  static final DateFormat _monthFullYearFormat = DateFormat('MMM yyyy');

  static DateTime? parseDate(dynamic rawDate) {
    if (rawDate == null) return null;
    if (rawDate is DateTime) return rawDate;
    return DateTime.tryParse(rawDate.toString());
  }

  static double parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static double parseSaleCost(dynamic rawItems) {
    if (rawItems == null) return 0.0;
    try {
      final dynamic decoded = rawItems is String
          ? jsonDecode(rawItems)
          : rawItems;
      if (decoded is! List) return 0.0;

      double totalCost = 0.0;
      for (final item in decoded) {
        if (item is Map) {
          final double cost = parseDouble(item['cost']);
          final double qty = parseDouble(item['qty']);
          totalCost += cost * qty;
        }
      }
      return totalCost;
    } catch (_) {
      return 0.0;
    }
  }

  /// Calendar day count using UTC dates so DST transitions never cause drift.
  static int calendarDaysBetween(DateTime start, DateTime endExclusive) {
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final endUtc = DateTime.utc(
      endExclusive.year,
      endExclusive.month,
      endExclusive.day,
    );
    return endUtc.difference(startUtc).inDays;
  }

  static ChartGranularity pickGranularity({
    required int totalDays,
    required ChartKind kind,
  }) {
    if (totalDays <= 1) return ChartGranularity.hourly4;

    if (kind == ChartKind.line) {
      if (totalDays <= 31) return ChartGranularity.daily;
      if (totalDays <= 180) return ChartGranularity.weekly;
      if (totalDays <= 730) return ChartGranularity.monthly;
      if (totalDays <= 2555) return ChartGranularity.quarterly;
      return ChartGranularity.yearly;
    }

    // Bar charts render two side-by-side rods per group, so keep group count <= ~16 on mobile.
    if (totalDays <= 14) return ChartGranularity.daily;
    if (totalDays <= 93) return ChartGranularity.weekly;
    if (totalDays <= 450) return ChartGranularity.monthly;
    if (totalDays <= 1460) return ChartGranularity.quarterly;
    return ChartGranularity.yearly;
  }

  static String formatRangeLabel(
    DateTime start,
    DateTime end, {
    DateTime? now,
  }) {
    final int refYear = (now ?? DateTime.now()).year;
    final bool includeYear = start.year != end.year || start.year != refYear;
    final DateFormat fmt = includeYear
        ? _dayShortMonthYearFormat
        : _dayShortMonthFormat;
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return fmt.format(start);
    }
    return '${fmt.format(start)} - ${fmt.format(end)}';
  }

  /// Selects evenly spaced label indices so X-axis labels never collide on mobile.
  static Set<int> visibleLabelIndices(int count, {required int maxLabels}) {
    if (count <= 0 || maxLabels <= 0) return const {};
    if (count <= maxLabels) {
      return Set<int>.from(List<int>.generate(count, (i) => i));
    }
    if (maxLabels == 1) return const {0};

    final int step = ((count - 1) / (maxLabels - 1)).ceil();
    final int minGap = math.max(2, (step * 0.65).ceil());
    final Set<int> indices = {};
    int lastAdded = -minGap;

    for (int i = 0; i < count; i += step) {
      indices.add(i);
      lastAdded = i;
    }

    if ((count - 1) - lastAdded >= minGap) {
      indices.add(count - 1);
    }
    return indices;
  }

  static ChartSeriesResult aggregate({
    required List<Map<String, dynamic>> sales,
    required GraphFilter filter,
    required ChartKind kind,
    DateTimeRange? customRange,
    bool includeCost = false,
    DateTime? now,
  }) {
    final DateTime reference = now ?? DateTime.now();
    final DateTime today = DateTime(
      reference.year,
      reference.month,
      reference.day,
    );

    final DateTime startDate;
    final DateTime endExclusive;

    switch (filter) {
      case GraphFilter.today:
        startDate = today;
        endExclusive = DateTime(today.year, today.month, today.day + 1);
        break;
      case GraphFilter.last7Days:
        startDate = DateTime(today.year, today.month, today.day - 6);
        endExclusive = DateTime(today.year, today.month, today.day + 1);
        break;
      case GraphFilter.custom:
        if (customRange != null) {
          final s = DateTime(
            customRange.start.year,
            customRange.start.month,
            customRange.start.day,
          );
          final e = DateTime(
            customRange.end.year,
            customRange.end.month,
            customRange.end.day,
          );
          if (e.isBefore(s)) {
            startDate = e;
            endExclusive = DateTime(s.year, s.month, s.day + 1);
          } else {
            startDate = s;
            endExclusive = DateTime(e.year, e.month, e.day + 1);
          }
        } else {
          startDate = DateTime(today.year, today.month, today.day - 6);
          endExclusive = DateTime(today.year, today.month, today.day + 1);
        }
        break;
    }

    final int totalDays = math.max(
      1,
      calendarDaysBetween(startDate, endExclusive),
    );
    final DateTime endInclusive = DateTime(
      endExclusive.year,
      endExclusive.month,
      endExclusive.day - 1,
    );
    final ChartGranularity granularity = pickGranularity(
      totalDays: totalDays,
      kind: kind,
    );

    final bool spansMultipleYears =
        startDate.year != endInclusive.year ||
        startDate.year != reference.year;
    final List<_MutableBucket> mutableBuckets = _buildBuckets(
      granularity: granularity,
      startDate: startDate,
      endExclusive: endExclusive,
      endInclusive: endInclusive,
      totalDays: totalDays,
      spansMultipleYears: spansMultipleYears,
      isCustomSingleDay: filter == GraphFilter.custom && totalDays == 1,
    );

    bool hasAnySale = false;

    for (final sale in sales) {
      final saleDate = parseDate(sale['date']);
      if (saleDate == null) continue;
      if (saleDate.isBefore(startDate) || !saleDate.isBefore(endExclusive)) {
        continue;
      }

      final int bucketIndex = _resolveBucketIndex(
        saleDate: saleDate,
        startDate: startDate,
        granularity: granularity,
        bucketCount: mutableBuckets.length,
      );
      if (bucketIndex < 0 || bucketIndex >= mutableBuckets.length) continue;

      final double rev = parseDouble(sale['total']);
      final double cost = includeCost ? parseSaleCost(sale['items']) : 0.0;
      mutableBuckets[bucketIndex].revenue += rev;
      mutableBuckets[bucketIndex].cost += cost;
      hasAnySale = true;
    }

    double maxRevenue = 0.0;
    double maxBarValue = 0.0;
    final List<ChartBucket> buckets = List<ChartBucket>.generate(
      mutableBuckets.length,
      (i) {
        final b = mutableBuckets[i].freeze();
        if (b.revenue > maxRevenue) maxRevenue = b.revenue;
        if (b.revenue > maxBarValue) maxBarValue = b.revenue;
        if (b.cost > maxBarValue) maxBarValue = b.cost;
        return b;
      },
      growable: false,
    );

    return ChartSeriesResult(
      granularity: granularity,
      buckets: buckets,
      hasAnySale: hasAnySale,
      maxRevenue: maxRevenue,
      maxBarValue: maxBarValue,
      startDate: startDate,
      endInclusive: endInclusive,
    );
  }

  static List<_MutableBucket> _buildBuckets({
    required ChartGranularity granularity,
    required DateTime startDate,
    required DateTime endExclusive,
    required DateTime endInclusive,
    required int totalDays,
    required bool spansMultipleYears,
    required bool isCustomSingleDay,
  }) {
    switch (granularity) {
      case ChartGranularity.hourly4:
        const int totalSlots = 6;
        const int hoursPerSlot = 4;
        final String dayPrefix = isCustomSingleDay
            ? '${_dayShortMonthFormat.format(startDate)} • '
            : '';
        return List<_MutableBucket>.generate(totalSlots, (i) {
          final int startHour = i * hoursPerSlot;
          final int endHour = startHour + hoursPerSlot;
          final String startLabel = '${startHour.toString().padLeft(2, '0')}:00';
          final String endLabel = '${endHour.toString().padLeft(2, '0')}:00';
          return _MutableBucket(
            start: DateTime(
              startDate.year,
              startDate.month,
              startDate.day,
              startHour,
            ),
            endExclusive: DateTime(
              startDate.year,
              startDate.month,
              startDate.day,
              endHour,
            ),
            axisLabel: startLabel,
            tooltipLabel: '$dayPrefix$startLabel-$endLabel',
          );
        }, growable: false);

      case ChartGranularity.daily:
        return List<_MutableBucket>.generate(totalDays, (i) {
          final d = DateTime(startDate.year, startDate.month, startDate.day + i);
          final next = DateTime(d.year, d.month, d.day + 1);
          return _MutableBucket(
            start: d,
            endExclusive: next,
            axisLabel: _daySlashMonthFormat.format(d),
            tooltipLabel: spansMultipleYears
                ? _dayShortMonthYearFormat.format(d)
                : _dayShortMonthFormat.format(d),
          );
        }, growable: false);

      case ChartGranularity.weekly:
        final int weekCount = (totalDays / 7).ceil();
        return List<_MutableBucket>.generate(weekCount, (i) {
          final bucketStart = DateTime(
            startDate.year,
            startDate.month,
            startDate.day + (i * 7),
          );
          final rawEnd = DateTime(
            bucketStart.year,
            bucketStart.month,
            bucketStart.day + 7,
          );
          final bucketEndExclusive = rawEnd.isAfter(endExclusive)
              ? endExclusive
              : rawEnd;
          final bucketEndInclusive = DateTime(
            bucketEndExclusive.year,
            bucketEndExclusive.month,
            bucketEndExclusive.day - 1,
          );
          final String tooltip = _formatWeeklyTooltip(
            bucketStart,
            bucketEndInclusive,
            spansMultipleYears: spansMultipleYears,
          );
          return _MutableBucket(
            start: bucketStart,
            endExclusive: bucketEndExclusive,
            axisLabel: _daySlashMonthFormat.format(bucketStart),
            tooltipLabel: tooltip,
          );
        }, growable: false);

      case ChartGranularity.monthly:
        final int monthCount =
            (endInclusive.year - startDate.year) * 12 +
            (endInclusive.month - startDate.month) +
            1;
        return List<_MutableBucket>.generate(monthCount, (i) {
          final monthStart = DateTime(startDate.year, startDate.month + i, 1);
          final nextMonthStart = DateTime(
            monthStart.year,
            monthStart.month + 1,
            1,
          );
          final bucketStart = monthStart.isBefore(startDate)
              ? startDate
              : monthStart;
          final bucketEndExclusive = nextMonthStart.isAfter(endExclusive)
              ? endExclusive
              : nextMonthStart;
          final bool showYearOnAxis =
              spansMultipleYears && (i == 0 || monthStart.month == 1);
          return _MutableBucket(
            start: bucketStart,
            endExclusive: bucketEndExclusive,
            axisLabel: showYearOnAxis
                ? _shortMonthYearFormat.format(monthStart)
                : _shortMonthFormat.format(monthStart),
            tooltipLabel: _monthFullYearFormat.format(monthStart),
          );
        }, growable: false);

      case ChartGranularity.quarterly:
        final int startQuarter = (startDate.month - 1) ~/ 3;
        final int endQuarter = (endInclusive.month - 1) ~/ 3;
        final int quarterCount =
            (endInclusive.year - startDate.year) * 4 +
            (endQuarter - startQuarter) +
            1;
        return List<_MutableBucket>.generate(quarterCount, (i) {
          final int totalQ = startQuarter + i;
          final int year = startDate.year + (totalQ ~/ 4);
          final int quarterIdx = totalQ % 4; // 0..3
          final int qStartMonth = quarterIdx * 3 + 1;
          final qStart = DateTime(year, qStartMonth, 1);
          final nextQStart = DateTime(year, qStartMonth + 3, 1);
          final bucketStart = qStart.isBefore(startDate) ? startDate : qStart;
          final bucketEndExclusive = nextQStart.isAfter(endExclusive)
              ? endExclusive
              : nextQStart;
          final String shortYr = (year % 100).toString().padLeft(2, '0');
          return _MutableBucket(
            start: bucketStart,
            endExclusive: bucketEndExclusive,
            axisLabel: "Q${quarterIdx + 1} '$shortYr",
            tooltipLabel: 'Q${quarterIdx + 1} $year',
          );
        }, growable: false);

      case ChartGranularity.yearly:
        final int yearCount = (endInclusive.year - startDate.year) + 1;
        return List<_MutableBucket>.generate(yearCount, (i) {
          final int year = startDate.year + i;
          final yStart = DateTime(year, 1, 1);
          final nextYStart = DateTime(year + 1, 1, 1);
          final bucketStart = yStart.isBefore(startDate) ? startDate : yStart;
          final bucketEndExclusive = nextYStart.isAfter(endExclusive)
              ? endExclusive
              : nextYStart;
          final String label = year.toString();
          return _MutableBucket(
            start: bucketStart,
            endExclusive: bucketEndExclusive,
            axisLabel: label,
            tooltipLabel: label,
          );
        }, growable: false);
    }
  }

  static String _formatWeeklyTooltip(
    DateTime start,
    DateTime endInclusive, {
    required bool spansMultipleYears,
  }) {
    if (start.year == endInclusive.year &&
        start.month == endInclusive.month &&
        start.day == endInclusive.day) {
      return spansMultipleYears
          ? _dayShortMonthYearFormat.format(start)
          : _dayShortMonthFormat.format(start);
    }
    if (start.year == endInclusive.year && start.month == endInclusive.month) {
      final String endFmt = spansMultipleYears
          ? _dayShortMonthYearFormat.format(endInclusive)
          : _dayShortMonthFormat.format(endInclusive);
      return '${start.day.toString().padLeft(2, '0')} - $endFmt';
    }
    final DateFormat fmt = spansMultipleYears
        ? _dayShortMonthYearFormat
        : _dayShortMonthFormat;
    return '${fmt.format(start)} - ${fmt.format(endInclusive)}';
  }

  static int _resolveBucketIndex({
    required DateTime saleDate,
    required DateTime startDate,
    required ChartGranularity granularity,
    required int bucketCount,
  }) {
    switch (granularity) {
      case ChartGranularity.hourly4:
        return (saleDate.hour ~/ 4).clamp(0, bucketCount - 1);
      case ChartGranularity.daily:
        return calendarDaysBetween(
          startDate,
          DateTime(saleDate.year, saleDate.month, saleDate.day),
        );
      case ChartGranularity.weekly:
        final int dayIndex = calendarDaysBetween(
          startDate,
          DateTime(saleDate.year, saleDate.month, saleDate.day),
        );
        return dayIndex ~/ 7;
      case ChartGranularity.monthly:
        return (saleDate.year - startDate.year) * 12 +
            (saleDate.month - startDate.month);
      case ChartGranularity.quarterly:
        final int startQ = (startDate.month - 1) ~/ 3;
        final int saleQ = (saleDate.month - 1) ~/ 3;
        return (saleDate.year - startDate.year) * 4 + (saleQ - startQ);
      case ChartGranularity.yearly:
        return saleDate.year - startDate.year;
    }
  }
}
