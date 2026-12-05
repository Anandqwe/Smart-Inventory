import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/database/database_helper.dart';
import 'package:smart_inventory/main.dart';

// --- 2. INVENTORY MODULE ---
class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  InventoryPageState createState() => InventoryPageState();
}

class InventoryPageState extends RefreshableState<InventoryPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();
  final TextEditingController _costController = TextEditingController();

  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  final Set<int> _refillingIds = {};

  bool _isSearching = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _costController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _filterProducts(
    List<Map<String, dynamic>> source,
    String keyword,
  ) {
    final query = keyword.trim().toLowerCase();
    if (query.isEmpty) {
      return List<Map<String, dynamic>>.from(source);
    }
    return source.where((product) {
      final name = (product['name']?.toString() ?? '').toLowerCase();
      return name.contains(query);
    }).toList();
  }

  Future<void> _loadData() async {
    try {
      final data = await DBProvider.db.getProducts();
      if (!mounted) return;
      setState(() {
        _products = data;
        _filteredProducts = _filterProducts(data, _searchController.text);
        _isLoading = false;
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('InventoryPage: Failed to load products: $e');
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _runFilter(String enteredKeyword) {
    setState(() {
      _filteredProducts = _filterProducts(_products, enteredKeyword);
    });
  }

  @override
  void refreshData() {
    _loadData();
  }

  void _showSnackBar(
    String message, {
    Color? backgroundColor,
    Color? textColor,
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: textColor != null ? TextStyle(color: textColor) : null,
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _refillStock(Map<String, dynamic> product) async {
    final int id = (product['id'] as num?)?.toInt() ?? -1;
    if (id == -1 || _refillingIds.contains(id)) return;

    final String name = product['name']?.toString() ?? '';
    final double price = (product['price'] as num?)?.toDouble() ?? 0.0;
    final double cost = (product['cost'] as num?)?.toDouble() ?? 0.0;
    final int stock = (product['stock'] as num?)?.toInt() ?? 0;

    setState(() => _refillingIds.add(id));
    try {
      await DBProvider.db.updateProduct(id, name, price, cost, stock + 5);
      await _loadData();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('InventoryPage: Refill failed: $e');
      }
      _showSnackBar(
        'Failed to update stock for $name.',
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    } finally {
      if (mounted) {
        setState(() => _refillingIds.remove(id));
      }
    }
  }

  // --- DELETION CONFIRMATION DIALOG ---
  void _confirmDelete(BuildContext context, int id, String name) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    bool isDeleting = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            'Delete Product?',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          content: Text(
            "Are you sure you want to remove '$name' from inventory?",
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          backgroundColor:
              Theme.of(dialogCtx).dialogTheme.backgroundColor ??
              colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(ctx),
              child: Text(
                'CANCEL',
                style: TextStyle(color: isDark ? Colors.white : Colors.indigo),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isDeleting
                  ? null
                  : () async {
                      setDialogState(() => isDeleting = true);
                      try {
                        await DBProvider.db.deleteProduct(id);
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadData();
                        _showSnackBar(
                          '$name deleted successfully',
                          backgroundColor: colorScheme.errorContainer,
                          textColor: colorScheme.onErrorContainer,
                        );
                      } catch (e) {
                        if (kDebugMode) {
                          debugPrint('InventoryPage: Delete failed: $e');
                        }
                        if (dialogCtx.mounted) {
                          setDialogState(() => isDeleting = false);
                        }
                        _showSnackBar(
                          'Failed to delete $name.',
                          backgroundColor: Colors.red,
                          textColor: Colors.white,
                        );
                      }
                    },
              child: isDeleting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('DELETE'),
            ),
          ],
        ),
      ),
    );
  }

  void _showProductDialog(
      BuildContext context, {
        Map<String, dynamic>? product,
      }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final bool isEditing = product != null;
    final formKey = GlobalKey<FormState>();

    if (isEditing) {
      _nameController.text = product['name']?.toString() ?? '';
      _priceController.text = ((product['price'] as num?)?.toDouble() ?? 0.0)
          .toString();
      _stockController.text = ((product['stock'] as num?)?.toInt() ?? 0)
          .toString();
      _costController.text = ((product['cost'] as num?)?.toDouble() ?? 0.0)
          .toString();
    } else {
      _nameController.clear();
      _priceController.clear();
      _stockController.clear();
      _costController.clear();
    }

    bool isSaving = false;
    String? errorMessage;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => AlertDialog(
          backgroundColor:
          Theme.of(modalCtx).dialogTheme.backgroundColor ??
              colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                isEditing ? Icons.edit : Icons.add_business,
                color: isDark ? Colors.white : Colors.indigo,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEditing ? 'Update Product' : 'New Product',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18.sp,
                  ),
                ),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTextField(
                    _nameController,
                    'Product Name',
                    Icons.label_outline,
                    enabled: !isSaving,
                    textCapitalization: TextCapitalization.words,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Enter product name';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 1.5.h),
                  _buildTextField(
                    _priceController,
                    'Selling Price (₹)',
                    Icons.sell_outlined,
                    isNumber: true,
                    allowDecimal: true,
                    enabled: !isSaving,
                    validator: (value) {
                      final parsed = double.tryParse(value?.trim() ?? '');
                      if (parsed == null || parsed < 0) {
                        return 'Enter valid selling price';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 1.5.h),
                  _buildTextField(
                    _costController,
                    'Cost Price (₹)',
                    Icons.account_balance_wallet_outlined,
                    isNumber: true,
                    allowDecimal: true,
                    enabled: !isSaving,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || parsed < 0) {
                        return 'Enter valid cost price';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 1.5.h),
                  _buildTextField(
                    _stockController,
                    isEditing ? 'Stock Quantity' : 'Initial Stock',
                    Icons.inventory_2_outlined,
                    isNumber: true,
                    enabled: !isSaving,
                    textInputAction: TextInputAction.done,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final parsed = int.tryParse(trimmed);
                      if (parsed == null || parsed < 0) {
                        return 'Enter valid non-negative stock';
                      }
                      return null;
                    },
                  ),
                  if (errorMessage != null) ...[
                    SizedBox(height: 1.5.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(2.5.w),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: colorScheme.onErrorContainer,
                            size: 18.sp,
                          ),
                          SizedBox(width: 2.w),
                          Expanded(
                            child: Text(
                              errorMessage!,
                              style: TextStyle(
                                color: colorScheme.onErrorContainer,
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
              child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? colorScheme.surfaceBright
                    : Colors.indigo,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                if (!(formKey.currentState?.validate() ?? false)) return;

                final String name = _nameController.text.trim();
                final double price = double.parse(
                  _priceController.text.trim(),
                );
                final double cost =
                    double.tryParse(_costController.text.trim()) ?? 0.0;
                final int stock =
                    int.tryParse(_stockController.text.trim()) ?? 0;

                setModalState(() {
                  isSaving = true;
                  errorMessage = null;
                });
                try {
                  if (isEditing) {
                    final int id = (product['id'] as num).toInt();
                    await DBProvider.db.updateProduct(
                      id,
                      name,
                      price,
                      cost,
                      stock,
                    );
                  } else {
                    await DBProvider.db.addProduct(
                      name,
                      price,
                      cost,
                      stock,
                    );
                  }
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  await _loadData();
                } on ArgumentError catch (e) {
                  final String message =
                      e.message?.toString() ?? 'Invalid product details.';
                  if (modalCtx.mounted) {
                    setModalState(() {
                      isSaving = false;
                      errorMessage = message;
                    });
                  }
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint('InventoryPage: Save product failed: $e');
                  }
                  if (modalCtx.mounted) {
                    setModalState(() => isSaving = false);
                  }
                  _showSnackBar(
                    'Failed to save product. Please check your inputs.',
                    backgroundColor: Colors.red,
                    textColor: Colors.white,
                  );
                }
              },
              child: isSaving
                  ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Text(
                'SAVE PRODUCT',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool isNumber = false,
    bool allowDecimal = false,
    bool enabled = true,
    TextInputAction textInputAction = TextInputAction.next,
    TextCapitalization textCapitalization = TextCapitalization.none,
    String? Function(String?)? validator,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextFormField(
      controller: controller,
      enabled: enabled,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      keyboardType: isNumber
          ? TextInputType.numberWithOptions(decimal: allowDecimal)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.white : Colors.indigo,
          size: 20,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.indigo, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    );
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
                'Inventory Management',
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
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showProductDialog(context),
        backgroundColor: isDark ? colorScheme.surfaceBright : Colors.indigo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3.h)),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              color: colorScheme.primary,
              child: _filteredProducts.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: 30.h),
                        Center(
                          child: Text(
                            _isSearching
                                ? 'No matching products found.'
                                : 'Stock is empty. Add products.',
                            style: TextStyle(
                              fontSize: 16.sp,
                              color: isDark ? Colors.white70 : Colors.grey[600],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(bottom: 10.h),
                      itemCount: _filteredProducts.length,
                      itemBuilder: (itemCtx, i) {
                        final p = _filteredProducts[i];
                        final int id = (p['id'] as num?)?.toInt() ?? 0;
                        final String name = p['name']?.toString() ?? 'Unknown';
                        final double price =
                            (p['price'] as num?)?.toDouble() ?? 0.0;
                        final int stock = (p['stock'] as num?)?.toInt() ?? 0;
                        final bool isRefilling = _refillingIds.contains(id);

                        return Container(
                          key: ValueKey('inv_$id'),
                          margin: EdgeInsets.symmetric(
                            horizontal: 4.w,
                            vertical: 0.8.h,
                          ),
                          padding: EdgeInsets.all(3.w),
                          decoration: BoxDecoration(
                            color: Theme.of(itemCtx).cardColor,
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.03,
                                ),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 16.sp,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'Price: ${formatter.format(price)}',
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white70
                                                : Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 3.w,
                                      vertical: 0.5.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stock < 5
                                          ? (isDark
                                                ? Colors.red.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : Colors.red[50])
                                          : (isDark
                                                ? Colors.green.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : Colors.green[50]),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      'Stock: $stock',
                                      style: TextStyle(
                                        color: stock < 5
                                            ? Colors.redAccent
                                            : (isDark
                                                  ? Colors.greenAccent
                                                  : Colors.green[700]),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.sp,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Divider(
                                height: 2.h,
                                color: isDark
                                    ? Colors.white10
                                    : Colors.grey[200],
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton.icon(
                                    onPressed: isRefilling
                                        ? null
                                        : () => _refillStock(p),
                                    icon: Icon(
                                      Icons.add_box_outlined,
                                      color: isDark
                                          ? Colors.greenAccent
                                          : Colors.green,
                                      size: 16.sp,
                                    ),
                                    label: Text(
                                      'Refill +5',
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.greenAccent
                                            : Colors.green,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15.sp,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.indigo,
                                          size: 20.sp,
                                        ),
                                        onPressed: () => _showProductDialog(
                                          context,
                                          product: p,
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.delete_outline,
                                          color: Colors.redAccent,
                                          size: 20.sp,
                                        ),
                                        onPressed: () =>
                                            _confirmDelete(context, id, name),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
