import 'package:flutter/material.dart';

import '../services/classifier.dart';
import '../services/disease_repo.dart';
import '../services/sync_service.dart';
import '../services/voice_service.dart';
import '../utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _url = TextEditingController();
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    SyncService.instance.getServerUrl().then((u) => setState(() => _url.text = u));
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _sync() async {
    await SyncService.instance.setServerUrl(_url.text);
    setState(() => _syncing = true);
    final r = await SyncService.instance.syncNow();
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.message)));
  }

  @override
  Widget build(BuildContext context) {
    final c = Classifier.instance;
    final acc = c.info['tflite_savar_accuracy'];
    return Scaffold(
      appBar: AppBar(title: const Text('সেটিংস')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('সার্ভার (অনলাইন sync)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Server URL',
              hintText: 'http://192.168.0.100:8000',
            ),
            onSubmitted: SyncService.instance.setServerUrl,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _syncing ? null : _sync,
            icon: _syncing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
            label: const Text('সংরক্ষণ ও এখনই sync করো'),
          ),
          const Divider(height: 32),
          Text('মডেল', style: Theme.of(context).textTheme.titleMedium),
          ListTile(title: const Text('মডেল'), trailing: Text(c.modelName.isEmpty ? '-' : c.modelName)),
          ListTile(title: const Text('অবস্থা'), trailing: Text(c.isReady ? 'প্রস্তুত (অফলাইন)' : 'লোড হয়নি')),
          ListTile(
              title: const Text('অনিশ্চয়তার সীমা (threshold)'), trailing: Text(bnPercent(c.threshold))),
          if (acc is num)
            ListTile(title: const Text('সাভারের মাঠের ছবিতে accuracy'), trailing: Text(bnPercent(acc.toDouble()))),
          ListTile(
              title: const Text('রোগ-তথ্যের version'), trailing: Text(toBnDigits(DiseaseRepo.instance.version))),
          const Divider(height: 32),
          Text('ভয়েস', style: Theme.of(context).textTheme.titleMedium),
          ListTile(
            title: const Text('বাংলা কণ্ঠ (TTS)'),
            subtitle: const Text('না থাকলে: ফোনের Settings → Text-to-speech → Speech Services by Google → বাংলা ডাউনলোড'),
            trailing: Icon(VoiceService.instance.banglaTts ? Icons.check_circle : Icons.error,
                color: VoiceService.instance.banglaTts ? Colors.green : Colors.red),
          ),
          const Divider(height: 32),
          const Text('কৃষকের বন্ধু v1.0\nB.Sc in Software Engineering Final Project\nDaffodil International University',
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
