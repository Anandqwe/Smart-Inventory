import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart';
import 'package:smart_inventory/services/filters.dart';

class RevenueGraph extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const RevenueGraph({super.key, required this.sales});

  @override
  State<RevenueGraph> createState() => _RevenueGraphState();
}

class _RevenueGraphState extends State<RevenueGraph> {
  static final DateFormat _timeFormat = DateFormat('hh:mm a');
  static final DateFormat _dayMonthFormat = DateFormat('dd MMM');

  GraphFilter _selectedFilter = GraphFilter.today;
  DateTimeRange? _customRange;

  List<FlSpot> _spots = const [];
  List<DateTime> _spotDates = const [];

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

  double _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  /// Filters, parses once, sorts, and builds chart spots outside of `build()`.
  void _recomputeGraphData() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    DateTime? startDate;
    DateTime? endExclusive;

    switch (_selectedFilter) {
      case GraphFilter.today:
        startDate = today;
        endExclusive = tomorrow;
        break;
      case GraphFilter.last7Days:
        startDate = today.subtract(const Duration(days: 6));
        endExclusive = tomorrow;
        break;
      case GraphFilter.custom:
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
        }
        break;
    }

    final List<({DateTime date, double total})> parsedEntries = [];

    for (final sale in widget.sales) {
      final rawDate = sale['date'];
      if (rawDate == null) continue;

      final saleDate = DateTime.tryParse(rawDate.toString());
      if (saleDate == null) continue;

      if (startDate != null && saleDate.isBefore(startDate)) continue;
      if (endExclusive != null && !saleDate.isBefore(endExclusive)) continue;

      parsedEntries.add((date: saleDate, total: _parseDouble(sale['total'])));
    }

    parsedEntries.sort((a, b) => a.date.compareTo(b.date));

    final List<FlSpot> spots = List<FlSpot>.generate(
      parsedEntries.length,
      (i) => FlSpot(i.toDouble(), parsedEntries[i].total),
      growable: false,
    );
    final List<DateTime> spotDates = List<DateTime>.generate(
      parsedEntries.length,
      (i) => parsedEntries[i].date,
      growable: false,
    );

    _spots = spots;
    _spotDates = spotDates;
  }

  Widget _buildFilterChip(
    String label,
    GraphFilter filterValue,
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
        if (!selected) return;
        if (filterValue == GraphFilter.custom) {
          await _selectCustomDateRange(context);
        } else {
          setState(() {
            _selectedFilter = filterValue;
            _recomputeGraphData();
          });
        }
      },
    );
  }

  Future<void> _selectCustomDateRange(BuildContext context) async {
    final now = DateTime.now();
    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange:
          _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme
                .copyWith(primary: Colors.indigo),
          ),
          child: child!,
        );
      },
    );

    if (pickedRange == null) return;

    final int differenceInDays = pickedRange.end
        .difference(pickedRange.start)
        .inDays;

    if (differenceInDays >= 7) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Custom range cannot exceed a maximum of 7 days.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _customRange = pickedRange;
      _selectedFilter = GraphFilter.custom;
      _recomputeGraphData();
    });
  }

  String _getSpotLabel(DateTime date) {
    return _selectedFilter == GraphFilter.today
        ? _timeFormat.format(date)
        : _dayMonthFormat.format(date);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = isDark ? Colors.indigoAccent : Colors.indigo;

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 1.w, vertical: 0.5.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip(
                      'Today',
                      GraphFilter.today,
                      Icons.today_rounded,
                    ),
                    SizedBox(width: 2.w),
                    _buildFilterChip(
                      'Last 7 Days',
                      GraphFilter.last7Days,
                      Icons.date_range_rounded,
                    ),
                    SizedBox(width: 2.w),
                    _buildFilterChip(
                      'Custom',
                      GraphFilter.custom,
                      Icons.tune_rounded,
                    ),
                  ],
                ),
              ),
              if (_selectedFilter == GraphFilter.custom &&
                  _customRange != null) ...[
                SizedBox(height: 0.6.h),
                Text(
                  'Range: ${_dayMonthFormat.format(_customRange!.start)} - ${_dayMonthFormat.format(_customRange!.end)}',
                  style: TextStyle(
                    fontSize: 13.5.sp,
                    color: isDark ? Colors.white60 : Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        RepaintBoundary(
          child: Container(
            height: 200,
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
            child: _spots.isEmpty
                ? const Center(
                    child: Text(
                      'No sales data for this period',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      lineTouchData: LineTouchData(
                        getTouchedSpotIndicator: (barData, spotIndexes) {
                          return spotIndexes
                              .map(
                                (_) => const TouchedSpotIndicatorData(
                                  FlLine(color: Colors.transparent),
                                  FlDotData(show: false),
                                ),
                              )
                              .toList();
                        },
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) =>
                              isDark ? const Color(0xFF333333) : Colors.white,
                          getTooltipItems: (touchedBarSpots) {
                            return touchedBarSpots.map((barSpot) {
                              final int index = barSpot.x.toInt();
                              final String label =
                                  (index >= 0 && index < _spotDates.length)
                                  ? _getSpotLabel(_spotDates[index])
                                  : '';
                              return LineTooltipItem(
                                '$label\n${formatter.format(barSpot.y)}',
                                TextStyle(
                                  color: isDark ? Colors.white : Colors.indigo,
                                  fontWeight: FontWeight.bold,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: _spots,
                          isCurved: true,
                          preventCurveOverShooting: true,
                          color: lineColor,
                          barWidth: 3,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: lineColor.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}