import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fungi_colombia_app/models/field_observation.dart';
import 'package:fungi_colombia_app/models/fungi_species.dart';
import 'package:fungi_colombia_app/services/biosecurity_evaluator.dart';
import 'package:fungi_colombia_app/services/catalog_repository.dart';
import 'package:fungi_colombia_app/services/classifier_service.dart';
import 'package:fungi_colombia_app/services/local_history_db.dart';

void main() {
  test('Catalog loads all 28 Colombian macrofungi species', () {
    final jsonText = File('assets/data/especies_colombia.json').readAsStringSync();
    final repo = CatalogRepository()..loadFromJsonString(jsonText);

    expect(repo.species.length, 28);
    final amanita = repo.findByScientificName('Amanita muscaria');
    expect(amanita, isNotNull);
    expect(amanita!.biosecurityAlert, isTrue);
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
    );

    expect(res.isUnknownOpenSet, isFalse);
    expect(res.hasBiosecurityAlert, isTrue);
    expect(res.biosecurityMatches.first.scientificName, 'Chlorophyllum molybdites');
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
}
