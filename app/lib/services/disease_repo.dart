import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DiseaseInfo {
  final String key;
  final String nameBn;
  final String nameEn;
  final String cause;
  final List<String> symptoms;
  final List<String> remedy;
  final List<String> prevention;

  const DiseaseInfo({
    required this.key,
    required this.nameBn,
    required this.nameEn,
    required this.cause,
    required this.symptoms,
    required this.remedy,
    required this.prevention,
  });

  factory DiseaseInfo.fromJson(String key, Map<String, dynamic> j) => DiseaseInfo(
        key: key,
        nameBn: j['name_bn'] as String,
        nameEn: j['name_en'] as String,
        cause: (j['cause'] ?? '') as String,
        symptoms: List<String>.from(j['symptoms'] ?? const []),
        remedy: List<String>.from(j['remedy'] ?? const []),
        prevention: List<String>.from(j['prevention'] ?? const []),
      );
}

/// রোগের তথ্য: অ্যাপের ভেতরে রাখা JSON থেকে (অফলাইন)।
/// অনলাইনে backend থেকে নতুন version এলে সেটা cache করে ব্যবহার করে।
class DiseaseRepo {
  DiseaseRepo._();
  static final DiseaseRepo instance = DiseaseRepo._();

  static const _cacheKey = 'diseases_json_cache';
  Map<String, DiseaseInfo> _items = {};
  int version = 0;
  String source = '';
  String helpline = '';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final bundled = await rootBundle.loadString('assets/data/diseases.json');
    final cached = prefs.getString(_cacheKey);
    _parse(bundled);
    if (cached != null) {
      try {
        final cv = (jsonDecode(cached) as Map<String, dynamic>)['version'] as int;
        if (cv > version) _parse(cached);
      } catch (_) {}
    }
  }

  void _parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    version = j['version'] as int;
    source = (j['source'] ?? '') as String;
    helpline = (j['helpline'] ?? '') as String;
    final d = j['diseases'] as Map<String, dynamic>;
    _items = d.map((k, v) => MapEntry(k, DiseaseInfo.fromJson(k, v as Map<String, dynamic>)));
  }

  /// সার্ভার থেকে আসা নতুন তথ্য সংরক্ষণ (নতুন version হলে)।
  Future<bool> updateFromServer(String raw) async {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final v = j['version'] as int;
    if (v <= version) return false;
    _parse(raw);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, raw);
    return true;
  }

  DiseaseInfo? get(String key) => _items[key];
}
