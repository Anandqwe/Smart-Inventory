import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import '../validator.dart';

class BusinessDetailsUi {
  static Future<void> _saveBusinessDetails({
    required String name,
    required String gstin,
    required String upiId,
    required String holderName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString('company_name', name.trim()),
      prefs.setString('gstin_number', gstin.trim().toUpperCase()),
      prefs.setString('upiId', upiId.trim()),
      prefs.setString('upi_holderName', holderName.trim()),
    ]);
  }

  static Future<void> showBusinessDetailsDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;

    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (_) => _BusinessDetailsDialog(
        initialName: prefs.getString('company_name') ?? '',
        initialGstin: prefs.getString('gstin_number') ?? '',
        initialUpiId: prefs.getString('upiId') ?? '',
        initialHolderName: prefs.getString('upi_holderName') ?? '',
      ),
    );

    if (saved == true && context.mounted) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Billing details updated!'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green,
        ),
      );
    }
  }
}

class _BusinessDetailsDialog extends StatefulWidget {
  final String initialName;
  final String initialGstin;
  final String initialUpiId;
  final String initialHolderName;

  const _BusinessDetailsDialog({
    required this.initialName,
    required this.initialGstin,
    required this.initialUpiId,
    required this.initialHolderName,
  });

  @override
  State<_BusinessDetailsDialog> createState() => _BusinessDetailsDialogState();
}

class _BusinessDetailsDialogState extends State<_BusinessDetailsDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _gstinController;
  late final TextEditingController _upiIdController;
  late final TextEditingController _upiHolderNameController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _gstinController = TextEditingController(text: widget.initialGstin);
    _upiIdController = TextEditingController(text: widget.initialUpiId);
    _upiHolderNameController = TextEditingController(
      text: widget.initialHolderName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gstinController.dispose();
    _upiIdController.dispose();
    _upiHolderNameController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);

    try {
      await BusinessDetailsUi._saveBusinessDetails(
        name: _nameController.text,
        gstin: _gstinController.text,
        upiId: _upiIdController.text,
        holderName: _upiHolderNameController.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BusinessDetailsUi: Failed to save details: $e');
      }
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to save billing details. Please try again.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildDialogField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validate,
    TextInputAction textInputAction = TextInputAction.next,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return TextFormField(
      controller: controller,
      enabled: !_isSaving,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      style: TextStyle(fontSize: 15.sp, color: colorScheme.onSurface),
      validator: validate,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: isDark ? Colors.white70 : Colors.grey[700],
        ),
        hintText: hint,
        hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.grey[400]),
        prefixIcon: Icon(icon, color: isDark ? Colors.white : Colors.indigo),
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.grey[50],
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? Colors.white12 : Colors.grey[300]!,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? Colors.white12 : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      backgroundColor:
          Theme.of(context).dialogTheme.backgroundColor ?? colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(
            Icons.business_center,
            color: isDark ? Colors.white : Colors.indigo,
          ),
          SizedBox(width: 2.5.w),
          Text(
            'Billing Profile',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18.sp,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Information provided here will appear on your generated PDF receipts.',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: isDark ? Colors.white70 : Colors.grey[600],
                ),
              ),
              SizedBox(height: 2.5.h),
              _buildDialogField(
                controller: _nameController,
                label: 'Company Name',
                hint: 'e.g. My Awesome Store',
                icon: Icons.store_mall_directory_outlined,
                validate: AppValidators.validateCompanyName,
                textCapitalization: TextCapitalization.words,
              ),
              SizedBox(height: 2.h),
              _buildDialogField(
                controller: _gstinController,
                label: 'GSTIN Number',
                hint: 'e.g. 22AAAAA0000A1Z5',
                icon: Icons.receipt_long_outlined,
                validate: AppValidators.validateGSTIN,
                textCapitalization: TextCapitalization.characters,
              ),
              SizedBox(height: 2.h),
              _buildDialogField(
                controller: _upiIdController,
                label: 'UPI ID',
                hint: 'e.g. username@bankname',
                icon: Icons.payments_outlined,
                validate: AppValidators.validateUpiData,
              ),
              SizedBox(height: 2.h),
              _buildDialogField(
                controller: _upiHolderNameController,
                label: 'UPI ID Holder Name',
                hint: 'e.g. Ram Achary',
                icon: Icons.person_outline_rounded,
                validate: AppValidators.validateHolderName,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.words,
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: Text(
            'CANCEL',
            style: TextStyle(color: isDark ? Colors.white70 : Colors.grey[700]),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isDark ? colorScheme.surfaceBright : Colors.indigo,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.5.h),
            elevation: 0,
          ),
          onPressed: _isSaving ? null : _handleSave,
          child: _isSaving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'SAVE DETAILS',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
        ),
      ],
    );
  }
}