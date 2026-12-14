import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceCommand { camera, gallery, history, repeat, remedy, unknown }

/// বাংলা ভয়েস:
///  - অফলাইন/অনলাইন: অ্যাপ ফলাফল পড়ে শোনায় (Text-to-Speech)
///  - শুধু অনলাইন: কৃষক মুখে নির্দেশ দিতে পারেন (Speech-to-Text)
class VoiceService {
  VoiceService._();
  static final VoiceService instance = VoiceService._();

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();

  bool banglaTts = false;
  bool _sttReady = false;
  String? _sttLocale;

  bool get isListening => _stt.isListening;

  Future<void> init() async {
    try {
      for (final code in ['bn-BD', 'bn-IN', 'bn']) {
        final ok = await _tts.isLanguageAvailable(code);
        if (ok == true) {
          await _tts.setLanguage(code);
          banglaTts = true;
          break;
        }
      }
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
    } catch (_) {
      banglaTts = false;
    }
  }

  Future<void> speak(String text) async {
    await _tts.stop();
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() => _tts.stop();

  Future<bool> _ensureStt() async {
    if (_sttReady) return true;
    _sttReady = await _stt.initialize();
    if (_sttReady) {
      final locales = await _stt.locales();
      for (final l in locales) {
        if (l.localeId.toLowerCase().startsWith('bn')) {
          _sttLocale = l.localeId;
          break;
        }
      }
      _sttLocale ??= 'bn_BD';
    }
    return _sttReady;
  }

  /// মুখের কথা শোনে; শেষ হলে [onFinal] ডাকে।
  Future<bool> listen({
    required void Function(String words) onPartial,
    required void Function(String words) onFinal,
  }) async {
    if (!await _ensureStt()) return false;
    await _tts.stop();
    await _stt.listen(
      localeId: _sttLocale,
      listenFor: const Duration(seconds: 7),
      pauseFor: const Duration(seconds: 3),
      onResult: (r) {
        if (r.finalResult) {
          onFinal(r.recognizedWords);
        } else {
          onPartial(r.recognizedWords);
        }
      },
    );
    return true;
  }

  Future<void> stopListening() => _stt.stop();

  static VoiceCommand parse(String text) {
    final s = text.toLowerCase();
    bool has(List<String> keys) => keys.any(s.contains);
    if (has(['গ্যালারি', 'গ্যালারী', 'gallery'])) return VoiceCommand.gallery;
    if (has(['ইতিহাস', 'আগের', 'history'])) return VoiceCommand.history;
    if (has(['প্রতিকার', 'চিকিৎসা', 'ওষুধ', 'কী করব', 'কি করব'])) return VoiceCommand.remedy;
    if (has(['আবার', 'শোনাও', 'শুনাও', 'repeat'])) return VoiceCommand.repeat;
    if (has(['ছবি', 'ক্যামেরা', 'তোলো', 'তুলুন', 'camera', 'photo'])) return VoiceCommand.camera;
    return VoiceCommand.unknown;
  }
}
