import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'native_health_bridge.dart';
import 'session_service.dart';

/// Keeps Health Connect data (Samsung Health, Fitbit, Wear OS watches) flowing
/// to the server while the app is open, without asking for permissions again.
class HealthAutoSync {
  static const _lastSyncPrefix = 'wmax_health_connect_last_sync_';
  static const _lastReceiptPrefix = 'wmax_health_connect_last_receipt_';
  static const interval = Duration(minutes: 15);
  static bool _running = false;

  static Future<Map<String, dynamic>?> readLastReceipt() async {
    final prefs = await SharedPreferences.getInstance();
    final patientId = await SessionService.getSelectedPatientId();
    if (patientId == null || patientId.isEmpty) return null;
    final raw = prefs.getString('$_lastReceiptPrefix$patientId');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  /// Hours of history to read: since the last successful upload plus an
  /// overlap hour, so records written late by the watch app are not missed.
  /// Server-side idempotency makes the overlap harmless.
  static int windowHours(DateTime? lastSync, DateTime now) {
    if (lastSync == null) return 24;
    final hours = now.difference(lastSync).inMinutes / 60;
    return (hours.ceil() + 1).clamp(2, 72);
  }

  static bool isDue(DateTime? lastSync, DateTime now) =>
      lastSync == null || now.difference(lastSync) >= interval;

  /// Returns true when an upload ran and succeeded.
  static Future<bool> syncIfDue({required String deviceToken}) async {
    if (_running) return false;
    _running = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final patientId = await SessionService.getSelectedPatientId();
      if (patientId == null || patientId.isEmpty) return false;
      final syncKey = '$_lastSyncPrefix$patientId';
      final receiptKey = '$_lastReceiptPrefix$patientId';
      final raw = prefs.getString(syncKey);
      final lastSync = raw == null ? null : DateTime.tryParse(raw);
      final now = DateTime.now();
      if (!isDue(lastSync, now)) return false;

      final platform = await NativeHealthBridge.getHealthPlatformStatus();
      if (platform['wear_os_device'] == true ||
          platform['health_connect_available'] != true) {
        return false;
      }
      final granted = await NativeHealthBridge.grantedHealthDataPermissions();
      if (granted.isEmpty) return false;

      final receipt = await NativeHealthBridge.syncRecentHealthData(
        deviceToken: deviceToken,
        hours: windowHours(lastSync, now),
      );
      await prefs.setString(syncKey, now.toUtc().toIso8601String());
      await prefs.setString(
        receiptKey,
        jsonEncode({...receipt, 'synced_at': now.toUtc().toIso8601String()}),
      );
      return true;
    } catch (_) {
      // Leave the timestamp unchanged so the next refresh retries the window.
      return false;
    } finally {
      _running = false;
    }
  }
}
