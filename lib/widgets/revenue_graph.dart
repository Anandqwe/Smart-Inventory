import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart';
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/chart_helpers.dart';

class RevenueGraph extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const RevenueGraph({super.key, required this.sales});

  @override
  State<RevenueGraph> createState() => _RevenueGraphState();
}

class _RevenueGraphState extends State<RevenueGraph> {
  GraphFilter _selectedFilter = GraphFilter.today;
  DateTimeRange? _customRange;

  List<ChartBucket> _buckets = const [];
  List<FlSpot> _spots = const [];
  String _granularityLabel = '4-hour view';
  double _maxYValue = 100.0;
  bool _hasAnySale = false;

  @override
  void initState() {
    super.initState();
    _recomputeGraphData();
  }

  @override
  void didUpdateWidget(covariant RevenueGraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sales != oldWidget.sales) {
      _recomputeGraphData();
    }
  }

  void _recomputeGraphData() {
    final result = ChartMetricsHelper.aggregateSales(
      sales: widget.sales,
      filter: _selectedFilter,
      customRange: _customRange,
      includeCost: false,
    );

    _buckets = result.buckets;
    _granularityLabel = result.granularityLabel;
    _hasAnySale = result.hasAnySale;

    if (!result.hasAnySale || result.buckets.isEmpty) {
      _spots = const [];
      _maxYValue = 100.0;
      return;
    }

    double maxRev = 0.0;
    _spots = List<FlSpot>.generate(result.buckets.length, (i) {
      final double rev = result.buckets[i].revenue;
      if (rev > maxRev) maxRev = rev;
      return FlSpot(i.toDouble(), rev);
    }, growable: false);

    _maxYValue = maxRev <= 0 ? 100.0 : maxRev * 1.18;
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
      _recomputeGraphData();
    });
  }

  void _onSelectPreset(GraphFilter filter) {
    if (_selectedFilter == filter) return;
    setState(() {
      _selectedFilter = filter;
      _recomputeGraphData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = isDark ? Colors.indigoAccent : Colors.indigo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.5.h),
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
            height: 215,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: !_hasAnySale || _spots.isEmpty
                ? const Center(
                    child: Text(
                      'No sales data for this period',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final double plotWidth = math.max(
                        constraints.maxWidth - 20,
                        160,
                      );
                      final Set<int> visibleLabels =
                          ChartMetricsHelper.computeVisibleLabelIndices(
                            _buckets.length,
                            plotWidth,
                            minLabelWidth: 52.0,
                          );

                      return LineChart(
                        LineChartData(
                          minY: 0,
                          maxY: _maxYValue,
                          lineTouchData: LineTouchData(
                            getTouchedSpotIndicator: (barData, spotIndexes) {
                              return spotIndexes
                                  .map(
                                    (_) => TouchedSpotIndicatorData(
                                      FlLine(
                                        color: lineColor.withValues(alpha: 0.3),
                                        strokeWidth: 1,
                                        dashArray: [4, 4],
                                      ),
                                      FlDotData(
                                        show: true,
                                        getDotPainter: (_, _, _, _) =>
                                            FlDotCirclePainter(
                                              radius: 5,
                                              color: lineColor,
                                              strokeWidth: 2,
                                              strokeColor: isDark
                                                  ? const Color(0xFF1E1E1E)
                                                  : Colors.white,
                                            ),
                                      ),
                                    ),
                                  )
                                  .toList();
                            },
                            touchTooltipData: LineTouchTooltipData(
                              fitInsideHorizontally: true,
                              fitInsideVertically: true,
                              getTooltipColor: (_) => isDark
                                  ? const Color(0xFF333333)
                                  : Colors.white,
                              getTooltipItems: (touchedBarSpots) {
                                return touchedBarSpots.map((barSpot) {
                                  final int index = barSpot.x.toInt();
                                  final String label =
                                      (index >= 0 && index < _buckets.length)
                                      ? _buckets[index].tooltipLabel
                                      : '';
                                  return LineTooltipItem(
                                    '$label\n${formatter.format(barSpot.y)}',
                                    TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : Colors.indigo,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5.sp,
                                    ),
                                  );
                                }).toList();
                              },
                            ),
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: _maxYValue / 4,
                            getDrawingHorizontalLine: (_) => FlLine(
                              color: (isDark ? Colors.white : Colors.indigo)
                                  .withValues(alpha: 0.08),
                              strokeWidth: 1,
                            ),
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 28,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  if (value != value.roundToDouble()) {
                                    return const SizedBox.shrink();
                                  }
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
                                            : Colors.indigo.shade700,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          lineBarsData: [
                            LineChartBarData(
                              spots: _spots,
                              isCurved: true,
                              preventCurveOverShooting: true,
                              color: lineColor,
                              barWidth: _buckets.length > 10 ? 2.5 : 3.0,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (_, _, _, _) =>
                                    FlDotCirclePainter(
                                      radius: _buckets.length > 10 ? 2.8 : 3.5,
                                      color: lineColor,
                                      strokeWidth: 1.5,
                                      strokeColor: isDark
                                          ? const Color(0xFF1E1E1E)
                                          : Colors.white,
                                    ),
                              ),
                              belowBarData: BarAreaData(
                                show: true,
                                color: lineColor.withValues(alpha: 0.12),
                              ),
                            ),
                          ],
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
