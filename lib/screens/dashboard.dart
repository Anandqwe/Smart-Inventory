import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/database/database_helper.dart';
import 'package:smart_inventory/screens/setting_screen.dart';
import 'package:smart_inventory/screens/smart_analytics_ui.dart';
import 'package:smart_inventory/services/analytics_sync_service.dart';
import 'package:smart_inventory/services/pdf_generate.dart';
import 'package:smart_inventory/widgets/bargraph.dart';
import 'package:smart_inventory/widgets/revenue_graph.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends RefreshableState<DashboardPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static final NumberFormat _formatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
  );

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _filteredSales = [];
  double _totalRevenue = 0.0;

  bool _isLoading = true;
  bool _isGraphVisible = false;

  @override
  void initState() {
    super.initState();
    _fetchSales();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  List<Map<String, dynamic>> _parseSaleItems(dynamic rawItems) {
    if (rawItems == null) return const [];
    try {
      final dynamic decoded = rawItems is String
          ? jsonDecode(rawItems)
          : rawItems;
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  List<Map<String, dynamic>> _applyFilter(
    List<Map<String, dynamic>> source,
    String rawQuery,
  ) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return List<Map<String, dynamic>>.from(source);
    }

    final matches = source.where((sale) {
      final id = sale['id']?.toString().toLowerCase() ?? '';
      return id.contains(query);
    }).toList();

    matches.sort((a, b) => _toInt(a['id']).compareTo(_toInt(b['id'])));
    return matches;
  }

  void _onSearchChanged() {
    setState(() {
      _filteredSales = _applyFilter(_sales, _searchController.text);
    });
  }

  Future<void> _fetchSales() async {
    try {
      final data = await DBProvider.db.getSales();
      final double totalRev = data.fold<double>(
        0.0,
        (sum, item) => sum + _toDouble(item['total']),
      );

      if (!mounted) return;
      setState(() {
        _sales = data;
        _totalRevenue = totalRev;
        _filteredSales = _applyFilter(data, _searchController.text);
        _isLoading = false;
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DashboardPage: Failed to fetch sales: $e');
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void refreshData() {
    _fetchSales();
  }

  void _showSaleDetails(BuildContext context, Map<String, dynamic> sale) {
    final List<Map<String, dynamic>> items = _parseSaleItems(sale['items']);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final String saleId = sale['id']?.toString() ?? 'N/A';
    final double saleTotal = _toDouble(sale['total']);

    bool isBusy = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 80.h),
          child: Padding(
            padding: EdgeInsets.all(5.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sale #$saleId',
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.indigo,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, size: 18.sp),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(),
                Flexible(
                  child: items.isEmpty
                      ? Padding(
                          padding: EdgeInsets.symmetric(vertical: 2.h),
                          child: Text(
                            'No item details recorded.',
                            style: TextStyle(
                              fontSize: 14.sp,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: items.length,
                          itemBuilder: (_, index) {
                            final item = items[index];
                            final String name =
                                item['name']?.toString() ?? 'Unknown Item';
                            final double qty = _toDouble(item['qty']);
                            final double price = _toDouble(item['price']);
                            final String qtyText = qty % 1 == 0
                                ? qty.toInt().toString()
                                : qty.toStringAsFixed(2);

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15.sp,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              subtitle: Text(
                                '$qtyText x ${_formatter.format(price)}',
                                style: TextStyle(
                                  fontSize: 14.sp,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              trailing: Text(
                                _formatter.format(qty * price),
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TOTAL AMOUNT:',
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        color: isDark ? Colors.grey[400] : Colors.grey[700],
                      ),
                    ),
                    Text(
                      _formatter.format(saleTotal),
                      style: TextStyle(
                        fontSize: 19.sp,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 3.h),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                          padding: EdgeInsets.symmetric(vertical: 1.5.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: isBusy
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                try {
                                  await PdfHelper.generateAndPrintReceipt(sale);
                                } catch (e) {
                                  if (kDebugMode) {
                                    debugPrint('Print receipt failed: $e');
                                  }
                                } finally {
                                  if (modalCtx.mounted) {
                                    setModalState(() => isBusy = false);
                                  }
                                }
                              },
                        icon: Icon(
                          Icons.picture_as_pdf,
                          color: Colors.white,
                          size: 16.sp,
                        ),
                        label: Text(
                          'PRINT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.sp,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 4.w),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDark
                              ? Colors.green[600]
                              : Colors.green[800],
                          padding: EdgeInsets.symmetric(vertical: 1.5.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: isBusy
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                try {
                                  final pdfBytes =
                                      await PdfHelper.generateReceiptBytes(
                                        sale,
                                      );
                                  await Printing.sharePdf(
                                    bytes: pdfBytes,
                                    filename: 'Receipt_$saleId.pdf',
                                  );
                                } catch (e) {
                                  if (kDebugMode) {
                                    debugPrint('Share receipt failed: $e');
                                  }
                                } finally {
                                  if (modalCtx.mounted) {
                                    setModalState(() => isBusy = false);
                                  }
                                }
                              },
                        icon: Icon(
                          Icons.share,
                          color: Colors.white,
                          size: 16.sp,
                        ),
                        label: Text(
                          'SHARE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.sp,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _saleSummary() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading && _sales.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () async {
        _searchController.clear();
        await _fetchSales();
      },
      color: colorScheme.primary,
      child: _sales.isEmpty
          ? CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No sales recorded yet.',
                      style: TextStyle(
                        fontSize: 16.sp,
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      // Revenue Card
                      Card(
                        margin: EdgeInsets.all(4.w),
                        color: isDark
                            ? Colors.indigo.withValues(alpha: 0.15)
                            : Colors.indigo[50],
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          children: [
                            ListTile(
                              title: Text(
                                'Total Revenue',
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.indigo,
                                ),
                              ),
                              subtitle: Text(
                                _formatter.format(_totalRevenue),
                                style: TextStyle(
                                  fontSize: 22.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.indigo,
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  _isGraphVisible
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  color: isDark ? Colors.white : Colors.indigo,
                                  size: 22.sp,
                                ),
                                onPressed: () => setState(
                                  () => _isGraphVisible = !_isGraphVisible,
                                ),
                              ),
                            ),
                            if (_isGraphVisible) RevenueGraph(sales: _sales),
                          ],
                        ),
                      ),

                      // Search Bar
                      Padding(
                        padding: EdgeInsets.fromLTRB(4.w, 0, 4.w, 2.h),
                        child: TextField(
                          controller: _searchController,
                          style: TextStyle(fontSize: 15.sp),
                          decoration: InputDecoration(
                            prefixIcon: Icon(Icons.search, size: 18.sp),
                            hintText: 'Search Sale ID...',
                            hintStyle: TextStyle(fontSize: 16.sp),
                            filled: true,
                            fillColor: isDark
                                ? colorScheme.surfaceContainer
                                : Colors.grey[100],
                            contentPadding: EdgeInsets.symmetric(
                              vertical: 1.3.h,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15.0),
                              borderSide: BorderSide.none,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: Icon(Icons.clear, size: 17.sp),
                                    onPressed: _searchController.clear,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Sales List or Empty Filter State
                if (_filteredSales.isEmpty)
                  SliverToBoxAdapter(
                    child: _emptyState(
                      _searchController.text.isNotEmpty
                          ? 'No matching sales found.'
                          : 'No sales to display.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    sliver: SliverList.separated(
                      itemCount: _filteredSales.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (itemCtx, i) {
                        final sale = _filteredSales[i];
                        final String saleId = sale['id']?.toString() ?? 'N/A';
                        final String dateText = (sale['date']?.toString() ?? '')
                            .split('.')
                            .first;

                        return ListTile(
                          key: ValueKey('sale_$saleId'),
                          onTap: () => _showSaleDetails(context, sale),
                          onLongPress: () => _confirmRefund(context, sale),
                          title: Text(
                            'Sale #$saleId',
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.indigo,
                              decoration: TextDecoration.underline,
                              fontWeight: FontWeight.bold,
                              fontSize: 17.sp,
                            ),
                          ),
                          subtitle: Text(
                            dateText,
                            style: TextStyle(
                              fontSize: 15.sp,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          trailing: Text(
                            _formatter.format(_toDouble(sale['total'])),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.sp,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _emptyState(String text) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 10.h),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 16.sp,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  void _confirmRefund(BuildContext context, Map<String, dynamic> sale) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final String saleId = sale['id']?.toString() ?? 'N/A';
    bool isRefunding = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: isDark ? colorScheme.surfaceContainer : Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          titlePadding: EdgeInsets.fromLTRB(5.w, 2.5.h, 5.w, 1.h),
          contentPadding: EdgeInsets.fromLTRB(5.w, 0.5.h, 5.w, 1.5.h),
          actionsPadding: EdgeInsets.fromLTRB(4.w, 0.5.h, 4.w, 2.h),
          title: Row(
            children: [
              Container(
                padding: EdgeInsets.all(2.w),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.assignment_return_rounded,
                  color: Colors.red.shade600,
                  size: 18.sp,
                ),
              ),
              SizedBox(width: 3.w),
              Expanded(
                child: Text(
                  'Confirm Refund?',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20.sp,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Process a return for Sale #$saleId?',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 17.sp,
                  color: colorScheme.onSurface,
                ),
              ),
              SizedBox(height: 1.2.h),
              Container(
                padding: EdgeInsets.all(3.w),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.red.withValues(alpha: 0.35)
                      : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.red.withValues(alpha: isDark ? 0.35 : 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14.sp,
                      color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                    ),
                    SizedBox(width: 2.5.w),
                    Expanded(
                      child: Text(
                        "Items will be restored to inventory and this sale's revenue will be deducted.",
                        style: TextStyle(
                          fontSize: 13.5.sp,
                          height: 1.35,
                          color: isDark
                              ? Colors.red.shade200
                              : Colors.red.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isRefunding ? null : () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                foregroundColor: isDark ? Colors.white70 : Colors.grey.shade700,
                padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.2.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'CANCEL',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5.sp,
                ),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.2.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isRefunding
                  ? null
                  : () async {
                      setDialogState(() => isRefunding = true);
                      try {
                        await DBProvider.db.returnSale(sale);
                        AnalyticsSyncService.instance.markDirty();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;

                        await _fetchSales();
                        if (!context.mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                SizedBox(width: 2.5.w),
                                Expanded(
                                  child: Text(
                                    'Sale #$saleId returned and stock updated.',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: Colors.green.shade700,
                            behavior: SnackBarBehavior.floating,
                            margin: EdgeInsets.all(3.w),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        );
                      } catch (e) {
                        if (kDebugMode) {
                          debugPrint('DashboardPage: Refund failed: $e');
                        }
                        if (dialogCtx.mounted) {
                          setDialogState(() => isRefunding = false);
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Failed to process refund.'),
                              backgroundColor: colorScheme.error,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    },
              icon: isRefunding
                  ? const SizedBox(
                      height: 14,
                      width: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(Icons.check_rounded, size: 14.sp),
              label: Text(
                'CONFIRM RETURN',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfitSummaryTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading && _sales.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(4.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            elevation: 0,
            color: isDark ? colorScheme.surfaceContainer : Colors.grey[50],
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            child: ProfitBarChart(sales: _sales),
          ),
          Divider(height: 3.5.h, thickness: 1),
          ProfitBreakdownWidget(sales: _sales),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final appBarTheme = Theme.of(context).appBarTheme;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Profit & Analytics',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
              fontSize: 20.sp,
            ),
          ),
          backgroundColor: appBarTheme.backgroundColor,
          iconTheme: appBarTheme.iconTheme,
          actions: [
            IconButton(
              icon: Icon(Icons.auto_graph_rounded, size: 20.sp),
              tooltip: 'Smart Restock & Analytics',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SmartRestockAnalyticsPage(),
                  ),
                );
              },
            ),
            IconButton(
              icon: Icon(Icons.settings, color: Colors.white, size: 22.sp),
              tooltip: 'Settings',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsPage()),
                );
              },
            ),
          ],
          bottom: TabBar(
            indicatorColor: isDark ? colorScheme.secondary : Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            labelStyle: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
            unselectedLabelStyle: TextStyle(fontSize: 14.sp),
            unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
            tabs: [
              Tab(
                icon: Icon(Icons.show_chart, size: 18.sp),
                text: 'Sales Summary',
              ),
              Tab(
                icon: Icon(Icons.currency_rupee, size: 18.sp),
                text: 'Profits/Losses',
              ),
            ],
          ),
        ),
        body:
          TabBarView(
            children: [_saleSummary(), _buildProfitSummaryTab()],
        ),
      ),
    );
  }
}
