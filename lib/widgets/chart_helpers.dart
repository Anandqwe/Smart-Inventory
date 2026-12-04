import 'dart:convert';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/services/filters.dart';

class ChartBucket {
  final String axisLabel;
  final String tooltipLabel;
  double revenue;
  double cost;

  ChartBucket({
    required this.axisLabel,
    required this.tooltipLabel,
    this.revenue = 0.0,
    this.cost = 0.0,
  });
}

class ChartAggregationResult {
  final List<ChartBucket> buckets;
  final String granularityLabel;
  final bool hasAnySale;

  const ChartAggregationResult({
    required this.buckets,
    required this.granularityLabel,
    required this.hasAnySale,
  });
}

class ChartMetricsHelper {
  static final DateFormat daySlashMonth = DateFormat('dd/MM');
  static final DateFormat dayShortMonth = DateFormat('dd MMM');
  static final DateFormat dayShortMonthYear = DateFormat('dd MMM yyyy');
  static final DateFormat shortMonth = DateFormat('MMM');
  static final DateFormat shortMonthYear = DateFormat('MMM yyyy');

  static DateTime? parseDate(dynamic rawDate) {
    if (rawDate == null) return null;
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

  static String formatRangeLabel(DateTimeRange range) {
    final bool sameYear = range.start.year == range.end.year;
    final bool isCurrentYear = sameYear && range.start.year == DateTime.now().year;
    final fmt = isCurrentYear ? dayShortMonth : dayShortMonthYear;
    return '${fmt.format(range.start)} - ${fmt.format(range.end)}';
  }

  static Future<DateTimeRange?> pickCustomDateRange(
    BuildContext context, {
    DateTimeRange? initialRange,
  }) async {
    final now = DateTime.now();
    final firstAllowed = DateTime(2020);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    DateTimeRange effectiveInitial =
        initialRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day)
              .subtract(const Duration(days: 6)),
          end: DateTime(now.year, now.month, now.day),
        );

    DateTime clampedStart = effectiveInitial.start.isBefore(firstAllowed)
        ? firstAllowed
        : effectiveInitial.start;
    DateTime clampedEnd = effectiveInitial.end.isAfter(todayEnd)
        ? DateTime(now.year, now.month, now.day)
        : effectiveInitial.end;
    if (clampedStart.isAfter(clampedEnd)) {
      clampedStart = clampedEnd;
    }

