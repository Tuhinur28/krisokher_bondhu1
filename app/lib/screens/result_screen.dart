import 'package:flutter/material.dart';

import '../services/classifier.dart';
import '../services/disease_repo.dart';
import '../services/voice_service.dart';
import '../utils.dart';

class ResultScreen extends StatefulWidget {
  final Prediction prediction;
  final bool autoSpeak;
  const ResultScreen({super.key, required this.prediction, this.autoSpeak = true});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _showHeatmap = true;

  Prediction get p => widget.prediction;

  @override
  void initState() {
    super.initState();
    if (widget.autoSpeak) {
      WidgetsBinding.instance.addPostFrameCallback((_) => VoiceService.instance.speak(speechFor(p)));
    }
  }

  @override
  void dispose() {
    VoiceService.instance.stopSpeaking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final info = DiseaseRepo.instance.get(p.label);
    final healthy = p.label == 'Healthy';
    final headerColor = p.isUnknown
        ? cs.tertiaryContainer
        : healthy
            ? Colors.green.shade100
            : cs.errorContainer;

    return Scaffold(
      appBar: AppBar(title: const Text('ফলাফল')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.memory(
                _showHeatmap && !p.isUnknown && !healthy ? p.overlayPng : p.originalPng,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          ),
          if (!p.isUnknown && !healthy)
            SwitchListTile(
              value: _showHeatmap,
              onChanged: (v) => setState(() => _showHeatmap = v),
              title: const Text('রোগের জায়গা হাইলাইট করো'),
              subtitle: const Text('লাল/হলুদ অংশ দেখে মডেল সিদ্ধান্ত নিয়েছে'),
              secondary: const Icon(Icons.blur_on),
            ),
          const SizedBox(height: 8),
          Card(
            color: headerColor,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.isUnknown ? 'চিনতে পারিনি' : (info?.nameBn ?? Classifier.instance.nameBn(p.label)),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (!p.isUnknown && info != null) Text(info.nameEn),
                  const SizedBox(height: 8),
                  if (p.isUnknown)
                    const Text('ছবিটা পরিষ্কার নয় অথবা এটি ধানের পাতা নয়। '
                        'একটি ধানের পাতার কাছ থেকে, আলোতে, পরিষ্কার ছবি তুলুন।')
                  else ...[
                    Text('নিশ্চয়তা: ${bnPercent(p.confidence)}'),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: p.confidence, minHeight: 8),
                  ],
                ],
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => VoiceService.instance.speak(speechFor(p)),
                  icon: const Icon(Icons.volume_up),
                  label: const FittedBox(fit: BoxFit.scaleDown, child: Text('আবার শোনাও', maxLines: 1)),
                ),
              ),
              const SizedBox(width: 10),
              if (!p.isUnknown)
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => VoiceService.instance.speak(remedySpeech(p)),
                    icon: const Icon(Icons.healing),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(healthy ? 'পরামর্শ শোনাও' : 'প্রতিকার শোনাও', maxLines: 1)),
                  ),
                ),
            ],
          ),
          if (!VoiceService.instance.banglaTts)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('ফোনে বাংলা কণ্ঠ পাওয়া যায়নি — সেটিংসে বাংলা TTS ডাউনলোড করুন।',
                  style: TextStyle(color: cs.error, fontSize: 13)),
            ),
          if (!p.isUnknown && info != null) ...[
            if (info.cause.isNotEmpty) _Section('কারণ', [info.cause], Icons.coronavirus_outlined),
            if (info.symptoms.isNotEmpty) _Section('লক্ষণ', info.symptoms, Icons.search),
            if (info.remedy.isNotEmpty) _Section('প্রতিকার', info.remedy, Icons.healing),
            if (info.prevention.isNotEmpty) _Section('প্রতিরোধ / পরামর্শ', info.prevention, Icons.shield_outlined),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'সূত্র: ${DiseaseRepo.instance.source}\n${DiseaseRepo.instance.helpline}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ],
          _TopPredictions(p),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<String> items;
  final IconData icon;
  const _Section(this.title, this.items, this.icon);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ]),
            const SizedBox(height: 8),
            ...items.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('•  '),
                    Expanded(child: Text(t)),
                  ]),
                )),
          ],
        ),
      ),
    );
  }
}

class _TopPredictions extends StatelessWidget {
  final Prediction p;
  const _TopPredictions(this.p);

  @override
  Widget build(BuildContext context) {
    final c = Classifier.instance;
    final idx = List.generate(p.probs.length, (i) => i)..sort((a, b) => p.probs[b].compareTo(p.probs[a]));
    return ExpansionTile(
      title: const Text('বিস্তারিত (মডেলের হিসাব)'),
      children: [
        ...idx.take(3).map((i) => ListTile(
              dense: true,
              title: Text(c.nameBn(c.labels[i])),
              trailing: Text(bnPercent(p.probs[i])),
            )),
        ListTile(
          dense: true,
          title: const Text('সময় লেগেছে (ফোনে)'),
          trailing: Text('${toBnDigits(p.inferenceMs)} ms'),
        ),
      ],
    );
  }
}
