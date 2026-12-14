import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/diagnosis.dart';

/// ফোনের ভেতরে (অফলাইনে) ইতিহাস সংরক্ষণ — SQLite।
class DbService {
  DbService._();
  static final DbService instance = DbService._();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'krishoker_bondhu.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, v) => db.execute('''
        CREATE TABLE diagnoses(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          image_path TEXT NOT NULL,
          label TEXT NOT NULL,
          confidence REAL NOT NULL,
          is_unknown INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          synced INTEGER NOT NULL DEFAULT 0
        )'''),
    );
    return _db!;
  }

  /// ছবিটা অ্যাপের ফোল্ডারে কপি করে রাখে।
  Future<String> saveImage(Uint8List bytes) async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File(p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}.jpg'));
    await file.writeAsBytes(bytes);
    return file.path;
  }

  Future<int> insert(Diagnosis d) async {
    final m = d.toMap()..remove('id');
    return (await db).insert('diagnoses', m);
  }

  Future<List<Diagnosis>> all() async {
    final rows = await (await db).query('diagnoses', orderBy: 'created_at DESC');
    return rows.map(Diagnosis.fromMap).toList();
  }

  Future<List<Diagnosis>> unsynced() async {
    final rows = await (await db).query('diagnoses', where: 'synced = 0');
    return rows.map(Diagnosis.fromMap).toList();
  }

  Future<void> markSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    final q = List.filled(ids.length, '?').join(',');
    await (await db).rawUpdate('UPDATE diagnoses SET synced = 1 WHERE id IN ($q)', ids);
  }
}
