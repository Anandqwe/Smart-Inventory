import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart';
import 'package:smart_inventory/services/chart_aggregator.dart';
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/chart_filter_bar.dart';

class RevenueGraph extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const RevenueGraph({super.key, required this.sales});

  @override
  State<RevenueGraph> createState() => _RevenueGraphState();
}

class _RevenueGraphState extends State<RevenueGraph> {
  GraphFilter _selectedFilter = GraphFilter.today;
  DateTimeRange? _customRange;

  late ChartSeriesResult _series;
  List<FlSpot> _spots = const [];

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

  /// Filters, aggregates, and builds chart spots outside of `build()`.
  void _recomputeGraphData() {
    _series = ChartAggregator.aggregate(
      sales: widget.sales,
      filter: _selectedFilter,
      customRange: _customRange,
      kind: ChartKind.line,
      includeCost: false,
    );

    if (!_series.hasAnySale) {
      _spots = const [];
      return;
    }

    _spots = List<FlSpot>.generate(
      _series.buckets.length,
      (i) => FlSpot(i.toDouble(), _series.buckets[i].revenue),
      growable: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = isDark ? Colors.indigoAccent : Colors.indigo;
    final double maxY = _series.maxRevenue <= 0
        ? 100.0
        : _series.maxRevenue * 1.25;
    final bool showStaticDots = _spots.length <= 14;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartFilterBar(
          selectedFilter: _selectedFilter,
          customRange: _customRange,
          granularityLabel: _selectedFilter == GraphFilter.custom
              ? _series.granularityLabel
              : null,
          padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.5.h),
          onFilterSelected: (filter) {
            setState(() {
              _selectedFilter = filter;
              _recomputeGraphData();
            });
          },
          onCustomRangePicked: (pickedRange) {
            setState(() {
              _customRange = pickedRange;
              _selectedFilter = GraphFilter.custom;
              _recomputeGraphData();
            });
          },
        ),
        RepaintBoundary(
          child: Container(
            height: 220,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: _spots.isEmpty
                ? const Center(
                    child: Text(
                      'No sales data for this period',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final int maxLabels = (constraints.maxWidth / 64)
                          .floor()
                          .clamp(3, 6);
                      final Set<int> visibleLabels =
                          ChartAggregator.visibleLabelIndices(
                            _series.buckets.length,
                            maxLabels: maxLabels,
                          );

                      return LineChart(
                        LineChartData(
                          minX: 0,
                          maxX: (_spots.length - 1).toDouble(),
                          minY: 0,
                          maxY: maxY,
                          lineTouchData: LineTouchData(
                            handleBuiltInTouches: true,
                            getTouchedSpotIndicator: (barData, spotIndexes) {
                              return spotIndexes
                                  .map(
                                    (_) => TouchedSpotIndicatorData(
                                      const FlLine(
                                        color: Colors.transparent,
                                        strokeWidth: 0,
                                      ),
                                      FlDotData(
                                        show: true,
                                        getDotPainter:
                                            (spot, percent, bar, index) =>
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
                                  final int index = barSpot.x.round();
                                  final String label =
                                      (index >= 0 &&
                                          index < _series.buckets.length)
                                      ? _series.buckets[index].tooltipLabel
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
                          // Keep all grid and border lines disabled (no horizontal lines).
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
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
                                interval: 1,
                                reservedSize: 28,
                                getTitlesWidget: (value, meta) {
                                  if ((value - value.roundToDouble()).abs() >
                                      0.01) {
                                    return const SizedBox.shrink();
                                  }
                                  final int index = value.round();
                                  if (!visibleLabels.contains(index) ||
                                      index < 0 ||
                                      index >= _series.buckets.length) {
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
                          lineBarsData: [
                            LineChartBarData(
                              spots: _spots,
                              isCurved: true,
                              preventCurveOverShooting: true,
                              color: lineColor,
                              barWidth: _spots.length > 15 ? 2.4 : 3.0,
                              dotData: FlDotData(show: showStaticDots),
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
