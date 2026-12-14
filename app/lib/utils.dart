import 'services/classifier.dart';
import 'services/disease_repo.dart';

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

String toBnDigits(Object n) =>
    n.toString().split('').map((c) {
      final d = int.tryParse(c);
      return d == null ? c : _bnDigits[d];
    }).join();

String bnPercent(double v) => '${toBnDigits((v * 100).round())}%';

String bnDate(DateTime d) {
  String two(int x) => x.toString().padLeft(2, '0');
  return toBnDigits('${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}');
}

/// ফলাফল পড়ে শোনানোর লেখা।
String speechFor(Prediction p, {bool includeRemedy = true}) {
  if (p.isUnknown) {
    return 'দুঃখিত, ছবিটা পরিষ্কার নয় অথবা এটি ধানের পাতা নয়। '
        'দয়া করে একটি ধানের পাতার কাছ থেকে, আলোতে, পরিষ্কার ছবি তুলুন।';
  }
  final info = DiseaseRepo.instance.get(p.label);
  final name = info?.nameBn ?? Classifier.instance.nameBn(p.label);
  final pct = (p.confidence * 100).round();
  if (p.label == 'Healthy') {
    final tips = includeRemedy && info != null ? ' ${info.prevention.take(2).join('। ')}।' : '';
    return 'আপনার ধানের পাতা সুস্থ মনে হচ্ছে। নিশ্চয়তা $pct শতাংশ।$tips';
  }
  final remedy = includeRemedy && info != null ? ' প্রতিকার: ${info.remedy.take(3).join('। ')}।' : '';
  return 'আপনার ধানের পাতায় $name শনাক্ত হয়েছে। নিশ্চয়তা $pct শতাংশ।$remedy';
}

String remedySpeech(Prediction p) {
  final info = DiseaseRepo.instance.get(p.label);
  if (p.isUnknown || info == null) return speechFor(p);
  final list = p.label == 'Healthy' ? info.prevention : info.remedy;
  return '${info.nameBn}। ${list.join('। ')}।';
}
