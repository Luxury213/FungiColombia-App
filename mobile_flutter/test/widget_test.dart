import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:fungi_colombia_app/models/field_observation.dart';
import 'package:fungi_colombia_app/models/fungi_species.dart';
import 'package:fungi_colombia_app/services/biosecurity_evaluator.dart';
import 'package:fungi_colombia_app/services/catalog_repository.dart';
import 'package:fungi_colombia_app/services/classifier_service.dart';
import 'package:fungi_colombia_app/services/dataset_sync_service.dart';
import 'package:fungi_colombia_app/services/local_history_db.dart';

void main() {
  test('Catalog loads all 66 Colombian macrofungi species and model config matches', () {
    final jsonText = File('assets/data/especies_colombia.json').readAsStringSync();
    final repo = CatalogRepository()..loadFromJsonString(jsonText);

    expect(repo.species.length, 66);
    for (final sp in repo.species) {
      expect(sp.colombiaNotes.trim(), isNotEmpty);
      expect(sp.safetyNote.trim(), isNotEmpty);
    }
    for (final toxicName in [
      'Amanita muscaria',
      'Amanita phalloides',
      'Leucocoprinus birnbaumii',
      'Amanita xylinivolva',
    ]) {
      final sp = repo.findByScientificName(toxicName);
      expect(sp, isNotNull, reason: 'Missing $toxicName');
      expect(sp!.biosecurityAlert, isTrue, reason: 'Expected biosecurityAlert on $toxicName');
    }

    final cfg = jsonDecode(
      File('assets/models/fungicolombia_config.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(cfg['model_file'], 'fungicolombia.onnx');
    expect(
      (cfg['open_set_confidence_threshold'] as num).toDouble(),
      BiosecurityEvaluator.defaultOpenSetThreshold,
    );
    final labels = (cfg['labels'] as List<dynamic>).cast<String>();
    expect(labels.length, 66);

    for (final sp in repo.species) {
      final thumb = File(sp.thumbAssetPath);
      expect(thumb.existsSync(), isTrue, reason: 'Missing thumb for ${sp.id}');
      expect(thumb.lengthSync(), greaterThan(1024), reason: 'Empty thumb for ${sp.id}');
    }
  });

  test('BiosecurityEvaluator triggers Open-Set unknown when maxProb < tau', () {
    final labels = ['Pleurotus ostreatus', 'Amanita muscaria', 'Trametes versicolor'];
    final speciesMap = {
      'pleurotus ostreatus': const FungiSpecies(
        id: 'pleurotus_ostreatus',
        scientificName: 'Pleurotus ostreatus',
        commonNamesCo: ['Orellana'],
        toxicityLevel: 'EDIBLE_CONFIRM_LOOKALIKES',
        biosecurityAlert: false,
        gbifCoStillImageCount: 10,
        colombiaNotes: '',
        safetyNote: '',
      ),
    };

    final res = BiosecurityEvaluator.evaluate(
      probabilities: [0.45, 0.30, 0.25],
      labels: labels,
      speciesByName: speciesMap,
      openSetThreshold: 0.65,
    );

    expect(res.isUnknownOpenSet, isTrue);
    expect(res.topCandidate?.scientificName, 'Pleurotus ostreatus');
  });

  test('BiosecurityEvaluator flags toxic alert in Top-3 >= 15%', () {
    final labels = ['Macrolepiota colombiana', 'Chlorophyllum molybdites', 'Coprinus comatus'];
    final speciesMap = {
      'chlorophyllum molybdites': const FungiSpecies(
        id: 'chlorophyllum_molybdites',
        scientificName: 'Chlorophyllum molybdites',
        commonNamesCo: ['Falsa parasol'],
        toxicityLevel: 'TOXIC',
        biosecurityAlert: true,
        gbifCoStillImageCount: 37,
        colombiaNotes: '',
        safetyNote: '',
      ),
    };

    final res = BiosecurityEvaluator.evaluate(
      probabilities: [0.70, 0.20, 0.10],
      labels: labels,
      speciesByName: speciesMap,
      openSetThreshold: 0.65,
    );

    expect(res.isUnknownOpenSet, isFalse);
    expect(res.hasBiosecurityAlert, isTrue);
    expect(res.biosecurityMatches.first.scientificName, 'Chlorophyllum molybdites');

    // Also ensure biosecurity alert still fires under calibrated defaultOpenSetThreshold (0.90)
    final resStrict = BiosecurityEvaluator.evaluate(
      probabilities: [0.70, 0.20, 0.10],
      labels: labels,
      speciesByName: speciesMap,
    );
    expect(resStrict.isUnknownOpenSet, isTrue);
    expect(resStrict.hasBiosecurityAlert, isTrue);
  });

  test('ClassifierService.ensureProbabilities converts raw logits to probabilities', () {
    final probs = ClassifierService.ensureProbabilities([2.0, 1.0, 0.0]);
    final sum = probs.reduce((a, b) => a + b);
    expect(sum, closeTo(1.0, 1e-6));
    expect(probs[0], greaterThan(probs[1]));
  });

  test('LocalHistoryDb.toCsv formats observations cleanly', () {
    final csv = LocalHistoryDb.toCsv([
      const FieldObservation(
        id: 1,
        createdAtIso: '2026-12-09T17:00:00',
        imagePath: '/tmp/test.jpg',
        predictedSpecies: 'Amanita muscaria',
        confidence: 0.92,
        isUnknown: false,
        biosecurityAlert: true,
        notes: 'Pino en Boyaca',
      ),
    ]);
    expect(csv, contains('Amanita muscaria'));
    expect(csv, contains('Pino en Boyaca'));
  });

  test('LocalHistoryDb.buildTrainingDatasetZipBytes packages consented photos', () {
    final tmpDir = Directory.systemTemp.createTempSync('fungi_zip_test_');
    try {
      final imgFile = File('${tmpDir.path}/obs_1.jpg')..writeAsBytesSync([1, 2, 3, 4]);
      final zipBytes = LocalHistoryDb.buildTrainingDatasetZipBytes([
        FieldObservation(
          id: 1,
          createdAtIso: '2026-12-09T17:30:00',
          imagePath: imgFile.path,
          predictedSpecies: 'Pleurotus ostreatus',
          confirmedSpecies: 'Pleurotus ostreatus',
          confidence: 0.91,
          isUnknown: false,
          biosecurityAlert: false,
          notes: 'Finca',
          contributionConsent: true,
          syncStatus: 'pending_upload',
        ),
        FieldObservation(
          id: 2,
          createdAtIso: '2026-12-09T17:31:00',
          imagePath: imgFile.path,
          predictedSpecies: 'Amanita muscaria',
          confidence: 0.88,
          isUnknown: false,
          biosecurityAlert: true,
          notes: 'Privada',
          contributionConsent: false,
        ),
      ]);

      final decoded = ZipDecoder().decodeBytes(zipBytes);
      final names = decoded.map((f) => f.name).toList();
      expect(names, contains('manifest.csv'));
      expect(names, contains('images/pleurotus_ostreatus/obs_1.jpg'));
      expect(names, isNot(contains('images/amanita_muscaria/obs_1.jpg')));
    } finally {
      tmpDir.deleteSync(recursive: true);
    }
  });

  test('ClassifierService.preprocessBytes handles CenterCrop and [0..1] vs ImageNet scaling', () {
    final sample = img.Image(width: 400, height: 200);
    img.fill(sample, color: img.ColorRgb8(255, 128, 0));
    final pngBytes = img.encodePng(sample);

    final yoloTensor = ClassifierService.preprocessBytes(
      imageBytes: pngBytes,
      width: 224,
      height: 224,
      mean: [0.0, 0.0, 0.0],
      std: [1.0, 1.0, 1.0],
    );
    expect(yoloTensor.length, 3 * 224 * 224);
    expect(yoloTensor.first, closeTo(1.0, 1e-4));
    expect(yoloTensor[224 * 224], closeTo(128.0 / 255.0, 1e-2));
    expect(yoloTensor[2 * 224 * 224], closeTo(0.0, 1e-4));

    final pvtTensor = ClassifierService.preprocessBytes(
      imageBytes: pngBytes,
      width: 224,
      height: 224,
      mean: [0.485, 0.456, 0.406],
      std: [0.229, 0.224, 0.225],
    );
    expect(pvtTensor.length, 3 * 224 * 224);
    expect(pvtTensor.last, lessThan(0.0));
  });

  test('DatasetSyncService defaults to Oracle backend and handles empty URL cleanly', () async {
    final defaultService = DatasetSyncService();
    expect(defaultService.isConfigured, isTrue);
    expect(defaultService.apiBaseUrl, 'https://fungicolombia.duckdns.org');
    expect(defaultService.isSyncing, isFalse);

    final unconfigured = DatasetSyncService(apiBaseUrl: '');
    expect(unconfigured.isConfigured, isFalse);
    expect(unconfigured.isSyncing, isFalse);

    final report = await unconfigured.syncPending(LocalHistoryDb());
    expect(report.uploaded, 0);
    expect(report.failed, 0);
    expect(report.message, contains('Aportes ZIP'));

    final silentUploaded = await unconfigured.syncPendingSilently(LocalHistoryDb());
    expect(silentUploaded, 0);
    expect(unconfigured.isSyncing, isFalse);
  });

  test('DatasetSyncService uploads consented pending observation as multipart POST', () async {
    final tmpDir = Directory.systemTemp.createTempSync('fungi_sync_test_');
    final db = LocalHistoryDb(dbPathOverride: '${tmpDir.path}/test_history.db');
    try {
      final imgFile = File('${tmpDir.path}/sample.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

      final pendingId = await db.insert(
        FieldObservation(
          createdAtIso: '2026-12-20T13:00:00Z',
          imagePath: imgFile.path,
          predictedSpecies: 'Pleurotus ostreatus',
          confirmedSpecies: 'Pleurotus ostreatus',
          confidence: 0.94,
          isUnknown: false,
          biosecurityAlert: false,
          notes: 'Prueba Oracle',
          contributionConsent: true,
          syncStatus: 'pending_upload',
          latitude: 3.4516,
          longitude: -76.5320,
        ),
      );
      await db.insert(
        FieldObservation(
          createdAtIso: '2026-12-20T13:01:00Z',
          imagePath: imgFile.path,
          predictedSpecies: 'Amanita muscaria',
          confidence: 0.89,
          isUnknown: false,
          biosecurityAlert: true,
          notes: 'Solo local',
          contributionConsent: false,
          syncStatus: 'local_only',
        ),
      );

      final captured = <http.Request>[];
      final mockClient = MockClient((request) async {
        captured.add(request);
        return http.Response('{"id":"abc","status":"pending"}', 201);
      });

      final service = DatasetSyncService(client: mockClient);
      final report = await service.syncPending(db);

      expect(report.uploaded, 1);
      expect(report.failed, 0);
      expect(captured.length, 1);

      final req = captured.single;
      final bodyText = latin1.decode(req.bodyBytes);
      expect(req.method, 'POST');
      expect(
        req.url.toString(),
        'https://fungicolombia.duckdns.org/api/v1/contributions',
      );
      expect(req.headers['content-type'], startsWith('multipart/form-data'));
      expect(bodyText, contains('name="predicted_species"'));
      expect(bodyText, contains('Pleurotus ostreatus'));
      expect(bodyText, contains('name="confirmed_species"'));
      expect(bodyText, contains('name="confidence"'));
      expect(bodyText, contains('0.94'));
      expect(bodyText, contains('name="is_unknown"'));
      expect(bodyText, contains('name="biosecurity_alert"'));
      expect(bodyText, contains('name="latitude"'));
      expect(bodyText, contains('3.4516'));
      expect(bodyText, contains('name="longitude"'));
      expect(bodyText, contains('-76.532'));
      expect(bodyText, contains('name="app_version"'));
      expect(bodyText, contains('2.2.0'));
      expect(bodyText, contains('name="image"; filename="sample.jpg"'));
      expect(bodyText, contains('content-type: image/jpeg'));

      final rows = await db.getAll();
      final uploadedRow = rows.firstWhere((r) => r.id == pendingId);
      final localRow = rows.firstWhere((r) => r.id != pendingId);
      expect(uploadedRow.syncStatus, 'synced');
      expect(localRow.syncStatus, 'local_only');
    } finally {
      await db.close();
      tmpDir.deleteSync(recursive: true);
    }
  });
}
