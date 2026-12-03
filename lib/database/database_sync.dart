import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'database_helper.dart';

class DatabaseSyncService {
  static const String _dbFileName = 'business.db';
  static const Duration _defaultTimeout = Duration(seconds: 120);

  // Python backend URL injected via --dart-define=BACKEND_URL=...
  static const String backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: '',
  );

  static bool _isUploading = false;

  /// Retrieves the absolute file path of the SQLite database.
  static Future<String> getDatabasePath() async {
    final String databasesPath = await sqflite.getDatabasesPath();
    return join(databasesPath, _dbFileName);
  }

  /// Uploads a consistent snapshot of the local SQLite database to the Python backend.
  static Future<String?> uploadDatabaseToPython({
    String? authToken,
    Duration timeout = _defaultTimeout,
  }) async {
    if (_isUploading) return null;
    _isUploading = true;

    File? tempUploadFile;

    try {
      // 1. Validate backend URL
      final Uri? uri = Uri.tryParse(backendUrl.trim());
      if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
        if (kDebugMode) {
          debugPrint('DatabaseSyncService: Invalid or missing BACKEND_URL.');
        }
        return null;
      }

      if (!kDebugMode && uri.scheme != 'https') {
        if (kDebugMode) {
          debugPrint(
            'DatabaseSyncService: Non-HTTPS BACKEND_URL blocked in release.',
          );
        }
        return null;
      }

      // 2. Verify database exists
      final String dbPath = await getDatabasePath();
      final File dbFile = File(dbPath);
      if (!await dbFile.exists()) {
        return null;
      }

      // 3. Flush WAL into business.db without closing the active connection
      final db = await DBProvider.db.database;
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');

      final String tempPath = join(
        Directory.systemTemp.path,
        'upload_${DateTime.now().millisecondsSinceEpoch}_$_dbFileName',
      );
      tempUploadFile = await dbFile.copy(tempPath);

      // 4. Build multipart request
      final request = http.MultipartRequest('POST', uri);
      if (authToken != null && authToken.isNotEmpty) {
        request.headers[HttpHeaders.authorizationHeader] = 'Bearer $authToken';
      }

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          tempUploadFile.path,
          filename: _dbFileName,
        ),
      );

      // 5. Send with timeout
      final streamedResponse = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamedResponse)
          .timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.body;
      }

      if (kDebugMode) {
        debugPrint(
          'DatabaseSyncService: Upload failed with HTTP ${response.statusCode}.',
        );
      }
      return null;
    } on TimeoutException {
      if (kDebugMode) {
        debugPrint('DatabaseSyncService: Upload timed out.');
      }
      return null;
    } on SocketException catch (e) {
      if (kDebugMode) {
        debugPrint('DatabaseSyncService: Network error: $e');
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DatabaseSyncService: Unexpected error: $e');
      }
      return null;
    } finally {
      _isUploading = false;
      if (tempUploadFile != null) {
        try {
          if (await tempUploadFile.exists()) {
            await tempUploadFile.delete();
          }
        } catch (_) {}
      }
    }
  }
}