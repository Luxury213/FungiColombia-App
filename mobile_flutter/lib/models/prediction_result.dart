import 'fungi_species.dart';

class SpeciesCandidate {
  const SpeciesCandidate({
    required this.scientificName,
    required this.probability,
    this.species,
  });

  final String scientificName;
  final double probability;
  final FungiSpecies? species;
}

class PredictionResult {
  const PredictionResult({
    required this.topCandidates,
    required this.isUnknownOpenSet,
    required this.hasBiosecurityAlert,
    required this.biosecurityMatches,
    required this.maxProbability,
    required this.openSetThreshold,
    required this.inferenceTimeMs,
  });

  final List<SpeciesCandidate> topCandidates;
  final bool isUnknownOpenSet;
  final bool hasBiosecurityAlert;
  final List<SpeciesCandidate> biosecurityMatches;
  final double maxProbability;
  final double openSetThreshold;
  final int inferenceTimeMs;

  SpeciesCandidate? get topCandidate =>
      topCandidates.isNotEmpty ? topCandidates.first : null;
}
