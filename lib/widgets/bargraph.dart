import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart'; // Contains 'formatter'
import 'package:smart_inventory/services/filters.dart';

class _SalesMetricsHelper {
  static final DateFormat dayMonthFormat = DateFormat('dd/MM');
  static final DateFormat dayShortMonthFormat = DateFormat('dd MMM');
  static final DateFormat shortMonthFormat = DateFormat('MMM');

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
      final dynamic decoded =
      rawItems is String ? jsonDecode(rawItems) : rawItems;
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
}

class ProfitBarChart extends StatefulWidget {
  final List<Map<String, dynamic>> sales;

  const ProfitBarChart({super.key, required this.sales});

  @override
  State<ProfitBarChart> createState() => _ProfitBarChartState();
}

class _ProfitBarChartState extends State<ProfitBarChart> {
  GraphFilter _selectedFilter = GraphFilter.last7Days;
  DateTimeRange? _customRange;

  Map<String, Map<String, double>> _dailyData = {};
  List<String> _labels = const [];
  double _maxYValue = 100.0;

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
    final Map<String, Map<String, double>> dailyData = {};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime startDate;
    DateTime endExclusive;

    switch (_selectedFilter) {
      case GraphFilter.today:
        startDate = today;
        endExclusive = today.add(const Duration(days: 1));
        break;
      case GraphFilter.last7Days:
        startDate = today.subtract(const Duration(days: 6));
        endExclusive = today.add(const Duration(days: 1));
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
        } else {
          startDate = today.subtract(const Duration(days: 6));
          endExclusive = today.add(const Duration(days: 1));
        }
        break;
    }

    int totalDays = endExclusive.difference(startDate).inDays;
    if (totalDays <= 0) totalDays = 1;

    if (_selectedFilter == GraphFilter.today) {
      for (int i = 0; i < 24; i += 4) {
        final key = "${i.toString().padLeft(2, '0')}:00";
        dailyData[key] = {'rev': 0.0, 'cost': 0.0};
      }
    } else {
      for (int i = 0; i < totalDays; i++) {
        final d = startDate.add(Duration(days: i));
        final dateKey = _SalesMetricsHelper.dayMonthFormat.format(d);
        dailyData[dateKey] = {'rev': 0.0, 'cost': 0.0};
      }
    }

    for (final sale in widget.sales) {
      final saleDate = _SalesMetricsHelper.parseDate(sale['date']);
      if (saleDate == null) continue;

      if (!saleDate.isBefore(startDate) && saleDate.isBefore(endExclusive)) {
        final String key = _selectedFilter == GraphFilter.today
            ? "${((saleDate.hour ~/ 4) * 4).toString().padLeft(2, '0')}:00"
            : _SalesMetricsHelper.dayMonthFormat.format(saleDate);

        final bucket = dailyData[key];
        if (bucket != null) {
          bucket['rev'] =
              bucket['rev']! + _SalesMetricsHelper.parseDouble(sale['total']);
          bucket['cost'] =
              bucket['cost']! + _SalesMetricsHelper.parseSaleCost(sale['items']);
        }
      }
    }

    _dailyData = dailyData;
    _labels = dailyData.keys.toList(growable: false);
    _maxYValue = _calculateMaxY(dailyData);
  }

  double _calculateMaxY(Map<String, Map<String, double>> data) {
    double highestVal = 0.0;
    for (final d in data.values) {
      if (d['rev']! > highestVal) highestVal = d['rev']!;
      if (d['cost']! > highestVal) highestVal = d['cost']!;
    }
    return highestVal <= 0 ? 100.0 : highestVal * 1.4;
  }

  Future<void> _selectCustomDateRange(BuildContext context) async {
    final now = DateTime.now();
    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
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

    if (pickedRange == null) return;

    final int differenceInDays =
        pickedRange.end.difference(pickedRange.start).inDays;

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
      _recomputeChartData();
    });
  }

  Widget _buildFilterChip(String label, GraphFilter filterValue, IconData icon) {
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
            _recomputeChartData();
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    final double barWidth =
    _labels.length > 20 ? 4 : (_labels.length > 10 ? 7 : 12);
    final int labelStep = _labels.length > 15 ? (_labels.length ~/ 5) : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.h),
          child: Text(
            'Weekly Performance',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17.sp,
              color: colorScheme.onSurface,
            ),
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
                  'Range: ${_SalesMetricsHelper.dayShortMonthFormat.format(_customRange!.start)} - ${_SalesMetricsHelper.dayShortMonthFormat.format(_customRange!.end)}',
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
            height: 250,
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: _maxYValue,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (group) =>
                    isDark ? const Color(0xFF333333) : Colors.grey.shade900,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        "${rodIndex == 0 ? "Revenue" : "Cost"}\n${formatter.format(rod.toY)}",
                        TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.7.sp,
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
                      getTitlesWidget: (value, meta) {
                        final int index = value.toInt();
                        if (index < 0 || index >= _labels.length) {
                          return const SizedBox.shrink();
                        }
                        if (index % labelStep != 0 &&
                            index != _labels.length - 1) {
                          return const SizedBox.shrink();
                        }

                        return Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(
                            _labels[index],
                            style: TextStyle(
                              fontSize: 13.7.sp,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white70 : Colors.black87,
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
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(_labels.length, (index) {
                  final data = _dailyData[_labels[index]]!;
                  final bgRodColor = isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey[100];

                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: data['rev']!,
                        color: isDark ? Colors.greenAccent : Colors.green,
                        width: barWidth,
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: _maxYValue,
                          color: bgRodColor,
                        ),
                      ),
                      BarChartRodData(
                        toY: data['cost']!,
                        color: Colors.orange,
                        width: barWidth,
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
      final saleDate = _SalesMetricsHelper.parseDate(sale['date']);
      if (saleDate == null) continue;

      final bool inPeriod =
          !saleDate.isBefore(startDate) && saleDate.isBefore(endExclusive);
      final bool isToday =
          !saleDate.isBefore(todayStart) && saleDate.isBefore(todayEndExclusive);

      if (!inPeriod && !isToday) continue;

      final double saleRev = _SalesMetricsHelper.parseDouble(sale['total']);
      final double saleCost = _SalesMetricsHelper.parseSaleCost(sale['items']);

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
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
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
        return "${_SalesMetricsHelper.shortMonthFormat.format(lastMonth)}'s";
      case BreakdownFilter.thisYear:
        return "This Year's";
      case BreakdownFilter.custom:
        if (_customRange != null) {
          return '${_SalesMetricsHelper.dayMonthFormat.format(_customRange!.start)} - ${_SalesMetricsHelper.dayMonthFormat.format(_customRange!.end)}';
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
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15.5.sp,
              ),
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
        if (!selected) return;
        if (filterValue == BreakdownFilter.custom) {
          await _selectCustomDateRange(context);
        } else {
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
            Text(
              'Range: ${_SalesMetricsHelper.dayShortMonthFormat.format(_customRange!.start)} - ${_SalesMetricsHelper.dayShortMonthFormat.format(_customRange!.end)}',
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