import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateService {
  static const String currentVersion = '1.2.2';
  static const String githubUser = 'Mega-Gangar';
  static const String repoName = 'Smart-Inventory';
  static const Duration _requestTimeout = Duration(seconds: 15);

  static const String _envUpdateUrl = String.fromEnvironment(
    'UPDATE_URL',
    defaultValue: '',
  );

  static bool _isChecking = false;

  static Uri? _resolveUpdateUri() {
    final String rawUrl = _envUpdateUrl.trim().isNotEmpty
        ? _envUpdateUrl.trim()
        : 'https://api.github.com/repos/$githubUser/$repoName/releases/latest';

    final Uri? uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
    if (!kDebugMode && uri.scheme != 'https') return null;
    return uri;
  }

  /// Compares semantic versions (e.g., "1.2.10" > "1.2.2").
  static bool _isNewerVersion(String latest, String current) {
    List<int> parseParts(String version) {
      final cleaned = version.trim().replaceFirst(RegExp(r'^[vV]'), '');
      final core = cleaned.split('-').first;
      return core.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    }

    final latestParts = parseParts(latest);
    final currentParts = parseParts(current);
    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;

    for (int i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l != c) return l > c;
    }
    return false;
  }

  static void _showSnackBar(
    BuildContext context,
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Future<void> checkForUpdates(BuildContext context) async {
    if (_isChecking) return;
    _isChecking = true;

    final colorScheme = Theme.of(context).colorScheme;

    _showSnackBar(
      context,
      'Checking for updates...',
      duration: const Duration(seconds: 1),
    );

    try {
      final Uri? url = _resolveUpdateUri();
      if (url == null) {
        _showSnackBar(
          context,
          'Update URL is not configured.',
          backgroundColor: colorScheme.error,
        );
        return;
      }

      final response = await http
          .get(
            url,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Smart-Inventory/$currentVersion',
            },
          )
          .timeout(_requestTimeout);

      if (!context.mounted) return;

      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('UpdateService: HTTP ${response.statusCode}');
        }
        _showSnackBar(
          context,
          'Unable to check for updates right now.',
          backgroundColor: colorScheme.error,
        );
        return;
      }

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const FormatException('Unexpected update response format.');
      }

      final String rawTag = (decoded['tag_name'] ?? '').toString().trim();
      final String downloadUrl = (decoded['html_url'] ?? '').toString().trim();
      final String latestVersion = rawTag.replaceFirst(RegExp(r'^[vV]'), '');

      final Uri? downloadUri = Uri.tryParse(downloadUrl);
      final bool isValidDownloadUri =
          downloadUri != null &&
          downloadUri.scheme == 'https' &&
          downloadUri.hasAuthority;

      if (latestVersion.isNotEmpty &&
          isValidDownloadUri &&
          _isNewerVersion(latestVersion, currentVersion)) {
        _showUpdateDialog(context, latestVersion, downloadUri);
      } else {
        _showSnackBar(
          context,
          'You are on the latest update!',
          backgroundColor: Colors.green[600],
        );
      }
    } on TimeoutException {
      _showSnackBar(
        context,
        'Update check timed out. Please try again.',
        backgroundColor: colorScheme.error,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UpdateService: Failed to check for updates: $e');
      }
      _showSnackBar(
        context,
        'Error while checking for update.',
        backgroundColor: colorScheme.error,
      );
    } finally {
      _isChecking = false;
    }
  }

  static void _showUpdateDialog(
    BuildContext context,
    String version,
    Uri downloadUri,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor:
            Theme.of(dialogCtx).dialogTheme.backgroundColor ??
            colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        title: Container(
          padding: EdgeInsets.all(4.w),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceBright : Colors.indigo,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              const Icon(Icons.system_update_rounded, color: Colors.white),
              SizedBox(width: 3.w),
              Text(
                'New Update',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 2.h),
              Icon(
                Icons.rocket_launch_rounded,
                color: isDark ? Colors.white : Colors.indigo,
                size: 40.sp,
              ),
              SizedBox(height: 2.h),
              Text(
                'Version $version is here!',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17.sp,
                  color: colorScheme.onSurface,
                ),
              ),
              SizedBox(height: 1.h),
              Text(
                "We've added new features and fixed bugs to improve your experience.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.grey[600],
                  fontSize: 15.sp,
                ),
              ),
            ],
          ),
        ),
        actionsPadding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
        actions: [
          Row(
            children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.symmetric(vertical: 1.3.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: Text(
                    'LATER',
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white60 : Colors.grey[700],
                    ),
                  ),
                ),
              ),
              SizedBox(width: 4.w),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? colorScheme.surfaceBright
                        : Colors.indigo,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: 1.5.h),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    try {
                      final launched = await launchUrl(
                        downloadUri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (launched && dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                      } else if (!launched && context.mounted) {
                        _showSnackBar(
                          context,
                          'Could not open update link.',
                          backgroundColor: colorScheme.error,
                        );
                      }
                    } catch (e) {
                      if (kDebugMode) {
                        debugPrint('Could not launch updater link: $e');
                      }
                    }
                  },
                  child: Text(
                    'UPDATE NOW',
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}