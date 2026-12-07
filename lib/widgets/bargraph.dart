import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart'; // Contains 'formatter'
import 'package:smart_inventory/services/chart_aggregator.dart';
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/chart_filter_bar.dart';

class ProfitBarChart extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const ProfitBarChart({super.key, required this.sales});

  @override
  State<ProfitBarChart> createState() => _ProfitBarChartState();
}

class _ProfitBarChartState extends State<ProfitBarChart> {
  GraphFilter _selectedFilter = GraphFilter.last7Days;
  DateTimeRange? _customRange;

  late ChartSeriesResult _series;

  @override
  void initState() {
    super.initState();
    _recomputeChartData();
  }

  @override
  void didUpdateWidget(covariant ProfitBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sales != oldWidget.sales) {
      _recomputeChartData();
    }
  }

  /// Pure computation (safe to call from initState, didUpdateWidget, or inside setState).
  void _recomputeChartData() {
    _series = ChartAggregator.aggregate(
      sales: widget.sales,
      filter: _selectedFilter,
      customRange: _customRange,
      kind: ChartKind.bar,
      includeCost: true,
    );
  }

  String _chartTitle() {
    switch (_selectedFilter) {
      case GraphFilter.today:
        return "Today's Performance";
      case GraphFilter.last7Days:
        return 'Weekly Performance';
      case GraphFilter.custom:
        return 'Performance Overview';
    }
  }

  Widget _buildLegendItem(String label, Color color, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5.sp,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : Colors.grey[700],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final Color revenueColor = isDark ? Colors.greenAccent : Colors.green;
    const Color costColor = Colors.orange;
    final double maxYValue = _series.maxBarValue <= 0
        ? 100.0
        : _series.maxBarValue * 1.35;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4.w, 1.2.h, 4.w, 0.6.h),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _chartTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17.sp,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildLegendItem('Rev', revenueColor, isDark),
                  const SizedBox(width: 10),
                  _buildLegendItem('Cost', costColor, isDark),
                ],
              ),
            ],
          ),
        ),
        ChartFilterBar(
          selectedFilter: _selectedFilter,
          customRange: _customRange,
          granularityLabel: _selectedFilter == GraphFilter.custom
              ? _series.granularityLabel
              : null,
          padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 0.5.h),
          onFilterSelected: (filter) {
            setState(() {
              _selectedFilter = filter;
              _recomputeChartData();
            });
          },
          onCustomRangePicked: (pickedRange) {
            setState(() {
              _customRange = pickedRange;
              _selectedFilter = GraphFilter.custom;
              _recomputeChartData();
            });
          },
        ),
        RepaintBoundary(
          child: Container(
            height: 250,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
            child: !_series.hasAnySale
                ? const Center(
                    child: Text(
                      'No sales data for this period',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final int bucketCount = _series.buckets.length;
                      final double availablePerGroup = math.max(
                        12.0,
                        (constraints.maxWidth - 20) / math.max(1, bucketCount),
                      );
                      final double barWidth = ((availablePerGroup * 0.50) / 2)
                          .clamp(4.0, 13.0);
                      final double barsSpace = barWidth >= 8.0 ? 3.0 : 2.0;
                      final int maxLabels = (constraints.maxWidth / 54)
                          .floor()
                          .clamp(3, 6);
                      final Set<int> visibleLabels =
                          ChartAggregator.visibleLabelIndices(
                            bucketCount,
                            maxLabels: maxLabels,
                          );

                      final bgRodColor = isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.grey[100];

                      return BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: maxYValue,
                          barTouchData: BarTouchData(
                            touchTooltipData: BarTouchTooltipData(
                              fitInsideHorizontally: true,
                              fitInsideVertically: true,
                              getTooltipColor: (group) => isDark
                                  ? const Color(0xFF333333)
                                  : Colors.grey.shade900,
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                    final String periodLabel =
                                        (groupIndex >= 0 &&
                                            groupIndex < bucketCount)
                                        ? _series
                                              .buckets[groupIndex]
                                              .tooltipLabel
                                        : '';
                                    final String metric = rodIndex == 0
                                        ? 'Revenue'
                                        : 'Cost';
                                    return BarTooltipItem(
                                      '$periodLabel\n$metric: ${formatter.format(rod.toY)}',
                                      TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5.sp,
                                      ),
                                    );
                                  },
                            ),
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 28,
                                getTitlesWidget: (value, meta) {
                                  final int index = value.toInt();
                                  if (!visibleLabels.contains(index) ||
                                      index < 0 ||
                                      index >= bucketCount) {
                                    return const SizedBox.shrink();
                                  }

                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8.0),
                                    child: Text(
                                      _series.buckets[index].axisLabel,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: TextStyle(
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                          ),
                          // Keep all grid and border lines disabled (no horizontal lines).
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          barGroups: List.generate(bucketCount, (index) {
                            final bucket = _series.buckets[index];
                            return BarChartGroupData(
                              x: index,
                              barsSpace: barsSpace,
                              barRods: [
                                BarChartRodData(
                                  toY: bucket.revenue,
                                  color: revenueColor,
                                  width: barWidth,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                  backDrawRodData: BackgroundBarChartRodData(
                                    show: true,
                                    toY: maxYValue,
                                    color: bgRodColor,
                                  ),
                                ),
                                BarChartRodData(
                                  toY: bucket.cost,
                                  color: costColor,
                                  width: barWidth,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                  backDrawRodData: BackgroundBarChartRodData(
                                    show: true,
                                    toY: maxYValue,
                                    color: bgRodColor,
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

// --- Profit Breakdown Section ---
class ProfitBreakdownWidget extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const ProfitBreakdownWidget({super.key, required this.sales});

  @override
  State<ProfitBreakdownWidget> createState() => _PeriodBreakdownWidgetState();
}

class _PeriodBreakdownWidgetState extends State<ProfitBreakdownWidget> {
  static final DateFormat _shortMonthFormat = DateFormat('MMM');

  BreakdownFilter _selectedFilter = BreakdownFilter.thisMonth;
  DateTimeRange? _customRange;

  double _periodRevenue = 0.0;
  double _periodCost = 0.0;
  double _periodNet = 0.0;
  double _todayNet = 0.0;

  @override
  void initState() {
    super.initState();
    _recomputeMetrics();
  }

  @override
  void didUpdateWidget(covariant ProfitBreakdownWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sales != oldWidget.sales) {
      _recomputeMetrics();
    }
  }

  /// Single-pass calculation for both selected period metrics and today's net profit.
  void _recomputeMetrics() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEndExclusive = DateTime(now.year, now.month, now.day + 1);

    DateTime startDate;
    DateTime endExclusive;

    switch (_selectedFilter) {
      case BreakdownFilter.thisMonth:
        startDate = DateTime(now.year, now.month, 1);
        endExclusive = DateTime(now.year, now.month + 1, 1);
        break;
      case BreakdownFilter.lastMonth:
        startDate = DateTime(now.year, now.month - 1, 1);
        endExclusive = DateTime(now.year, now.month, 1);
        break;
      case BreakdownFilter.thisYear:
        startDate = DateTime(now.year, 1, 1);
        endExclusive = DateTime(now.year + 1, 1, 1);
        break;
      case BreakdownFilter.custom:
        if (_customRange != null) {
          startDate = DateTime(
            _customRange!.start.year,
            _customRange!.start.month,
            _customRange!.start.day,
          );
          endExclusive = DateTime(
            _customRange!.end.year,
            _customRange!.end.month,
            _customRange!.end.day + 1,
          );
        } else {
          startDate = DateTime(now.year, now.month, 1);
          endExclusive = todayEndExclusive;
        }
        break;
    }

    double revenue = 0.0;
    double cost = 0.0;
    double todayRev = 0.0;
    double todayCost = 0.0;

    for (final sale in widget.sales) {
      final saleDate = ChartAggregator.parseDate(sale['date']);
      if (saleDate == null) continue;

      final bool inPeriod =
          !saleDate.isBefore(startDate) && saleDate.isBefore(endExclusive);
      final bool isToday =
          !saleDate.isBefore(todayStart) &&
          saleDate.isBefore(todayEndExclusive);

      if (!inPeriod && !isToday) continue;

      final double saleRev = ChartAggregator.parseDouble(sale['total']);
      final double saleCost = ChartAggregator.parseSaleCost(sale['items']);

      if (inPeriod) {
        revenue += saleRev;
        cost += saleCost;
      }
      if (isToday) {
        todayRev += saleRev;
        todayCost += saleCost;
      }
    }

    _periodRevenue = revenue;
    _periodCost = cost;
    _periodNet = revenue - cost;
    _todayNet = todayRev - todayCost;
  }

  Future<void> _selectCustomDateRange(BuildContext context) async {
    final now = DateTime.now();
    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange:
          _customRange ??
          DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: Colors.indigo),
          ),
          child: child!,
        );
      },
    );

    if (pickedRange != null && mounted) {
      setState(() {
        _customRange = pickedRange;
        _selectedFilter = BreakdownFilter.custom;
        _recomputeMetrics();
      });
    }
  }

  String _getFilterLabel() {
    switch (_selectedFilter) {
      case BreakdownFilter.thisMonth:
        return "This Month's";
      case BreakdownFilter.lastMonth:
        final now = DateTime.now();
        final lastMonth = DateTime(now.year, now.month - 1, 1);
        return "${_shortMonthFormat.format(lastMonth)}'s";
      case BreakdownFilter.thisYear:
        return "This Year's";
      case BreakdownFilter.custom:
        if (_customRange != null) {
          return ChartAggregator.formatRangeLabel(
            _customRange!.start,
            _customRange!.end,
          );
        }
        return 'Custom Range';
    }
  }

  Widget _buildPeriodTile(String label, double amount, {Color? customColor}) {
    final bool isLoss = amount < 0;
    final Color textColor = customColor ?? (isLoss ? Colors.red : Colors.green);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: textColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: textColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5.sp),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatter.format(amount),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16.5.sp,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownChip(
    String label,
    BreakdownFilter filterValue,
    IconData icon,
  ) {
    final isSelected = _selectedFilter == filterValue;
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
        fontSize: 15.sp,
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
      onSelected: (selected) async {
        if (filterValue == BreakdownFilter.custom) {
          await _selectCustomDateRange(context);
          return;
        }
        if (!selected) return;
        setState(() {
          _selectedFilter = filterValue;
          _recomputeMetrics();
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final String filterLabel = _getFilterLabel();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Profit Breakdown',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17.sp,
              color: colorScheme.onSurface,
            ),
          ),
          SizedBox(height: 1.h),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildBreakdownChip(
                  'This Month',
                  BreakdownFilter.thisMonth,
                  Icons.calendar_view_month_rounded,
                ),
                SizedBox(width: 2.w),
                _buildBreakdownChip(
                  'Last Month',
                  BreakdownFilter.lastMonth,
                  Icons.history_rounded,
                ),
                SizedBox(width: 2.w),
                _buildBreakdownChip(
                  'This Year',
                  BreakdownFilter.thisYear,
                  Icons.calendar_today_rounded,
                ),
                SizedBox(width: 2.w),
                _buildBreakdownChip(
                  'Custom',
                  BreakdownFilter.custom,
                  Icons.tune_rounded,
                ),
              ],
            ),
          ),
          if (_selectedFilter == BreakdownFilter.custom &&
              _customRange != null) ...[
            SizedBox(height: 0.6.h),
            Text(
              'Range: ${ChartAggregator.formatRangeLabel(_customRange!.start, _customRange!.end)}',
              style: TextStyle(
                fontSize: 13.5.sp,
                color: isDark ? Colors.white60 : Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildPeriodTile(
            _todayNet < 0 ? "Today's Loss" : "Today's Profit",
            _todayNet,
          ),
          _buildPeriodTile(
            '$filterLabel Revenue',
            _periodRevenue,
            customColor: Colors.blue.shade700,
          ),
          _buildPeriodTile(
            '$filterLabel Cost',
            _periodCost,
            customColor: Colors.orange.shade800,
          ),
          _buildPeriodTile(
            _periodNet < 0 ? '$filterLabel Loss' : '$filterLabel Profit',
            _periodNet,
          ),
        ],
      ),
    );
  }
}
