import '../models/fungi_species.dart';
import '../models/prediction_result.dart';

class BiosecurityEvaluator {
  static const double defaultOpenSetThreshold = 0.65;
  static const double defaultToxicTop3Threshold = 0.15;

  /// Evaluates raw class probabilities using:
  /// 1. Open-Set rejection gate (`maxProb < openSetThreshold`)
  /// 2. Biosecurity priority alert if any Top-3 candidate has `biosecurityAlert == true` and `prob >= toxicTop3Threshold`
  static PredictionResult evaluate({
    required List<double> probabilities,
    required List<String> labels,
    required Map<String, FungiSpecies> speciesByName,
    double openSetThreshold = defaultOpenSetThreshold,
    double toxicTop3Threshold = defaultToxicTop3Threshold,
    int inferenceTimeMs = 0,
  }) {
    if (probabilities.isEmpty || probabilities.length != labels.length) {
      throw ArgumentError(
        'probabilities (${probabilities.length}) and labels (${labels.length}) must be non-empty and equal length.',
      );
    }

    final indexed = List.generate(
      probabilities.length,
      (i) => MapEntry(i, probabilities[i]),
    )..sort((a, b) => b.value.compareTo(a.value));

    final top3 = indexed.take(3).map((entry) {
      final label = labels[entry.key];
      final sp = speciesByName[label.toLowerCase()];
      return SpeciesCandidate(
        scientificName: label,
        probability: entry.value,
        species: sp,
      );
    }).toList(growable: false);

    final maxProb = top3.first.probability;
    final isUnknown = maxProb < openSetThreshold;

    final bioMatches = top3
        .where(
          (c) =>
              (c.species?.biosecurityAlert ?? false) &&
              c.probability >= toxicTop3Threshold,
        )
        .toList(growable: false);

    return PredictionResult(
      topCandidates: top3,
      isUnknownOpenSet: isUnknown,
      hasBiosecurityAlert: bioMatches.isNotEmpty,
      biosecurityMatches: bioMatches,
      maxProbability: maxProb,
      openSetThreshold: openSetThreshold,
      inferenceTimeMs: inferenceTimeMs,
    );
  }
}
