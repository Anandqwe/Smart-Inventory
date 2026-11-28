import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';

class DatabaseBackupHelper {
  static const String _dbFileName = 'business.db';
  static const String _sqliteHeader = 'SQLite format 3\u0000';
  static bool _isOperationInProgress = false;

  static void _showSnackBar(
      BuildContext context,
      String message, {
        bool isError = false,
      }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Future<bool> _hasValidSqliteHeader(File file) async {
    try {
      final raf = await file.open(mode: FileMode.read);
      try {
        final bytes = await raf.read(16);
        if (bytes.length < 16) return false;
        return latin1.decode(bytes, allowInvalid: false) == _sqliteHeader;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<void> _deleteSidecarFiles(String dbPath) async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$dbPath$suffix');
      if (await sidecar.exists()) {
        await sidecar.delete();
      }
    }
  }

  static Future<bool> importDatabase(BuildContext context) async {
    if (_isOperationInProgress) return false;
    _isOperationInProgress = true;

    String? rollbackPath;
    String? targetPath;

    try {
      final List<PlatformFile> result = await FilePicker.pickFiles(
        dialogTitle: 'Select Database Backup',
        type: FileType.any,
      );

      if (result.isEmpty) {
        return false; // User canceled the picker
      }

      final String? pickedPath = result.first.path;
      if (pickedPath == null || pickedPath.isEmpty) {
        _showSnackBar(
          context,
          'Unable to access selected file path.',
          isError: true,
        );
        return false;
      }

      final File backupFile = File(pickedPath);
      if (!await backupFile.exists()) {
        _showSnackBar(
          context,
          'Selected backup file does not exist.',
          isError: true,
        );
        return false;
      }

      if (!backupFile.path.toLowerCase().endsWith('.db') ||
          !await _hasValidSqliteHeader(backupFile)) {
        _showSnackBar(
          context,
          'Invalid backup file. Please select a valid .db file.',
          isError: true,
        );
        return false;
      }

      final String databasesPath = await getDatabasesPath();
      targetPath = join(databasesPath, _dbFileName);
      rollbackPath = '$targetPath.bak';

      // Close active SQLite connection so WAL is flushed and file locks release
      await DBProvider.closeDatabase();

      // Create atomic rollback copy before touching live database
      final File currentDb = File(targetPath);
      if (await currentDb.exists()) {
        await currentDb.copy(rollbackPath);
      }

      await _deleteSidecarFiles(targetPath);
      await backupFile.copy(targetPath);

      // Verify restored database opens cleanly before discarding rollback
      await DBProvider.db.database;

      final File rollbackFile = File(rollbackPath);
      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }

      _showSnackBar(context, 'Database restored successfully.');
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Database import failed: $e');
      }

      // Restore previous database if replacement failed
      if (rollbackPath != null && targetPath != null) {
        try {
          final File rollbackFile = File(rollbackPath);
          if (await rollbackFile.exists()) {
            await DBProvider.closeDatabase();
            await _deleteSidecarFiles(targetPath);
            await rollbackFile.copy(targetPath);
            await rollbackFile.delete();
          }
        } catch (_) {}
      }

      _showSnackBar(
        context,
        'Failed to import database backup. Previous data preserved.',
        isError: true,
      );
      return false;
    } finally {
      _isOperationInProgress = false;
    }
  }

  static Future<void> exportDatabase(BuildContext context) async {
    if (_isOperationInProgress) return;
    _isOperationInProgress = true;

    try {
      final String databasesPath = await getDatabasesPath();
      final String dbPath = join(databasesPath, _dbFileName);
      final File dbFile = File(dbPath);

      if (!await dbFile.exists()) {
        _showSnackBar(context, 'Database file not found!', isError: true);
        return;
      }

      // Close active database so pending WAL transactions flush into business.db
      await DBProvider.closeDatabase();

      final params = ShareParams(
        files: [XFile(dbPath)],
        text: 'Smart Inventory Database Backup',
        subject: 'Database Backup',
      );

      await SharePlus.instance.share(params);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Database export failed: $e');
      }
      _showSnackBar(
        context,
        'Failed to export database backup.',
        isError: true,
      );
    } finally {
      _isOperationInProgress = false;
    }
  }
}