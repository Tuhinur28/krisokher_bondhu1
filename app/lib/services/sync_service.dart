import 'dart:convert';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'db_service.dart';
import 'disease_repo.dart';

class SyncResult {
  final bool ok;
  final String message;
  const SyncResult(this.ok, this.message);
}

/// অনলাইন হলে backend-এর সাথে sync:
///  - ফোনে জমা থাকা নির্ণয়গুলো পাঠায়
///  - নতুন রোগ-তথ্য (প্রতিকার) থাকলে নামিয়ে আনে
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _urlKey = 'server_url';
  static const _deviceKey = 'device_id';
  static const defaultUrl = String.fromEnvironment('KB_URL', defaultValue: 'http://192.168.0.100:8000');
  static const _timeout = Duration(seconds: 75);

  bool _running = false;

  Future<String> getServerUrl() async =>
      (await SharedPreferences.getInstance()).getString(_urlKey) ?? defaultUrl;

  Future<void> setServerUrl(String url) async {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    await (await SharedPreferences.getInstance()).setString(_urlKey, u);
  }

  Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_deviceKey);
    if (id == null) {
      final r = Random.secure();
      id = List.generate(12, (_) => r.nextInt(16).toRadixString(16)).join();
      await prefs.setString(_deviceKey, id);
    }
    return id;
  }

  static bool _isOnline(List<ConnectivityResult> r) => r.any((e) => e != ConnectivityResult.none);

  Future<bool> isOnline() async => _isOnline(await Connectivity().checkConnectivity());

  Stream<bool> get onlineChanges => Connectivity().onConnectivityChanged.map(_isOnline);

  Future<SyncResult> syncNow() async {
    if (_running) return const SyncResult(false, 'Sync চলছে...');
    if (!await isOnline()) return const SyncResult(false, 'ইন্টারনেট নেই');
    _running = true;
    try {
      final base = await getServerUrl();
      final pending = await DbService.instance.unsynced();
      var sent = 0;
      if (pending.isNotEmpty) {
        final res = await http
            .post(
              Uri.parse('$base/api/diagnoses/batch'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'device_id': await deviceId(),
                'items': pending.map((d) => d.toApiJson()).toList(),
              }),
            )
            .timeout(_timeout);
        if (res.statusCode != 200) {
          return SyncResult(false, 'সার্ভার ত্রুটি (${res.statusCode})');
        }
        await DbService.instance.markSynced(pending.map((d) => d.id!).toList());
        sent = pending.length;
      }

      var updated = false;
      final t = await http.get(Uri.parse('$base/api/treatments')).timeout(_timeout);
      if (t.statusCode == 200) {
        updated = await DiseaseRepo.instance.updateFromServer(utf8.decode(t.bodyBytes));
      }
      return SyncResult(true, '$sentটি রেকর্ড পাঠানো হয়েছে${updated ? ', রোগের তথ্য আপডেট হয়েছে' : ''}');
    } catch (e) {
      return SyncResult(false, 'সার্ভারে সংযোগ হয়নি');
    } finally {
      _running = false;
    }
  }
}
