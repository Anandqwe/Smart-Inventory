import 'package:flutter/foundation.dart';
import 'package:smart_inventory/services/smart_restock_model.dart';
import '../database/database_sync.dart';

class AnalyticsSyncService {
  AnalyticsSyncService._();
  static final AnalyticsSyncService instance = AnalyticsSyncService._();

  SmartRestockResponse? _cachedResponse;
  int _dataVersion = 1;
  int _syncedVersion = 0;
  Future<SmartRestockResponse?>? _inFlightSync;

  bool get hasPendingChanges => _syncedVersion < _dataVersion;

  void markDirty() {
    _dataVersion++;
  }

  void prefetchOnStartup() {
    getAnalytics().catchError((_) => null);
  }

  Future<SmartRestockResponse?> getAnalytics({bool forceRefresh = false}) async {
    // 1. Instant load from memory if clean and cached
    if (!forceRefresh && !hasPendingChanges && _cachedResponse != null) {
      return _cachedResponse;
    }

    // 2. If a sync is already running, wait for it.
    //    Only return its result if no newer mutation happened while it ran.
    if (_inFlightSync != null) {
      final result = await _inFlightSync!;
      if (!forceRefresh && !hasPendingChanges && result != null) {
        return result;
      }
    }

    // 3. Upload and parse. Loop ensures any mutation occurring mid-upload
    //    triggers a follow-up sync for the newer _dataVersion.
    while (true) {
      if (_inFlightSync != null) {
        final result = await _inFlightSync!;
        if (!hasPendingChanges && result != null) {
          return result;
        }
        continue;
      }

      final int targetVersion = _dataVersion;
      final Future<SmartRestockResponse?> currentSync = _uploadAndParse();
      _inFlightSync = currentSync;

      try {
        final result = await currentSync;
        if (result != null) {
          _cachedResponse = result;
          if (targetVersion > _syncedVersion) {
            _syncedVersion = targetVersion;
          }
        }

        // Stop if the upload failed (offline/timeout) or we are now up to date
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

  Future<SmartRestockResponse?> _uploadAndParse() async {
    final String? jsonString =
    await DatabaseSyncService.uploadDatabaseToPython();
    if (jsonString == null || jsonString.trim().isEmpty) return null;

    return compute(SmartRestockResponse.parseFromJsonString, jsonString);
  }
}