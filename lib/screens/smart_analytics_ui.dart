import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/services/smart_restock_model.dart';
import '../services/analytics_sync_service.dart';

class SmartRestockAnalyticsPage extends StatefulWidget {
  const SmartRestockAnalyticsPage({super.key});

  @override
  State<SmartRestockAnalyticsPage> createState() =>
      _SmartRestockAnalyticsPageState();
}

class _SmartRestockAnalyticsPageState extends State<SmartRestockAnalyticsPage> {
  late Future<SmartRestockResponse?> _analysisFuture;
  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _analysisFuture = _fetchAnalysisData();
  }

  Future<SmartRestockResponse?> _fetchAnalysisData({
    bool forceRefresh = false,
  }) {
    return AnalyticsSyncService.instance.getAnalytics(
      forceRefresh: forceRefresh,
    );
  }

  /// Call this from Pull-to-Refresh (RefreshIndicator)
  Future<void> _reloadAnalysisData() async {
    final future = _fetchAnalysisData(forceRefresh: true);
    if (!mounted) return;
    setState(() {
      _analysisFuture = future;
    });
    try {
      await future;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SmartRestockAnalyticsPage: Refresh failed: $e');
      }
    }
  }

  void _showCrossSellingSummaryModal(
      BuildContext context,
      List<AssociationRule> rules,
      ) {
    if (rules.isEmpty) return;

    final double avgConfidence =
        rules.fold(0.0, (sum, r) => sum + r.confidence) / rules.length;
    final double avgLift =
        rules.fold(0.0, (sum, r) => sum + r.lift) / rules.length;

    // Adaptive threshold: at least 50% confidence (or above the dataset's average)
    // and lift >= 1.15 so strong combos adapt to the current dataset size.
    final double strongConfThreshold = avgConfidence.clamp(0.50, 0.85);
    const double strongLiftThreshold = 1.15;

    final List<AssociationRule> strongMatches =
    rules
        .where(
          (r) =>
      r.confidence >= strongConfThreshold &&
          r.lift >= strongLiftThreshold,
    )
        .toList()
      ..sort((a, b) {
        final confCompare = b.confidence.compareTo(a.confidence);
        return confCompare != 0 ? confCompare : b.lift.compareTo(a.lift);
      });

    final String confThresholdLabel =
        '${(strongConfThreshold * 100).toStringAsFixed(0)}%';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) {
        final isDark = Theme.of(modalCtx).brightness == Brightness.dark;
        final colorScheme = Theme.of(modalCtx).colorScheme;

        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (sheetCtx, scrollController) {
            return Padding(
              padding: EdgeInsets.all(6.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Cross-Selling Aggregate Insights',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16.sp,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                  const Divider(),
                  SizedBox(height: 1.h),
                  _buildSummaryRow(
                    sheetCtx,
                    Icons.rule_rounded,
                    'Total Mined Rules',
                    '${rules.length} active patterns',
                  ),
                  SizedBox(height: 1.5.h),
                  _buildSummaryRow(
                    sheetCtx,
                    Icons.star_rounded,
                    'Strong Combos (≥ $confThresholdLabel)',
                    '${strongMatches.length} pairs found',
                  ),
                  SizedBox(height: 1.5.h),
                  _buildSummaryRow(
                    sheetCtx,
                    Icons.analytics_rounded,
                    'Average Confidence',
                    '${(avgConfidence * 100).toStringAsFixed(1)}%',
                  ),
                  SizedBox(height: 1.5.h),
                  _buildSummaryRow(
                    sheetCtx,
                    Icons.trending_up_rounded,
                    'Average Lift Score',
                    avgLift.toStringAsFixed(2),
                  ),
                  SizedBox(height: 2.5.h),
                  Text(
                    'Strong Match Pairs (${strongMatches.length})',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.sp,
                      color: isDark
                          ? Colors.amber.shade300
                          : Colors.amber.shade900,
                    ),
                  ),
                  SizedBox(height: 1.h),
                  Expanded(
                    child: strongMatches.isEmpty
                        ? Center(
                      child: Text(
                        'No pairs above $confThresholdLabel confidence and ${strongLiftThreshold.toStringAsFixed(2)} lift.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 13.sp,
                        ),
                      ),
                    )
                        : ListView.builder(
                      controller: scrollController,
                      itemCount: strongMatches.length,
                      itemBuilder: (_, index) {
                        final rule = strongMatches[index];
                        return Container(
                          key: ValueKey('strong_$index'),
                          margin: EdgeInsets.only(bottom: 1.h),
                          padding: EdgeInsets.all(3.w),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(
                              alpha: isDark ? 0.14 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.amber.shade700
                                  : Colors.amber.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.star_rounded,
                                color: isDark
                                    ? Colors.amber.shade400
                                    : Colors.amber.shade800,
                                size: 20.sp,
                              ),
                              SizedBox(width: 3.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${rule.antecedents.join(', ')} ➔ ${rule.consequents.join(', ')}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.sp,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    SizedBox(height: 0.3.h),
                                    Text(
                                      'Confidence: ${(rule.confidence * 100).toStringAsFixed(1)}%  •  Lift: ${rule.lift.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        color:
                                        colorScheme.onSurfaceVariant,
                                        fontSize: 12.5.sp,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSummaryRow(
      BuildContext context,
      IconData icon,
      String title,
      String value,
      ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Icon(
          icon,
          size: 21.sp,
          color: isDark ? colorScheme.primary : Colors.indigo,
        ),
        SizedBox(width: 3.w),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 15.sp,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14.sp,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: isDark ? colorScheme.surface : Colors.grey.shade50,
        appBar: AppBar(
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'Smart Restock & Analytics',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            indicatorColor: isDark ? colorScheme.secondary : Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
            tabs: [
              Tab(
                icon: Icon(Icons.inventory_2_rounded, size: 20.sp),
                text: 'Restock Forecasts',
              ),
              Tab(
                icon: Icon(Icons.hub_rounded, size: 20.sp),
                text: 'Cross-Selling',
              ),
            ],
          ),
        ),
        body: FutureBuilder<SmartRestockResponse?>(
          future: _analysisFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const _AnalyticsLoadingView();
            }

            if (snapshot.hasError || snapshot.data == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 36.sp,
                        color: colorScheme.error,
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        'Unable to load analytics data. Please try again in 60 seconds.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 19.sp,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      SizedBox(height: 1.h),
                      FilledButton.icon(
                        onPressed: _reloadAnalysisData,
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? colorScheme.surfaceBright
                              : Colors.indigo,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry Connection'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final data = snapshot.data!;
            final int reorderCount = data.predictions
                .where((i) => i.needsReorder)
                .length;

            final List<InventoryPrediction> filteredPredictions = data
                .predictions
                .where((item) {
              if (_selectedFilter == 'Needs Reorder') {
                return item.needsReorder;
              }
              if (_selectedFilter == 'Optimal') return !item.needsReorder;
              return true;
            })
                .toList();

            return TabBarView(
              children: [
                // Tab 1: Restock Forecasts
                Column(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4.w,
                        vertical: 1.5.h,
                      ),
                      color: isDark
                          ? colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.3,
                      )
                          : Colors.white,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            FilterChip(
                              label: Text(
                                'All (${data.predictions.length})',
                                style: TextStyle(fontSize: 15.sp),
                              ),
                              selected: _selectedFilter == 'All',
                              onSelected: (_) =>
                                  setState(() => _selectedFilter = 'All'),
                            ),
                            SizedBox(width: 2.w),
                            FilterChip(
                              label: Text(
                                'Needs Reorder ($reorderCount)',
                                style: TextStyle(fontSize: 15.sp),
                              ),
                              selected: _selectedFilter == 'Needs Reorder',
                              selectedColor: isDark
                                  ? Colors.red.withValues(alpha: 0.25)
                                  : Colors.red.shade100,
                              labelStyle: TextStyle(
                                color: _selectedFilter == 'Needs Reorder'
                                    ? (isDark
                                    ? Colors.red.shade200
                                    : Colors.red.shade900)
                                    : null,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) => setState(
                                    () => _selectedFilter = 'Needs Reorder',
                              ),
                            ),
                            SizedBox(width: 2.w),
                            FilterChip(
                              label: Text(
                                'Optimal',
                                style: TextStyle(fontSize: 15.sp),
                              ),
                              selected: _selectedFilter == 'Optimal',
                              selectedColor: isDark
                                  ? Colors.green.withValues(alpha: 0.25)
                                  : Colors.green.shade100,
                              labelStyle: TextStyle(
                                color: _selectedFilter == 'Optimal'
                                    ? (isDark
                                    ? Colors.green.shade200
                                    : Colors.green.shade900)
                                    : null,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) =>
                                  setState(() => _selectedFilter = 'Optimal'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 0.2.h, thickness: 0.15.h),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _reloadAnalysisData,
                        child: filteredPredictions.isEmpty
                            ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(height: 20.h),
                            const Center(
                              child: Text(
                                'No items match this filter criteria.',
                              ),
                            ),
                          ],
                        )
                            : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.all(4.w),
                          itemCount: filteredPredictions.length,
                          itemBuilder: (_, index) {
                            final item = filteredPredictions[index];
                            final isReorder = item.needsReorder;
                            final Color statusColor = isReorder
                                ? (isDark
                                ? Colors.red.shade300
                                : Colors.red.shade700)
                                : (isDark
                                ? Colors.green.shade300
                                : Colors.green.shade700);
                            final Color statusBg = isReorder
                                ? (isDark
                                ? Colors.red.withValues(alpha: 0.18)
                                : Colors.red.shade50)
                                : (isDark
                                ? Colors.green.withValues(
                              alpha: 0.18,
                            )
                                : Colors.green.shade50);

                            return Container(
                              key: ValueKey('pred_${item.productId}'),
                              margin: EdgeInsets.only(bottom: 1.5.h),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? colorScheme.surfaceContainer
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isReorder
                                      ? (isDark
                                      ? Colors.red.shade700
                                      .withValues(alpha: 0.5)
                                      : Colors.red.shade200)
                                      : colorScheme.outlineVariant
                                      .withValues(alpha: 0.5),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: 0.02,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(4.w),
                                child: Row(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: EdgeInsets.all(2.5.w),
                                      decoration: BoxDecoration(
                                        color: statusBg,
                                        borderRadius:
                                        BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        isReorder
                                            ? Icons.warning_amber_rounded
                                            : Icons
                                            .check_circle_outline_rounded,
                                        color: statusColor,
                                        size: 20.sp,
                                      ),
                                    ),
                                    SizedBox(width: 3.w),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.productName,
                                            maxLines: 2,
                                            overflow:
                                            TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 17.sp,
                                            ),
                                          ),
                                          SizedBox(height: 0.5.h),
                                          Text(
                                            'Current Stock: ${item.currentStock} units  •  Velocity: ~${item.dailyVelocity.toStringAsFixed(1)}/day',
                                            style: TextStyle(
                                              color: colorScheme
                                                  .onSurfaceVariant,
                                              fontSize: 14.2.sp,
                                            ),
                                          ),
                                          SizedBox(height: 0.3.h),
                                          Text(
                                            'Estimated Stockout: ${item.daysRemaining} days remaining',
                                            style: TextStyle(
                                              color:
                                              item.daysRemaining <= 3
                                                  ? statusColor
                                                  : colorScheme
                                                  .onSurfaceVariant,
                                              fontSize: 12.9.sp,
                                              fontWeight:
                                              item.daysRemaining <= 3
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 2.w),
                                    Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.end,
                                      children: [
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 2.5.w,
                                            vertical: 0.5.h,
                                          ),
                                          decoration: BoxDecoration(
                                            color: statusBg,
                                            borderRadius:
                                            BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            item.status,
                                            style: TextStyle(
                                              color: statusColor,
                                              fontSize: 13.sp,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (isReorder) ...[
                                          SizedBox(height: 1.h),
                                          Text(
                                            'Order +${item.recommendedOrderQty}',
                                            style: TextStyle(
                                              color: isDark
                                                  ? Colors.red.shade300
                                                  : Colors.red.shade900,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15.sp,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                // Tab 2: Cross-Selling (Apriori Rules)
                Stack(
                  children: [
                    RefreshIndicator(
                      onRefresh: _reloadAnalysisData,
                      child: data.associationRules.isEmpty
                          ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(height: 25.h),
                          const Center(
                            child: Text(
                              'No strong association patterns mined yet.',
                            ),
                          ),
                        ],
                      )
                          : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(4.w, 4.w, 4.w, 10.h),
                        itemCount: data.associationRules.length,
                        itemBuilder: (_, index) {
                          final rule = data.associationRules[index];
                          return Container(
                            key: ValueKey('rule_$index'),
                            margin: EdgeInsets.only(bottom: 1.5.h),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? colorScheme.surfaceContainer
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: 0.02,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(4.w),
                              child: Row(
                                children: [
                                  Container(
                                    padding: EdgeInsets.all(3.w),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primaryContainer
                                          .withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(
                                        12,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.link_rounded,
                                      color: colorScheme.primary,
                                      size: 20.sp,
                                    ),
                                  ),
                                  SizedBox(width: 3.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'If buying: ${rule.antecedents.join(', ')}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15.sp,
                                          ),
                                        ),
                                        SizedBox(height: 0.3.h),
                                        Text(
                                          'Also buys: ${rule.consequents.join(', ')}',
                                          style: TextStyle(
                                            color: colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14.5.sp,
                                          ),
                                        ),
                                        SizedBox(height: 0.8.h),
                                        Row(
                                          children: [
                                            Text(
                                              'Confidence: ${(rule.confidence * 100).toStringAsFixed(0)}%',
                                              style: TextStyle(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 14.5.sp,
                                              ),
                                            ),
                                            SizedBox(width: 3.w),
                                            Text(
                                              'Lift: ${rule.lift.toStringAsFixed(2)}',
                                              style: TextStyle(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 14.5.sp,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (data.associationRules.isNotEmpty)
                      Positioned(
                        bottom: 2.h,
                        right: 4.w,
                        child: FloatingActionButton.extended(
                          onPressed: () => _showCrossSellingSummaryModal(
                            context,
                            data.associationRules,
                          ),
                          backgroundColor: isDark
                              ? colorScheme.surfaceBright
                              : Colors.indigo,
                          foregroundColor: Colors.white,
                          icon: const Icon(Icons.insights_rounded),
                          label: const Text('Summary Stats'),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AnalyticsLoadingView extends StatefulWidget {
  const _AnalyticsLoadingView();

  @override
  State<_AnalyticsLoadingView> createState() => _AnalyticsLoadingViewState();
}

class _AnalyticsLoadingViewState extends State<_AnalyticsLoadingView> {
  bool _isColdStart = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _isColdStart = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            SizedBox(height: 2.5.h),
            Text(
              _isColdStart
                  ? 'Waking up analytics server...'
                  : 'Analyzing inventory...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16.sp,
                color: colorScheme.onSurface,
              ),
            ),
            SizedBox(height: 1.h),
            AnimatedOpacity(
              opacity: _isColdStart ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 300),
              child: Text(
                'First sync after idle can take up to a minute. Cached results will load instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5.sp,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}