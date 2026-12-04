import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart'; // Contains 'formatter'
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/chart_helpers.dart';

class ProfitBarChart extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const ProfitBarChart({super.key, required this.sales});

  @override
  State<ProfitBarChart> createState() => _ProfitBarChartState();
}

class _ProfitBarChartState extends State<ProfitBarChart> {
  GraphFilter _selectedFilter = GraphFilter.last7Days;
  DateTimeRange? _customRange;

  List<ChartBucket> _buckets = const [];
  String _granularityLabel = 'Daily view';
  double _maxYValue = 100.0;
  bool _hasAnySale = false;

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
    final result = ChartMetricsHelper.aggregateSales(
      sales: widget.sales,
      filter: _selectedFilter,
      customRange: _customRange,
      includeCost: true,
    );

    _buckets = result.buckets;
    _granularityLabel = result.granularityLabel;
    _hasAnySale = result.hasAnySale;
    _maxYValue = _calculateMaxY(result.buckets);
  }

  double _calculateMaxY(List<ChartBucket> buckets) {
    double highestVal = 0.0;
    for (final b in buckets) {
      if (b.revenue > highestVal) highestVal = b.revenue;
      if (b.cost > highestVal) highestVal = b.cost;
    }
    return highestVal <= 0 ? 100.0 : highestVal * 1.25;
  }

  Future<void> _selectCustomDateRange(BuildContext context) async {
    final pickedRange = await ChartMetricsHelper.pickCustomDateRange(
      context,
      initialRange: _customRange,
    );

    if (pickedRange == null || !mounted) return;
    setState(() {
      _customRange = pickedRange;
      _selectedFilter = GraphFilter.custom;
      _recomputeChartData();
    });
  }

  void _onSelectPreset(GraphFilter filter) {
    if (_selectedFilter == filter) return;
    setState(() {
      _selectedFilter = filter;
      _recomputeChartData();
    });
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
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.sp,
            fontWeight: FontWeight.w500,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4.w, 1.2.h, 4.w, 0.8.h),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _chartTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.5.sp,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildLegendItem('Rev', revenueColor, isDark),
              const SizedBox(width: 10),
              _buildLegendItem('Cost', costColor, isDark),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 0.5.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChartMetricsHelper.buildFilterChip(
                      context: context,
                      label: 'Today',
                      isSelected: _selectedFilter == GraphFilter.today,
                      icon: Icons.today_rounded,
                      onTap: () => _onSelectPreset(GraphFilter.today),
                    ),
                    SizedBox(width: 2.w),
                    ChartMetricsHelper.buildFilterChip(
                      context: context,
                      label: 'Last 7 Days',
                      isSelected: _selectedFilter == GraphFilter.last7Days,
                      icon: Icons.date_range_rounded,
                      onTap: () => _onSelectPreset(GraphFilter.last7Days),
                    ),
                    SizedBox(width: 2.w),
                    ChartMetricsHelper.buildFilterChip(
                      context: context,
                      label: 'Custom',
                      isSelected: _selectedFilter == GraphFilter.custom,
                      icon: Icons.tune_rounded,
                      onTap: () => _selectCustomDateRange(context),
                    ),
                  ],
                ),
              ),
              if (_selectedFilter == GraphFilter.custom &&
                  _customRange != null) ...[
                SizedBox(height: 0.6.h),
                InkWell(
                  onTap: () => _selectCustomDateRange(context),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 13.sp,
                          color: isDark ? Colors.white60 : Colors.indigo,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${ChartMetricsHelper.formatRangeLabel(_customRange!)} • $_granularityLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5.sp,
                              color: isDark ? Colors.white70 : Colors.grey[700],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        RepaintBoundary(
          child: Container(
            height: 245,
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final int bucketCount = math.max(_buckets.length, 1);
                final double plotWidth = math.max(
                  constraints.maxWidth - 16,
                  160,
                );
                final double barsSpace = bucketCount > 10 ? 2.0 : 3.0;
                final double groupSlotWidth = plotWidth / bucketCount;
                final double barWidth = ((groupSlotWidth * 0.55 - barsSpace) / 2)
                    .clamp(4.0, 12.0);
                final Set<int> visibleLabels =
                    ChartMetricsHelper.computeVisibleLabelIndices(
                      _buckets.length,
                      plotWidth,
                      minLabelWidth: 50.0,
                    );

                final bgRodColor = isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey[200];

                return Stack(
                  alignment: Alignment.center,
                  children: [
                    BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        maxY: _maxYValue,
                        barTouchData: BarTouchData(
                          touchTooltipData: BarTouchTooltipData(
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipColor: (group) => isDark
                                ? const Color(0xFF333333)
                                : Colors.grey.shade900,
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              final String bucketLabel =
                                  (groupIndex >= 0 &&
                                      groupIndex < _buckets.length)
                                  ? '${_buckets[groupIndex].tooltipLabel}\n'
                                  : '';
                              final String series = rodIndex == 0
                                  ? 'Revenue'
                                  : 'Cost';
                              return BarTooltipItem(
                                '$bucketLabel$series: ${formatter.format(rod.toY)}',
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
                                if (index < 0 ||
                                    index >= _buckets.length ||
                                    !visibleLabels.contains(index)) {
                                  return const SizedBox.shrink();
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    _buckets[index].axisLabel,
                                    style: TextStyle(
                                      fontSize: 11.5.sp,
                                      fontWeight: FontWeight.w600,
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
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: _maxYValue / 4,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: (isDark ? Colors.white : Colors.grey)
                                .withValues(alpha: 0.1),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        barGroups: List.generate(_buckets.length, (index) {
                          final bucket = _buckets[index];
                          const radius = BorderRadius.vertical(
                            top: Radius.circular(4),
                          );

                          return BarChartGroupData(
                            x: index,
                            barsSpace: barsSpace,
                            barRods: [
                              BarChartRodData(
                                toY: bucket.revenue,
                                color: revenueColor,
                                width: barWidth,
                                borderRadius: radius,
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: _maxYValue,
                                  color: bgRodColor,
                                ),
                              ),
                              BarChartRodData(
                                toY: bucket.cost,
                                color: costColor,
                                width: barWidth,
                                borderRadius: radius,
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: _maxYValue,
                                  color: bgRodColor,
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                    if (!_hasAnySale)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.black : Colors.white)
                              .withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'No sales data for this period',
                          style: TextStyle(
                            fontSize: 12.5.sp,
                            color: isDark ? Colors.white70 : Colors.grey[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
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
    final todayEndExclusive = todayStart.add(const Duration(days: 1));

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
            _customRange!.end.day,
          ).add(const Duration(days: 1));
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
      final saleDate = ChartMetricsHelper.parseDate(sale['date']);
      if (saleDate == null) continue;

      final bool inPeriod =
          !saleDate.isBefore(startDate) && saleDate.isBefore(endExclusive);
      final bool isToday =
          !saleDate.isBefore(todayStart) &&
          saleDate.isBefore(todayEndExclusive);

      if (!inPeriod && !isToday) continue;

      final double saleRev = ChartMetricsHelper.parseDouble(sale['total']);
      final double saleCost = ChartMetricsHelper.parseSaleCost(sale['items']);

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
    final pickedRange = await ChartMetricsHelper.pickCustomDateRange(
      context,
      initialRange:
          _customRange ??
          DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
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
        return "${ChartMetricsHelper.shortMonth.format(lastMonth)}'s";
      case BreakdownFilter.thisYear:
        return "This Year's";
      case BreakdownFilter.custom:
        if (_customRange != null) {
          return '${ChartMetricsHelper.daySlashMonth.format(_customRange!.start)} - ${ChartMetricsHelper.daySlashMonth.format(_customRange!.end)}';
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
    return ChartMetricsHelper.buildFilterChip(
      context: context,
      label: label,
      isSelected: _selectedFilter == filterValue,
      icon: icon,
      onTap: () async {
        if (filterValue == BreakdownFilter.custom) {
          await _selectCustomDateRange(context);
        } else if (_selectedFilter != filterValue) {
          setState(() {
            _selectedFilter = filterValue;
            _recomputeMetrics();
          });
        }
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
            InkWell(
              onTap: () => _selectCustomDateRange(context),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'Range: ${ChartMetricsHelper.formatRangeLabel(_customRange!)}',
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: isDark ? Colors.white60 : Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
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
