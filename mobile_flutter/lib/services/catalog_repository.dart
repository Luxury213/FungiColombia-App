import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/fungi_species.dart';

class CatalogRepository {
  static const String defaultAssetPath = 'assets/data/especies_colombia.json';

  List<FungiSpecies> _species = const [];
  String _disclaimer =
      'Uso educativo y de tamizaje únicamente. La clasificación visual nunca confirma comestibilidad.';

  List<FungiSpecies> get species => _species;
  String get disclaimer => _disclaimer;

  Future<void> loadFromAsset([String assetPath = defaultAssetPath]) async {
    final raw = await rootBundle.loadString(assetPath);
    loadFromJsonString(raw);
  }

  void loadFromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    _disclaimer = (decoded['disclaimer'] as String?) ?? _disclaimer;
    final list = decoded['species'] as List<dynamic>? ?? const [];
    _species = list
        .map((e) => FungiSpecies.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  FungiSpecies? findByScientificName(String name) {
    final normalized = name.trim().toLowerCase();
    for (final item in _species) {
      if (item.scientificName.toLowerCase() == normalized ||
          item.id.toLowerCase() == normalized) {
        return item;
      }
    }
    return null;
  }
}
