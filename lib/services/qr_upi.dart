import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/main.dart';
import 'package:smart_inventory/screens/setting_screen.dart';

class QrUpi {
  static final RegExp _upiIdRegex = RegExp(r'^[\w.\-]{2,256}@[a-zA-Z]{2,64}$');

  static String _buildUpiUri({
    required String upiId,
    required String holderName,
    required double amount,
  }) {
    return Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': upiId,
        'pn': holderName,
        'am': amount.toStringAsFixed(2),
        'cu': 'INR',
      },
    ).toString();
  }

  static Future<bool?> showUPIDialog(
    BuildContext context,
    double amount,
  ) async {
    if (amount.isNaN || amount.isInfinite || amount <= 0) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return false;

    final String upiId = (prefs.getString('upiId') ?? '').trim();
    final String rawHolderName = (prefs.getString('upi_holderName') ?? '')
        .trim();
    final String upiHolderName = rawHolderName.isNotEmpty
        ? rawHolderName
        : 'Merchant';

    final bool isConfigured = _upiIdRegex.hasMatch(upiId);
    final String upiUrl = isConfigured
        ? _buildUpiUri(upiId: upiId, holderName: upiHolderName, amount: amount)
        : '';

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        final colorScheme = Theme.of(dialogCtx).colorScheme;
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        final double qrSize = (48.w).clamp(160.0, 220.0);

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            Navigator.pop(dialogCtx, false);
          },
          child: AlertDialog(
            backgroundColor: colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            titlePadding: EdgeInsets.zero,
            title: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? colorScheme.surfaceBright : Colors.indigo,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.qr_code_2_rounded,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isConfigured
                                ? 'Scan to Pay'
                                : 'Configuration Required',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    icon: const CircleAvatar(
                      radius: 14,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.close, color: Colors.white, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            content: SizedBox(
              width: 80.w,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    if (!isConfigured) ...[
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.orange,
                        size: 50.sp,
                      ),
                      const SizedBox(height: 15),
                      Text(
                        'Update UPI ID',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18.sp,
                          color: colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Please set a valid Merchant UPI ID (e.g., name@bank) in settings to accept payments.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                    ] else ...[
                      Text(
                        'Total Payable',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.sp,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        formatter.format(amount),
                        style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.indigo,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Locked light container ensures reliable QR scanning in dark mode
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: Colors.indigo.withValues(alpha: 0.3),
                            width: 2,
                          ),
                        ),
                        child: QrImageView(
                          data: upiUrl,
                          version: QrVersions.auto,
                          size: qrSize,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Colors.black,
                          ),
                          errorStateBuilder: (ctx, err) => const SizedBox(
                            height: 160,
                            child: Center(
                              child: Text(
                                'Unable to generate QR code.',
                                style: TextStyle(color: Colors.black87),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),
                      Text(
                        'Merchant: $upiHolderName',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        upiId,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? colorScheme.surfaceBright
                        : Colors.indigo,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (isConfigured) {
                      Navigator.pop(dialogCtx, true);
                    } else {
                      Navigator.pop(dialogCtx, false);
                      if (context.mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsPage(),
                          ),
                        );
                      }
                    }
                  },
                  child: Text(
                    isConfigured ? 'PAID SUCCESSFULLY' : 'GO TO SETTINGS',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}