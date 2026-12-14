import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/diagnosis.dart';
import '../services/classifier.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../services/voice_service.dart';
import 'history_screen.dart';
import 'result_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _picker = ImagePicker();
  bool _online = false;
  bool _busy = false;
  bool _listening = false;
  String _heard = '';
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    SyncService.instance.isOnline().then(_setOnline);
    _sub = SyncService.instance.onlineChanges.listen(_setOnline);
  }

  void _setOnline(bool v) {
    if (!mounted) return;
    final cameOnline = v && !_online;
    setState(() => _online = v);
    if (cameOnline) SyncService.instance.syncNow(); // নীরবে sync
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _pick(ImageSource source) async {
    if (!Classifier.instance.isReady) {
      _snack(Classifier.instance.loadError ?? 'মডেল প্রস্তুত নয়');
      return;
    }
    final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 92);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await file.readAsBytes();
      final pred = await Classifier.instance.predict(bytes);
      final path = await DbService.instance.saveImage(bytes);
      await DbService.instance.insert(Diagnosis(
        imagePath: path,
        label: pred.label,
        confidence: pred.confidence,
        isUnknown: pred.isUnknown,
        createdAt: DateTime.now(),
      ));
      if (_online) SyncService.instance.syncNow();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(prediction: pred)));
    } catch (e) {
      _snack('সমস্যা হয়েছে: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _voice() async {
    if (!_online) {
      _snack('মুখে নির্দেশ দিতে ইন্টারনেট লাগবে। অফলাইনে বাটন ব্যবহার করুন।');
      return;
    }
    if (_listening) {
      await VoiceService.instance.stopListening();
      setState(() => _listening = false);
      return;
    }
    setState(() {
      _listening = true;
      _heard = '';
    });
    final ok = await VoiceService.instance.listen(
      onPartial: (w) => setState(() => _heard = w),
      onFinal: (w) {
        setState(() {
          _heard = w;
          _listening = false;
        });
        _handleCommand(VoiceService.parse(w));
      },
    );
    if (!ok) {
      setState(() => _listening = false);
      _snack('মাইক্রোফোন চালু করা যায়নি');
    }
  }

  void _handleCommand(VoiceCommand c) {
    switch (c) {
      case VoiceCommand.camera:
        _pick(ImageSource.camera);
      case VoiceCommand.gallery:
        _pick(ImageSource.gallery);
      case VoiceCommand.history:
        Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen()));
      case VoiceCommand.repeat:
      case VoiceCommand.remedy:
        VoiceService.instance.speak('আগে একটি পাতার ছবি তুলুন। তারপর ফলাফল শোনাতে পারব।');
      case VoiceCommand.unknown:
        VoiceService.instance.speak('বুঝতে পারিনি। বলুন: ছবি তুলুন, গ্যালারি, অথবা ইতিহাস।');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('কৃষকের বন্ধু'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Chip(
              avatar: Icon(_online ? Icons.wifi : Icons.wifi_off, size: 18),
              label: Text(_online ? 'অনলাইন' : 'অফলাইন'),
              visualDensity: VisualDensity.compact,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'সেটিংস',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _voice,
        backgroundColor: _listening ? cs.error : (_online ? cs.primary : cs.surfaceContainerHighest),
        foregroundColor: _listening ? cs.onError : (_online ? cs.onPrimary : cs.onSurfaceVariant),
        icon: Icon(_listening ? Icons.stop : Icons.mic),
        label: Text(_listening ? 'শুনছি...' : 'মুখে বলুন'),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
            children: [
              Icon(Icons.grass, size: 72, color: cs.primary),
              const SizedBox(height: 8),
              Text('ধানের পাতার ছবি তুলুন,\nরোগ ও প্রতিকার জেনে নিন',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text('ইন্টারনেট ছাড়াই কাজ করে',
                  textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
              if (Classifier.instance.loadError != null) ...[
                const SizedBox(height: 12),
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(Classifier.instance.loadError!),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              _BigButton(
                icon: Icons.photo_camera,
                label: 'ছবি তুলুন',
                onTap: _busy ? null : () => _pick(ImageSource.camera),
                filled: true,
              ),
              const SizedBox(height: 14),
              _BigButton(
                icon: Icons.photo_library,
                label: 'গ্যালারি থেকে নিন',
                onTap: _busy ? null : () => _pick(ImageSource.gallery),
              ),
              const SizedBox(height: 14),
              _BigButton(
                icon: Icons.history,
                label: 'আগের ফলাফল',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'ভালো ফলাফলের জন্য: একটি পাতা কাছ থেকে, দিনের আলোতে, ঝাপসা ছাড়া তুলুন।'
                    '${_online ? '\nমুখে বলুন: "ছবি তুলুন", "গ্যালারি", "ইতিহাস"' : ''}',
                  ),
                ),
              ),
              if (_heard.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('শুনেছি: "$_heard"', textAlign: TextAlign.center),
                ),
            ],
          ),
          if (_busy)
            Container(
              color: Colors.black38,
              alignment: Alignment.center,
              child: const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('পাতা পরীক্ষা করা হচ্ছে...'),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  const _BigButton({required this.icon, required this.label, this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(64)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 20)),
    );
    return filled
        ? FilledButton.icon(onPressed: onTap, icon: Icon(icon, size: 28), label: Text(label), style: style)
        : OutlinedButton.icon(onPressed: onTap, icon: Icon(icon, size: 28), label: Text(label), style: style);
  }
}
