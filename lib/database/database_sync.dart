import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';

class DatabaseSyncService {
  static const String _dbFileName = 'business.db';
  static const Duration _defaultSendTimeout = Duration(seconds: 120);
  static const Duration _defaultReadTimeout = Duration(seconds: 20);
  static const String _deviceIdKey = 'persistent_device_id';

  // Python backend URL injected via --dart-define=BACKEND_URL=...
  static const String backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: '',
  );

  static bool _isUploading = false;

  static Future<String> getDatabasePath() async {
    final String databasesPath = await sqflite.getDatabasesPath();
    return join(databasesPath, _dbFileName);
  }

  static Future<String> _getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? id = prefs.getString(_deviceIdKey);
    if (id == null || id.isEmpty) {
      final rand = Random.secure();
      id = List<int>.generate(16, (_) => rand.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await prefs.setString(_deviceIdKey, id);
    }
    return id;
  }

  static Future<String?> uploadDatabaseToPython({
    String? authToken,
    Duration sendTimeout = _defaultSendTimeout,
    Duration readTimeout = _defaultReadTimeout,
  }) async {
    if (_isUploading) return null;
    _isUploading = true;

    File? tempUploadFile;
    final client = http.Client();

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
        return null;
      }

      // 2. Verify database exists
      final String dbPath = await getDatabasePath();
      final File dbFile = File(dbPath);
      if (!await dbFile.exists()) {
        if (kDebugMode) {
          debugPrint('DatabaseSyncService: DB not found at $dbPath.');
        }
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
      request.headers['X-Device-ID'] = await _getOrCreateDeviceId();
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

      // 5. Send with explicit client so timeout aborts the socket cleanly
      final streamedResponse = await client.send(request).timeout(sendTimeout);
      final response = await http.Response.fromStream(
        streamedResponse,
      ).timeout(readTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.body;
      }

      if (kDebugMode) {
        debugPrint(
          'DatabaseSyncService: HTTP ${response.statusCode} -> ${response.body}',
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
      client.close();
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