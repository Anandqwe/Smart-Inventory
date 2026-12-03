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
    if (!forceRefresh && !hasPendingChanges && _cachedResponse != null) {
      return _cachedResponse;
    }

    if (_inFlightSync != null) {
      return await _inFlightSync!;
    }

    final int targetVersion = _dataVersion;
    _inFlightSync = _uploadAndParse();
    try {
      final result = await _inFlightSync!;
      if (result != null) {
        _cachedResponse = result;
        // Only mark clean if no new sale happened while this upload was in flight
        if (targetVersion == _dataVersion) {
          _syncedVersion = targetVersion;
        }
      }
      return result;
    } finally {
      _inFlightSync = null;
    }
  }

  Future<SmartRestockResponse?> _uploadAndParse() async {
    final String? jsonString =
    await DatabaseSyncService.uploadDatabaseToPython();
    if (jsonString == null || jsonString.trim().isEmpty) return null;

    return compute(SmartRestockResponse.parseFromJsonString, jsonString);
  }
}