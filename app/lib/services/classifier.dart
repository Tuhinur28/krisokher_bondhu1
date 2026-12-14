import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

/// মডেলের একটি ফলাফল।
class Prediction {
  final int index;
  final String label; // ইংরেজি class নাম, যেমন Leaf_Blast
  final double confidence;
  final List<double> probs;
  final bool isUnknown; // ধানের পাতা নয় / অনিশ্চিত
  final Uint8List originalPng; // দেখানোর জন্য ছবি
  final Uint8List overlayPng; // heatmap বসানো ছবি
  final int inferenceMs;

  const Prediction({
    required this.index,
    required this.label,
    required this.confidence,
    required this.probs,
    required this.isUnknown,
    required this.originalPng,
    required this.overlayPng,
    required this.inferenceMs,
  });
}

/// ফোনের ভেতরে (অফলাইনে) TFLite মডেল চালায় এবং CAM heatmap বানায়।
///
/// মডেলের দুটি output:
///   1. probabilities  — shape [1, C]
///   2. সব class-এর CAM — shape [1, 7, 7, C]
/// Output-এর ক্রম converter বদলে দিতে পারে, তাই shape দেখে চেনা হয়।
class Classifier {
  Classifier._();
  static final Classifier instance = Classifier._();

  static const _modelAsset = 'assets/models/krishoker_bondhu.tflite';
  static const _infoAsset = 'assets/models/model_info.json';
  static const _displaySize = 448;

  Interpreter? _interpreter;
  List<String> labels = const [];
  Map<String, String> labelsBn = const {};
  double threshold = 0.6;
  int notRiceIndex = 6;
  int inputSize = 224;
  String modelName = '';
  Map<String, dynamic> info = const {};
  String? loadError;

  int _probsIdx = 1;
  int _camsIdx = 0;
  List<int> _camShape = const [1, 7, 7, 7];

  bool get isReady => _interpreter != null;

  Future<void> load() async {
    try {
      info = jsonDecode(await rootBundle.loadString(_infoAsset)) as Map<String, dynamic>;
      labels = List<String>.from(info['classes'] as List);
      labelsBn = Map<String, String>.from(info['classes_bn'] as Map);
      threshold = (info['threshold'] as num).toDouble();
      notRiceIndex = info['not_rice_index'] as int;
      inputSize = info['input_size'] as int;
      modelName = (info['model'] ?? '').toString();

      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(_modelAsset, options: options);

      final outs = _interpreter!.getOutputTensors();
      for (var i = 0; i < outs.length; i++) {
        if (outs[i].shape.length == 2) {
          _probsIdx = i;
        } else {
          _camsIdx = i;
          _camShape = outs[i].shape;
        }
      }
      loadError = null;
    } catch (e) {
      loadError = 'মডেল লোড করা যায়নি: $e';
      _interpreter = null;
    }
  }

  String nameBn(String label) => labelsBn[label] ?? label;

  Future<Prediction> predict(Uint8List bytes) async {
    if (_interpreter == null) {
      throw StateError(loadError ?? 'মডেল প্রস্তুত নয়');
    }
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException('ছবিটি পড়া যায়নি');
    final oriented = img.bakeOrientation(decoded);

    // ১) মডেলের ইনপুট: 224x224 RGB, 0–255 (training-এর মতোই পুরো ছবি resize)
    final resized = img.copyResize(oriented,
        width: inputSize, height: inputSize, interpolation: img.Interpolation.linear);
    final input = Float32List(inputSize * inputSize * 3);
    var k = 0;
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final p = resized.getPixel(x, y);
        input[k++] = p.r.toDouble();
        input[k++] = p.g.toDouble();
        input[k++] = p.b.toDouble();
      }
    }

    // ২) Output buffer
    final n = labels.length;
    final probsOut = [List<double>.filled(n, 0.0)];
    final camsOut = List.generate(
      1,
      (_) => List.generate(
        _camShape[1],
        (_) => List.generate(_camShape[2], (_) => List<double>.filled(_camShape[3], 0.0)),
      ),
    );

    final sw = Stopwatch()..start();
    _interpreter!.runForMultipleInputs(
      [input.reshape([1, inputSize, inputSize, 3])],
      {_probsIdx: probsOut, _camsIdx: camsOut},
    );
    sw.stop();

    final probs = probsOut[0].map((e) => e.toDouble()).toList();
    var best = 0;
    for (var i = 1; i < n; i++) {
      if (probs[i] > probs[best]) best = i;
    }
    final conf = probs[best];
    final unknown = best == notRiceIndex || conf < threshold;

    // ৩) Heatmap: নির্বাচিত class-এর CAM
    final gh = _camShape[1], gw = _camShape[2];
    final cam = List.generate(gh, (h) => List.generate(gw, (w) => math.max(0.0, camsOut[0][h][w][best].toDouble())));
    var mx = 0.0;
    for (final row in cam) {
      for (final v in row) {
        if (v > mx) mx = v;
      }
    }
    if (mx > 0) {
      for (final row in cam) {
        for (var i = 0; i < row.length; i++) {
          row[i] /= mx;
        }
      }
    }

    final display = img.copyResize(oriented,
        width: _displaySize, height: _displaySize, interpolation: img.Interpolation.linear);
    final overlay = _overlay(display, cam);

    return Prediction(
      index: best,
      label: labels[best],
      confidence: conf,
      probs: probs,
      isUnknown: unknown,
      originalPng: Uint8List.fromList(img.encodeJpg(display, quality: 90)),
      overlayPng: Uint8List.fromList(img.encodeJpg(overlay, quality: 90)),
      inferenceMs: sw.elapsedMilliseconds,
    );
  }

  /// 7x7 CAM-কে bilinear upsample করে jet colormap দিয়ে ছবির ওপর বসায়।
  img.Image _overlay(img.Image base, List<List<double>> cam) {
    final out = img.Image.from(base);
    final gh = cam.length, gw = cam[0].length;
    final w = base.width, h = base.height;
    for (var y = 0; y < h; y++) {
      final gy = ((y + 0.5) * gh / h - 0.5).clamp(0.0, gh - 1.0);
      final y0 = gy.floor(), y1 = math.min(y0 + 1, gh - 1);
      final fy = gy - y0;
      for (var x = 0; x < w; x++) {
        final gx = ((x + 0.5) * gw / w - 0.5).clamp(0.0, gw - 1.0);
        final x0 = gx.floor(), x1 = math.min(x0 + 1, gw - 1);
        final fx = gx - x0;
        final v = cam[y0][x0] * (1 - fx) * (1 - fy) +
            cam[y0][x1] * fx * (1 - fy) +
            cam[y1][x0] * (1 - fx) * fy +
            cam[y1][x1] * fx * fy;
        final c = _jet(v);
        final p = base.getPixel(x, y);
        const a = 0.45;
        out.setPixelRgb(
          x,
          y,
          (p.r * (1 - a) + c[0] * a).round(),
          (p.g * (1 - a) + c[1] * a).round(),
          (p.b * (1 - a) + c[2] * a).round(),
        );
      }
    }
    return out;
  }

  static List<int> _jet(double v) {
    v = v.clamp(0.0, 1.0);
    double ch(double t) => (1.5 - (4 * v - t).abs()).clamp(0.0, 1.0);
    return [(ch(3) * 255).round(), (ch(2) * 255).round(), (ch(1) * 255).round()];
  }
}
