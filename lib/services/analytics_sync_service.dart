import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_inventory/services/smart_restock_model.dart';
import '../database/database_sync.dart';

class AnalyticsSyncService {
  AnalyticsSyncService._();
  static final AnalyticsSyncService instance = AnalyticsSyncService._();

  static const String _cacheJsonKey = 'analytics_cached_json';
  static const String _dirtyFlagKey = 'analytics_is_dirty';

  SmartRestockResponse? _cachedResponse;
  int _dataVersion = 1;
  int _syncedVersion = 0;
  bool _diskLoaded = false;
  bool _mutatedInSession = false;
  Future<void>? _diskLoadFuture;
  Future<SmartRestockResponse?>? _inFlightSync;

  bool get hasPendingChanges => _syncedVersion < _dataVersion;

  /// Marks analytics stale in memory immediately and persists the flag to disk.
  void markDirty() {
    _mutatedInSession = true;
    _dataVersion++;
    _persistDirtyFlag(true);
  }

  /// Warms up RAM cache from disk if clean, or triggers a background upload if dirty.
  void prefetchOnStartup() {
    getAnalytics().catchError((_) => null);
  }

  Future<SmartRestockResponse?> getAnalytics({bool forceRefresh = false}) async {
    await _ensureDiskLoaded();

    // 1. Instant load from memory if clean and cached
    if (!forceRefresh && !hasPendingChanges && _cachedResponse != null) {
      return _cachedResponse;
    }

    // 2. If a sync is already running, wait for it
    if (_inFlightSync != null) {
      final result = await _inFlightSync!;
      if (!forceRefresh && !hasPendingChanges && result != null) {
        return result;
      }
    }

    // 3. Upload, parse, and persist to disk. Loop handles mid-flight mutations.
    while (true) {
      if (_inFlightSync != null) {
        final result = await _inFlightSync!;
        if (!hasPendingChanges && result != null) {
          return result;
        }
        continue;
      }

      final int targetVersion = _dataVersion;
      final Future<SmartRestockResponse?> currentSync = _uploadParseAndCache(
        targetVersion,
      );
      _inFlightSync = currentSync;

      try {
        final result = await currentSync;
        if (result != null) {
          _cachedResponse = result;
          if (targetVersion > _syncedVersion) {
            _syncedVersion = targetVersion;
          }
        }

        if (result == null || !hasPendingChanges) {
          return result;
        }
      } finally {
        if (identical(_inFlightSync, currentSync)) {
          _inFlightSync = null;
        }
      }
    }
  }

  Future<void> _ensureDiskLoaded() async {
    if (_diskLoaded) return;
    _diskLoadFuture ??= _loadFromDisk();
    await _diskLoadFuture;
  }

  Future<void> _loadFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool isDirtyOnDisk = prefs.getBool(_dirtyFlagKey) ?? true;
      final String? cachedJson = prefs.getString(_cacheJsonKey);

      // Only restore if no DB write happened in this session while disk was loading
      if (!_mutatedInSession &&
          !isDirtyOnDisk &&
          cachedJson != null &&
          cachedJson.trim().isNotEmpty) {
        _cachedResponse = await compute(
          SmartRestockResponse.parseFromJsonString,
          cachedJson,
        );
        _syncedVersion = _dataVersion;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AnalyticsSyncService: Failed to restore disk cache: $e');
      }
    } finally {
      _diskLoaded = true;
    }
  }

  Future<SmartRestockResponse?> _uploadParseAndCache(int targetVersion) async {
    final String? jsonString =
    await DatabaseSyncService.uploadDatabaseToPython();
    if (jsonString == null || jsonString.trim().isEmpty) return null;

    final parsed = await compute(
      SmartRestockResponse.parseFromJsonString,
      jsonString,
    );

    // Persist the raw JSON; only clear the dirty flag if no newer sale occurred
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheJsonKey, jsonString);
      if (targetVersion == _dataVersion) {
        await prefs.setBool(_dirtyFlagKey, false);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AnalyticsSyncService: Failed to write disk cache: $e');
      }
    }

    return parsed;
  }

  void _persistDirtyFlag(bool isDirty) {
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(_dirtyFlagKey, isDirty))
        .catchError((_) => false);
  }
}