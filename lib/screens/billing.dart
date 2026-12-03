import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/database/database_helper.dart';
import 'package:smart_inventory/main.dart';
import 'package:smart_inventory/services/qr_upi.dart';

import '../services/analytics_sync_service.dart';

// --- 1. BILLING MODULE ---
class BillingPage extends StatefulWidget {
  const BillingPage({super.key});

  @override
  BillingPageState createState() => BillingPageState();
}

class BillingPageState extends RefreshableState<BillingPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _searchController = TextEditingController();
  final Map<int, int> _itemCounters = {};

  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  List<Map<String, dynamic>> _cart = [];

  double _total = 0.0;
  bool _isSearching = false;
  bool _isLoading = true;
  bool _isProcessingSale = false;

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _filterProductsList(
    List<Map<String, dynamic>> source,
    String keyword,
  ) {
    final query = keyword.trim().toLowerCase();
    if (query.isEmpty) return List<Map<String, dynamic>>.from(source);

    return source.where((product) {
      final name = (product['name']?.toString() ?? '').toLowerCase();
      return name.contains(query);
    }).toList();
  }

  double _recalculateTotal() {
    return _cart.fold<double>(
      0.0,
      (sum, item) =>
          sum +
          ((item['price'] as num?)?.toDouble() ?? 0.0) *
              ((item['qty'] as num?)?.toInt() ?? 0),
    );
  }

  /// Keeps cart items and counters consistent if inventory changed in another tab.
  void _syncCartWithProducts(List<Map<String, dynamic>> latestProducts) {
    final Map<int, Map<String, dynamic>> productById = {
      for (final p in latestProducts)
        if (p['id'] is num) (p['id'] as num).toInt(): p,
    };

    final List<Map<String, dynamic>> updatedCart = [];
    for (final cartItem in _cart) {
      final int id = (cartItem['id'] as num?)?.toInt() ?? -1;
      final latest = productById[id];
      if (latest == null) continue;

      final int latestStock = (latest['stock'] as num?)?.toInt() ?? 0;
      if (latestStock <= 0) continue;

      final int currentQty = (cartItem['qty'] as num?)?.toInt() ?? 0;
      final int clampedQty = currentQty > latestStock
          ? latestStock
          : currentQty;

      if (clampedQty > 0) {
        updatedCart.add({
          'id': id,
          'name': latest['name']?.toString() ?? '',
          'price': (latest['price'] as num?)?.toDouble() ?? 0.0,
          'cost': (latest['cost'] as num?)?.toDouble() ?? 0.0,
          'stock': latestStock,
          'qty': clampedQty,
        });
      }
    }

    _cart = updatedCart;
    _total = _recalculateTotal();

    _itemCounters.removeWhere((id, _) => !productById.containsKey(id));
    for (final entry in _itemCounters.entries.toList()) {
      final latestStock =
          (productById[entry.key]?['stock'] as num?)?.toInt() ?? 0;
      final remaining = (latestStock - _getQtyInCart(entry.key)).clamp(
        0,
        latestStock,
      );
      if (entry.value > remaining) {
        _itemCounters[entry.key] = remaining;
      }
    }
  }

  Future<void> _fetchProducts() async {
    try {
      final data = await DBProvider.db.getProducts();
      if (!mounted) return;
      setState(() {
        _products = data;
        _syncCartWithProducts(data);
        _filteredProducts = _filterProductsList(data, _searchController.text);
        _isLoading = false;
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BillingPage: Failed to fetch products: $e');
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _runFilter(String enteredKeyword) {
    setState(() {
      _filteredProducts = _filterProductsList(_products, enteredKeyword);
    });
  }

  @override
  void refreshData() {
    _fetchProducts();
  }

  void _showFloatingSnackBar(
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 1),
    EdgeInsetsGeometry? margin,
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        duration: duration,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: margin ?? EdgeInsets.only(bottom: 15.h, left: 4.w, right: 4.w),
      ),
    );
  }

  void _updateCounter(
    int productId,
    int delta,
    int maxStock, {
    bool isCart = false,
    StateSetter? setModalState,
    BuildContext? sheetCtx,
  }) {
    final int inCart = _getQtyInCart(productId);
    final int pendingCounter = _itemCounters[productId] ?? 0;

    if (isCart) {
      final int index = _cart.indexWhere((item) => item['id'] == productId);
      if (index == -1) return;

      final int currentCartQty = (_cart[index]['qty'] as num?)?.toInt() ?? 0;
      final int newCartQty = currentCartQty + delta;

      if (newCartQty > maxStock) return;

      setState(() {
        if (newCartQty >= 1) {
          _cart[index]['qty'] = newCartQty;
          final int remainingAvailable = maxStock - newCartQty;
          if (pendingCounter > remainingAvailable) {
            _itemCounters[productId] = remainingAvailable;
          }
        } else {
          _cart.removeAt(index);
        }
        _total = _recalculateTotal();
      });

      setModalState?.call(() {});
      if (_cart.isEmpty && sheetCtx != null && sheetCtx.mounted) {
        Navigator.pop(sheetCtx);
      }
      return;
    }

    // Product list counter logic
    final int realAvailable = (maxStock - inCart).clamp(0, maxStock);
    final int newValue = pendingCounter + delta;

    if (newValue < 0) return;

    if (newValue <= realAvailable) {
      if (newValue == pendingCounter) return;
      setState(() {
        _itemCounters[productId] = newValue;
      });
    } else {
      _showFloatingSnackBar('Total in cart selection cannot exceed $maxStock');
    }
  }

  void _addToCart(Map<String, dynamic> product) {
    final int id = (product['id'] as num?)?.toInt() ?? -1;
    if (id == -1) return;

    final int stock = (product['stock'] as num?)?.toInt() ?? 0;
    final int inCart = _getQtyInCart(id);
    final int qtyToAdd = _itemCounters[id] ?? 0;

    if (qtyToAdd <= 0 || inCart + qtyToAdd > stock) return;

    final double price = (product['price'] as num?)?.toDouble() ?? 0.0;
    final double cost = (product['cost'] as num?)?.toDouble() ?? 0.0;
    final String name = product['name']?.toString() ?? 'Unknown';

    setState(() {
      final int existingIndex = _cart.indexWhere((item) => item['id'] == id);
      if (existingIndex != -1) {
        final existingQty = (_cart[existingIndex]['qty'] as num?)?.toInt() ?? 0;
        _cart[existingIndex]['qty'] = existingQty + qtyToAdd;
      } else {
        _cart.add({
          'id': id,
          'name': name,
          'price': price,
          'cost': cost,
          'stock': stock,
          'qty': qtyToAdd,
        });
      }
      _total = _recalculateTotal();
      _itemCounters[id] = 0;
    });

    _showFloatingSnackBar('Added $qtyToAdd x $name to cart');
  }

  Future<void> _handleCompleteSale() async {
    if (_cart.isEmpty || _isProcessingSale) return;

    setState(() {
      _isProcessingSale = true;
    });

    try {
      final double finalAmount = _total;
      final List<Map<String, dynamic>> cartSnapshot = _cart
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

    final bool? isPaid = await QrUpi.showUPIDialog(context, finalAmount);
    if (isPaid != true || !mounted) return;

    await DBProvider.db.completeSale(cartSnapshot);
    AnalyticsSyncService.instance.markDirty(); // Mark analytics cache stale
    if (!mounted) return;

    setState(() {
    _cart = [];
    _total = 0.0;
    _itemCounters.clear();
    });

    await _fetchProducts();
    _showFloatingSnackBar(
    'Sale Successfully Completed',
    backgroundColor: Colors.green,
    duration: const Duration(seconds: 2),
    margin: const EdgeInsets.all(16),
    );
    } catch (e) {
    if (kDebugMode) {
    debugPrint('BillingPage: Failed to complete sale: $e');
    }
    await _fetchProducts();
    _showFloatingSnackBar(
    'Unable to complete sale. Please verify stock and try again.',
    backgroundColor: Colors.red,
    duration: const Duration(seconds: 2),
    margin: const EdgeInsets.all(16),
    );
    } finally {
    if (mounted) {
    setState(() {
    _isProcessingSale = false;
    });
    }
    }
  }

  void _showCartSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(2.5.h)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          final isDark = Theme.of(modalCtx).brightness == Brightness.dark;
          final colorScheme = Theme.of(modalCtx).colorScheme;

          return Container(
            padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
            constraints: BoxConstraints(maxHeight: 70.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Sheet Drag Handle
                Container(
                  width: 12.w,
                  height: 0.4.h,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[700] : Colors.grey[300],
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                SizedBox(height: 1.5.h),

                // 2. Header Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          color: isDark ? Colors.white : Colors.indigo,
                          size: 20.sp,
                        ),
                        SizedBox(width: 2.w),
                        Text(
                          'Review Cart (${_cart.length})',
                          style: TextStyle(
                            fontSize: 17.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    if (_cart.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _cart.clear();
                            _total = 0.0;
                            _itemCounters.clear();
                          });
                          setModalState(() {});
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                        icon: Icon(
                          Icons.delete_sweep_outlined,
                          color: Colors.redAccent,
                          size: 20.sp,
                        ),
                        label: Text(
                          'Clear',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 15.sp,
                          ),
                        ),
                      ),
                  ],
                ),
                Divider(
                  thickness: 1,
                  color: isDark ? Colors.white10 : Colors.grey[200],
                ),

                // 3. Cart Items List / Empty State
                Expanded(
                  child: _cart.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.remove_shopping_cart_outlined,
                                size: 42.sp,
                                color: isDark
                                    ? Colors.grey[600]
                                    : Colors.grey[400],
                              ),
                              SizedBox(height: 1.5.h),
                              Text(
                                'Your cart is empty',
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.w500,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _cart.length,
                          separatorBuilder: (_, _) => SizedBox(height: 1.h),
                          itemBuilder: (itemCtx, i) {
                            final item = _cart[i];
                            final int id = (item['id'] as num?)?.toInt() ?? 0;
                            final int stock =
                                (item['stock'] as num?)?.toInt() ?? 0;
                            final String name = item['name']?.toString() ?? '';
                            final double price =
                                (item['price'] as num?)?.toDouble() ?? 0.0;
                            final int qty = (item['qty'] as num?)?.toInt() ?? 0;
                            final double itemTotal = price * qty;

                            return Container(
                              key: ValueKey('cart_$id'),
                              padding: EdgeInsets.symmetric(
                                horizontal: 3.w,
                                vertical: 1.2.h,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(itemCtx).cardColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white10
                                      : Colors.grey.shade200,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: TextStyle(
                                            fontSize: 15.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        SizedBox(height: 0.4.h),
                                        Text(
                                          '${formatter.format(price)} x $qty = ${formatter.format(itemTotal)}',
                                          style: TextStyle(
                                            fontSize: 14.sp,
                                            color: isDark
                                                ? Colors.grey[400]
                                                : Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => _updateCounter(
                                          id,
                                          -1,
                                          stock,
                                          isCart: true,
                                          setModalState: setModalState,
                                          sheetCtx: sheetCtx,
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.all(1.w),
                                          child: Icon(
                                            qty == 1
                                                ? Icons.delete_outline
                                                : Icons.remove_circle_outline,
                                            color: Colors.redAccent,
                                            size: 21.sp,
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 2.w,
                                        ),
                                        child: Text(
                                          '$qty',
                                          style: TextStyle(
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: qty < stock
                                            ? () => _updateCounter(
                                                id,
                                                1,
                                                stock,
                                                isCart: true,
                                                setModalState: setModalState,
                                                sheetCtx: sheetCtx,
                                              )
                                            : null,
                                        child: Padding(
                                          padding: EdgeInsets.all(1.w),
                                          child: Icon(
                                            Icons.add_circle_outline,
                                            color: qty < stock
                                                ? (isDark
                                                      ? Colors.greenAccent
                                                      : Colors.green)
                                                : Colors.grey,
                                            size: 21.sp,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),

                // 4. Cart Summary Footer Bar
                if (_cart.isNotEmpty) ...[
                  Divider(
                    thickness: 1,
                    color: isDark ? Colors.white10 : Colors.grey[200],
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 0.5.h),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Subtotal',
                              style: TextStyle(
                                fontSize: 16.sp,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                            Text(
                              formatter.format(_total),
                              style: TextStyle(
                                fontSize: 18.sp,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.greenAccent[400]
                                    : Colors.indigo,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? colorScheme.surfaceBright
                                : Colors.indigo,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(
                              horizontal: 5.w,
                              vertical: 1.2.h,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () {
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          },
                          icon: const Icon(Icons.check_circle_outline),
                          label: Text(
                            'Done',
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  int _getQtyInCart(int productId) {
    int count = 0;
    for (final item in _cart) {
      if ((item['id'] as num?)?.toInt() == productId) {
        count += (item['qty'] as num?)?.toInt() ?? 0;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final appBarTheme = Theme.of(context).appBarTheme;

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                cursorColor: appBarTheme.foregroundColor,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search products...',
                  hintStyle: TextStyle(
                    color: appBarTheme.foregroundColor?.withValues(alpha: 0.7),
                  ),
                  border: InputBorder.none,
                ),
                onChanged: _runFilter,
              )
            : Text(
                'New Sale',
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
            icon: Icon(
              _isSearching ? Icons.close : Icons.search,
              color: Colors.white,
            ),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  _filteredProducts = List<Map<String, dynamic>>.from(
                    _products,
                  );
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                ? Center(
                    child: Text(
                      'No products available. Add some in Stock.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16.sp,
                        color: isDark ? Colors.white70 : Colors.grey[600],
                      ),
                    ),
                  )
                : _filteredProducts.isEmpty
                ? const Center(child: Text('No matching products found.'))
                : ListView.builder(
                    itemCount: _filteredProducts.length,
                    itemBuilder: (itemCtx, i) {
                      final item = _filteredProducts[i];
                      final int id = (item['id'] as num?)?.toInt() ?? 0;
                      final int stock = (item['stock'] as num?)?.toInt() ?? 0;
                      final double price =
                          (item['price'] as num?)?.toDouble() ?? 0.0;
                      final String name = item['name']?.toString() ?? 'Unknown';
                      final int currentCount = _itemCounters[id] ?? 0;
                      final bool isOutOfStock = stock <= 0;

                      return Container(
                        key: ValueKey('product_$id'),
                        margin: EdgeInsets.symmetric(
                          horizontal: 4.w,
                          vertical: 0.8.h,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(itemCtx).cardColor,
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.2 : 0.04,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(3.w),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16.sp,
                                      ),
                                    ),
                                    SizedBox(height: 0.5.h),
                                    Text(
                                      'Price: ${formatter.format(price)}',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.grey[600],
                                      ),
                                    ),
                                    Text(
                                      'In Stock: $stock',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        color: stock < 5
                                            ? Colors.redAccent
                                            : (isDark
                                                  ? Colors.greenAccent[400]
                                                  : Colors.green[700]),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: currentCount > 0
                                        ? () => _updateCounter(id, -1, stock)
                                        : null,
                                    icon: Icon(
                                      Icons.remove_circle_outline,
                                      color: currentCount > 0
                                          ? Colors.redAccent
                                          : Colors.grey,
                                      size: 23.sp,
                                    ),
                                  ),
                                  Text(
                                    '$currentCount',
                                    style: TextStyle(
                                      fontSize: 15.sp,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed:
                                        (!isOutOfStock && currentCount < stock)
                                        ? () => _updateCounter(id, 1, stock)
                                        : null,
                                    icon: Icon(
                                      Icons.add_circle_outline,
                                      color: isOutOfStock
                                          ? Colors.grey
                                          : (isDark
                                                ? Colors.greenAccent
                                                : Colors.green),
                                      size: 23.sp,
                                    ),
                                  ),
                                ],
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isOutOfStock
                                      ? (isDark
                                            ? Colors.grey[800]
                                            : Colors.grey[300])
                                      : Colors.indigo,
                                  foregroundColor: isOutOfStock
                                      ? Colors.grey[500]
                                      : Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: (currentCount > 0 && !isOutOfStock)
                                    ? () => _addToCart(item)
                                    : null,
                                child: Text(
                                  isOutOfStock ? 'Sold Out' : 'Add',
                                  style: TextStyle(fontSize: 15.sp),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Checkout Section
          Divider(
            thickness: 1,
            color: isDark ? Colors.white10 : Colors.grey[300],
          ),
          Container(
            padding: EdgeInsets.all(4.w),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: _showCartSheet,
                      child: Row(
                        children: [
                          Icon(
                            Icons.shopping_cart,
                            color: isDark ? Colors.white : colorScheme.primary,
                            size: 20.sp,
                          ),
                          SizedBox(width: 2.w),
                          Text(
                            'Items: ${_cart.length}',
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.indigo,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Total: ${formatter.format(_total)}',
                      style: TextStyle(
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.indigo,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 2.h),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark
                          ? colorScheme.surfaceBright
                          : Colors.indigo,
                      foregroundColor: isDark
                          ? Colors.white
                          : colorScheme.onPrimary,
                      disabledBackgroundColor: isDark
                          ? Colors.grey[800]
                          : Colors.grey[300],
                      disabledForegroundColor: isDark
                          ? Colors.grey[600]
                          : Colors.grey[500],
                      padding: EdgeInsets.symmetric(vertical: 1.8.h),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: (_cart.isEmpty || _isProcessingSale)
                        ? null
                        : _handleCompleteSale,
                    child: _isProcessingSale
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'COMPLETE SALE',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
