import 'dart:io';

import 'package:flutter/material.dart';

import '../models/diagnosis.dart';
import '../services/classifier.dart';
import '../services/db_service.dart';
import '../services/disease_repo.dart';
import '../utils.dart';
import 'result_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<Diagnosis>> _future = DbService.instance.all();

  Future<void> _open(Diagnosis d) async {
    final file = File(d.imagePath);
    if (!await file.exists()) return;
    final pred = await Classifier.instance.predict(await file.readAsBytes());
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ResultScreen(prediction: pred, autoSpeak: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('আগের ফলাফল')),
      body: RefreshIndicator(
        onRefresh: () async => setState(() => _future = DbService.instance.all()),
        child: FutureBuilder<List<Diagnosis>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final items = snap.data!;
            if (items.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 120),
                Center(child: Text('এখনো কোনো ফলাফল নেই')),
              ]);
            }
            return ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final d = items[i];
                final name = d.isUnknown
                    ? 'চিনতে পারিনি'
                    : (DiseaseRepo.instance.get(d.label)?.nameBn ?? Classifier.instance.nameBn(d.label));
                return ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(File(d.imagePath), width: 56, height: 56, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported)),
                  ),
                  title: Text(name),
                  subtitle: Text('${bnDate(d.createdAt)}  •  ${bnPercent(d.confidence)}'),
                  trailing: Icon(d.synced ? Icons.cloud_done : Icons.cloud_off,
                      color: d.synced ? Colors.green : Colors.grey),
                  onTap: () => _open(d),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
