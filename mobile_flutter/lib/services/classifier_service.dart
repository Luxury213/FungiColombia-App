import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;
import '../models/fungi_species.dart';
import '../models/prediction_result.dart';
import 'biosecurity_evaluator.dart';

class ModelConfig {
  const ModelConfig({
    required this.modelFile,
    required this.inputHeight,
    required this.inputWidth,
    required this.mean,
    required this.std,
    required this.openSetThreshold,
    required this.labels,
  });

  final String modelFile;
  final int inputHeight;
  final int inputWidth;
  final List<double> mean;
  final List<double> std;
  final double openSetThreshold;
  final List<String> labels;

  factory ModelConfig.fromJson(Map<String, dynamic> json) {
    final size = (json['input_size'] as List<dynamic>? ?? [224, 224])
        .map((e) => (e as num).toInt())
        .toList();
    return ModelConfig(
      modelFile: json['model_file'] as String,
      inputHeight: size.isNotEmpty ? size[0] : 224,
      inputWidth: size.length > 1 ? size[1] : 224,
      mean: (json['mean'] as List<dynamic>? ?? [0.485, 0.456, 0.406])
          .map((e) => (e as num).toDouble())
          .toList(),
      std: (json['std'] as List<dynamic>? ?? [0.229, 0.224, 0.225])
          .map((e) => (e as num).toDouble())
          .toList(),
      openSetThreshold:
          (json['open_set_confidence_threshold'] as num?)?.toDouble() ??
              BiosecurityEvaluator.defaultOpenSetThreshold,
      labels: (json['labels'] as List<dynamic>)
          .map((e) => e.toString())
          .toList(growable: false),
    );
  }
}

class ClassifierService {
  ClassifierService({this.configAssetPath = 'assets/models/fungicolombia_config.json'});

  final String configAssetPath;
  final OnnxRuntime _ort = OnnxRuntime();

  OrtSession? _session;
  ModelConfig? _config;
  String? _inputName;
  String? _outputName;
  bool _isReady = false;
  String? _loadError;

  bool get isReady => _isReady;
  String? get loadError => _loadError;
  ModelConfig? get config => _config;

  Future<void> initialize() async {
    try {
      final rawConfig = await rootBundle.loadString(configAssetPath);
      final cfg = ModelConfig.fromJson(
        jsonDecode(rawConfig) as Map<String, dynamic>,
      );
      final modelAsset = 'assets/models/${cfg.modelFile}';
      final session = await _ort.createSessionFromAsset(modelAsset);

      _config = cfg;
      _session = session;
      _inputName =
          session.inputNames.isNotEmpty ? session.inputNames.first : 'image';
      _outputName = session.outputNames.isNotEmpty
          ? session.outputNames.first
          : 'probabilities';
      _isReady = true;
      _loadError = null;
    } catch (e) {
      _isReady = false;
      _loadError =
          'Modelo ONNX aún no empaquetado en assets/models/ ($e). La guía de 28 especies sigue 100% disponible offline.';
    }
  }

  /// Preprocesses raw image bytes into NCHW [1, 3, H, W] Float32List
  /// using a centered square crop followed by bilinear resize.
  static Float32List preprocessBytes({
    required Uint8List imageBytes,
    required int width,
    required int height,
    required List<double> mean,
    required List<double> std,
  }) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('No se pudo decodificar la imagen seleccionada.');
    }

    final oriented = img.bakeOrientation(decoded);
    final cropSize = math.min(oriented.width, oriented.height);
    final offsetX = (oriented.width - cropSize) ~/ 2;
    final offsetY = (oriented.height - cropSize) ~/ 2;
    final cropped = img.copyCrop(
      oriented,
      x: offsetX,
      y: offsetY,
      width: cropSize,
      height: cropSize,
    );

    final resized = img.copyResize(
      cropped,
      width: width,
      height: height,
      interpolation: cropSize > width
          ? img.Interpolation.average
          : img.Interpolation.linear,
    );

    final planeSize = width * height;
    final tensor = Float32List(3 * planeSize);

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = resized.getPixel(x, y);
        final idx = y * width + x;
        tensor[idx] = ((pixel.r / 255.0) - mean[0]) / std[0];
        tensor[planeSize + idx] = ((pixel.g / 255.0) - mean[1]) / std[1];
        tensor[2 * planeSize + idx] = ((pixel.b / 255.0) - mean[2]) / std[2];
      }
    }
    return tensor;
  }

  static List<double> ensureProbabilities(List<double> raw) {
    if (raw.isEmpty) return raw;
    final sum = raw.fold<double>(0.0, (a, b) => a + b);
    final allNonNegative = raw.every((v) => v >= -1e-5);
    if (allNonNegative && (sum - 1.0).abs() < 1e-2) {
      return raw.map((v) => v.clamp(0.0, 1.0)).toList(growable: false);
    }
    final maxVal = raw.reduce(math.max);
    final exps = raw.map((v) => math.exp(v - maxVal)).toList(growable: false);
    final expSum = exps.fold<double>(0.0, (a, b) => a + b);
    return exps.map((e) => e / expSum).toList(growable: false);
  }

  Future<PredictionResult> classifyBytes({
    required Uint8List imageBytes,
    required Map<String, FungiSpecies> speciesByName,
  }) async {
    final session = _session;
    final cfg = _config;
    if (!_isReady || session == null || cfg == null) {
      throw StateError(_loadError ?? 'El modelo ONNX no está inicializado.');
    }

    final sw = Stopwatch()..start();
    final tensor = await Isolate.run(
      () => preprocessBytes(
        imageBytes: imageBytes,
        width: cfg.inputWidth,
        height: cfg.inputHeight,
        mean: cfg.mean,
        std: cfg.std,
      ),
    );

    final inputVal = await OrtValue.fromList(
      tensor,
      [1, 3, cfg.inputHeight, cfg.inputWidth],
    );

    Map<String, OrtValue>? outputs;
    try {
      outputs = await session.run({_inputName ?? 'image': inputVal});
      final outVal = outputs[_outputName] ?? outputs.values.first;
      final rawList = await outVal.asFlattenedList();
      final rawDoubles =
          rawList.map((e) => (e as num).toDouble()).toList(growable: false);
      final probs = ensureProbabilities(rawDoubles);
      sw.stop();

      return BiosecurityEvaluator.evaluate(
        probabilities: probs,
        labels: cfg.labels,
        speciesByName: speciesByName,
        openSetThreshold: cfg.openSetThreshold,
        inferenceTimeMs: sw.elapsedMilliseconds,
      );
    } finally {
      await inputVal.dispose();
      if (outputs != null) {
        for (final v in outputs.values) {
          await v.dispose();
        }
      }
    }
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
    _isReady = false;
  }
}