    return showDateRangePicker(
      context: context,
      firstDate: firstAllowed,
      lastDate: now,
      initialDateRange: DateTimeRange(start: clampedStart, end: clampedEnd),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: Colors.indigo,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  /// Aggregates sales into mobile-friendly buckets across any date span
  /// (1 day intraday, up to 2 weeks daily, up to 3 months multi-day/weekly,
  /// up to ~14 months monthly, up to 4 years quarterly, and yearly beyond).
  static ChartAggregationResult aggregateSales({
    required List<Map<String, dynamic>> sales,
    required GraphFilter filter,
    DateTimeRange? customRange,
    bool includeCost = false,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final DateTime startDate;
    final DateTime endExclusive;

    switch (filter) {
      case GraphFilter.today:
        startDate = today;
        endExclusive = today.add(const Duration(days: 1));
        break;
      case GraphFilter.last7Days:
        startDate = today.subtract(const Duration(days: 6));
        endExclusive = today.add(const Duration(days: 1));
        break;
      case GraphFilter.custom:
        if (customRange != null) {
          startDate = DateTime(
            customRange.start.year,
            customRange.start.month,
            customRange.start.day,
          );
          endExclusive = DateTime(
            customRange.end.year,
            customRange.end.month,
            customRange.end.day,
          ).add(const Duration(days: 1));
        } else {
          startDate = today.subtract(const Duration(days: 6));
          endExclusive = today.add(const Duration(days: 1));
        }
        break;
    }

    int totalDays = DateTime.utc(
      endExclusive.year,
      endExclusive.month,
      endExclusive.day,
    ).difference(
      DateTime.utc(startDate.year, startDate.month, startDate.day),
    ).inDays;
    if (totalDays <= 0) totalDays = 1;

    final DateTime lastInclusive = endExclusive.subtract(const Duration(days: 1));
    final bool spansMultipleYears = startDate.year != lastInclusive.year;

    final List<ChartBucket> buckets;
    final String granularityLabel;
    final int Function(DateTime saleDate) bucketIndexForSale;

    if (filter == GraphFilter.today || totalDays == 1) {
      const int totalSlots = 6;
      const int hoursPerSlot = 4;
      granularityLabel = '4-hour view';
      buckets = List<ChartBucket>.generate(totalSlots, (i) {
        final int startHour = i * hoursPerSlot;
        final int endHour = startHour + hoursPerSlot;
        final String startStr = '${startHour.toString().padLeft(2, '0')}:00';
        final String endStr = '${endHour.toString().padLeft(2, '0')}:00';
        return ChartBucket(
          axisLabel: startStr,
          tooltipLabel: '$startStr-$endStr',
        );
      }, growable: false);
      bucketIndexForSale = (saleDate) => (saleDate.hour ~/ hoursPerSlot).clamp(0, totalSlots - 1);
    } else if (totalDays <= 14) {
      granularityLabel = 'Daily view';
      buckets = List<ChartBucket>.generate(totalDays, (i) {
        final d = DateTime(startDate.year, startDate.month, startDate.day + i);
        return ChartBucket(
          axisLabel: daySlashMonth.format(d),
          tooltipLabel: spansMultipleYears
              ? dayShortMonthYear.format(d)
              : dayShortMonth.format(d),
        );
      }, growable: false);
      bucketIndexForSale = (saleDate) => DateTime.utc(
        saleDate.year,
        saleDate.month,
        saleDate.day,
      ).difference(
        DateTime.utc(startDate.year, startDate.month, startDate.day),
      ).inDays;
    } else if (totalDays <= 92) {
      final int stepDays = totalDays <= 21 ? 3 : (totalDays <= 45 ? 5 : 7);
      final int bucketCount = (totalDays / stepDays).round().clamp(4, 13);
      granularityLabel = totalDays <= 45 ? 'Multi-day view' : 'Weekly view';

      buckets = List<ChartBucket>.generate(bucketCount, (b) {
        final int bStartOffset = (b * totalDays) ~/ bucketCount;
        final int bEndOffset = ((b + 1) * totalDays) ~/ bucketCount - 1;
        final bStart = DateTime(
          startDate.year,
          startDate.month,
          startDate.day + bStartOffset,
        );
        final bEnd = DateTime(
          startDate.year,
          startDate.month,
          startDate.day + bEndOffset,
        );
        final fmt = spansMultipleYears ? dayShortMonthYear : dayShortMonth;
        final String tooltip = bStart == bEnd
            ? fmt.format(bStart)
            : '${dayShortMonth.format(bStart)} - ${fmt.format(bEnd)}';
        return ChartBucket(
          axisLabel: daySlashMonth.format(bStart),
          tooltipLabel: tooltip,
        );
      }, growable: false);

      bucketIndexForSale = (saleDate) {
        final int dayOffset = DateTime.utc(
          saleDate.year,
          saleDate.month,
          saleDate.day,
        ).difference(
          DateTime.utc(startDate.year, startDate.month, startDate.day),
        ).inDays;
        return ((dayOffset + 1) * bucketCount - 1) ~/ totalDays;
      };
    } else {
      final DateTime firstMonth = DateTime(startDate.year, startDate.month, 1);
      final int monthCount =
          (lastInclusive.year - firstMonth.year) * 12 +
          (lastInclusive.month - firstMonth.month) +
          1;

      if (monthCount <= 14) {
        granularityLabel = 'Monthly view';
        buckets = List<ChartBucket>.generate(monthCount, (m) {
          final mDate = DateTime(firstMonth.year, firstMonth.month + m, 1);
          final String shortYr = (mDate.year % 100).toString().padLeft(2, '0');
          return ChartBucket(
            axisLabel: spansMultipleYears
                ? "${shortMonth.format(mDate)} '$shortYr"
                : shortMonth.format(mDate),
            tooltipLabel: shortMonthYear.format(mDate),
          );
        }, growable: false);

        bucketIndexForSale = (saleDate) =>
            (saleDate.year - firstMonth.year) * 12 +
            (saleDate.month - firstMonth.month);
      } else {
        final int startQ = (startDate.month - 1) ~/ 3;
        final int lastQ = (lastInclusive.month - 1) ~/ 3;
        final int quarterCount =
            (lastInclusive.year - startDate.year) * 4 + (lastQ - startQ) + 1;

        if (quarterCount <= 16) {
          granularityLabel = 'Quarterly view';
          buckets = List<ChartBucket>.generate(quarterCount, (q) {
            final int absQ = startQ + q;
            final int qYear = startDate.year + (absQ ~/ 4);
            final int qNum = (absQ % 4) + 1;
            final String shortYr = (qYear % 100).toString().padLeft(2, '0');
            return ChartBucket(
              axisLabel: "Q$qNum '$shortYr",
              tooltipLabel: 'Q$qNum $qYear',
            );
          }, growable: false);

          bucketIndexForSale = (saleDate) =>
              (saleDate.year - startDate.year) * 4 +
              ((saleDate.month - 1) ~/ 3) -
              startQ;
        } else {
          granularityLabel = 'Yearly view';
          final int yearCount = lastInclusive.year - startDate.year + 1;
          buckets = List<ChartBucket>.generate(yearCount, (y) {
            final int yr = startDate.year + y;
            return ChartBucket(
              axisLabel: '$yr',
              tooltipLabel: '$yr',
            );
          }, growable: false);

          bucketIndexForSale = (saleDate) => saleDate.year - startDate.year;
        }
      }
    }

    bool hasAnySale = false;
    for (final sale in sales) {
      final saleDate = parseDate(sale['date']);
      if (saleDate == null) continue;
      if (saleDate.isBefore(startDate) || !saleDate.isBefore(endExclusive)) {
        continue;
      }

      final int idx = bucketIndexForSale(saleDate);
      if (idx >= 0 && idx < buckets.length) {
        buckets[idx].revenue += parseDouble(sale['total']);
        if (includeCost) {
          buckets[idx].cost += parseSaleCost(sale['items']);
        }
        hasAnySale = true;
      }
    }

    return ChartAggregationResult(
      buckets: buckets,
      granularityLabel: granularityLabel,
      hasAnySale: hasAnySale,
    );
  }

  /// Picks evenly spaced x-axis label indices that never collide on mobile screens.
  static Set<int> computeVisibleLabelIndices(
    int count,
    double availableWidth, {
    double minLabelWidth = 48.0,
  }) {
    if (count <= 0) return const {};
    if (count == 1) return const {0};

    final double safeWidth = math.max(availableWidth, minLabelWidth * 2);
    final int maxLabels = (safeWidth / minLabelWidth).floor().clamp(2, 6);
    if (count <= maxLabels) {
      return {for (int i = 0; i < count; i++) i};
    }

    final double slotWidth = safeWidth / count;
    final int minSlotGap = (minLabelWidth / slotWidth).ceil().clamp(1, count - 1);
    final int maxByGap = ((count - 1) ~/ minSlotGap) + 1;
    final int targetCount = math.min(maxLabels, maxByGap).clamp(2, count);

    final Set<int> indices = {};
    for (int k = 0; k < targetCount; k++) {
      indices.add(((k * (count - 1)) / (targetCount - 1)).round());
    }
    return indices;
  }

  static Widget buildFilterChip({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ChoiceChip(
      label: Text(label),
      avatar: Icon(
        icon,
        size: 16.sp,
        color: isSelected
            ? colorScheme.primary
            : (isDark ? Colors.white70 : Colors.grey[700]),
      ),
      selected: isSelected,
      selectedColor: colorScheme.primary.withValues(alpha: 0.15),
      backgroundColor: Theme.of(context).cardColor,
      labelStyle: TextStyle(
        fontSize: 14.5.sp,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected
            ? colorScheme.primary
            : (isDark ? Colors.white70 : Colors.grey[800]),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isSelected
              ? colorScheme.primary
              : (isDark ? Colors.white12 : Colors.grey.shade300),
        ),
      ),
      onSelected: (_) => onTap(),
    );
  }
}
