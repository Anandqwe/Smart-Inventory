import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/services/chart_aggregator.dart';
import 'package:smart_inventory/services/filters.dart';

class ChartFilterBar extends StatelessWidget {
  final GraphFilter selectedFilter;
  final DateTimeRange? customRange;
  final String? granularityLabel;
  final ValueChanged<GraphFilter> onFilterSelected;
  final ValueChanged<DateTimeRange> onCustomRangePicked;
  final EdgeInsetsGeometry padding;

  const ChartFilterBar({
    super.key,
    required this.selectedFilter,
    required this.customRange,
    required this.onFilterSelected,
    required this.onCustomRangePicked,
    this.granularityLabel,
    this.padding = EdgeInsets.zero,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final DateTimeRange initialRange =
        customRange ??
        DateTimeRange(
          start: DateTime(today.year, today.month, today.day - 6),
          end: today,
        );

    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today,
      initialDateRange: initialRange.end.isAfter(today)
          ? DateTimeRange(
              start: initialRange.start.isAfter(today)
                  ? today
                  : initialRange.start,
              end: today,
            )
          : initialRange,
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

    if (pickedRange == null) return;
    onCustomRangePicked(pickedRange);
  }

  Widget _buildChip(
    BuildContext context, {
    required String label,
    required GraphFilter filterValue,
    required IconData icon,
  }) {
    final isSelected = selectedFilter == filterValue;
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
      onSelected: (selected) async {
        if (filterValue == GraphFilter.custom) {
          await _pickCustomRange(context);
          return;
        }
        if (!selected) return;
        onFilterSelected(filterValue);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildChip(
                  context,
                  label: 'Today',
                  filterValue: GraphFilter.today,
                  icon: Icons.today_rounded,
                ),
                SizedBox(width: 2.w),
                _buildChip(
                  context,
                  label: 'Last 7 Days',
                  filterValue: GraphFilter.last7Days,
                  icon: Icons.date_range_rounded,
                ),
                SizedBox(width: 2.w),
                _buildChip(
                  context,
                  label: 'Custom',
                  filterValue: GraphFilter.custom,
                  icon: Icons.tune_rounded,
                ),
              ],
            ),
          ),
          if (selectedFilter == GraphFilter.custom && customRange != null) ...[
            SizedBox(height: 0.8.h),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _pickCustomRange(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 13.5.sp,
                          color: isDark ? Colors.white60 : Colors.grey[600],
                        ),
                        const SizedBox(width: 5),
                        Text(
                          ChartAggregator.formatRangeLabel(
                            customRange!.start,
                            customRange!.end,
                          ),
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            color: isDark ? Colors.white70 : Colors.grey[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.edit_rounded,
                          size: 13.sp,
                          color: colorScheme.primary,
                        ),
                      ],
                    ),
                    if (granularityLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          granularityLabel!,
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.primary,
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
    );
  }
}
