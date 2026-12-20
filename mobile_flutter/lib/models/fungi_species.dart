class FungiSpecies {
  const FungiSpecies({
    required this.id,
    required this.scientificName,
    required this.commonNamesCo,
    required this.toxicityLevel,
    required this.biosecurityAlert,
    required this.gbifCoStillImageCount,
    required this.colombiaNotes,
    required this.safetyNote,
  });

  final String id;
  final String scientificName;
  final List<String> commonNamesCo;
  final String toxicityLevel;
  final bool biosecurityAlert;
  final int gbifCoStillImageCount;
  final String colombiaNotes;
  final String safetyNote;

  bool get isEdibleConfirm => toxicityLevel.startsWith('EDIBLE');

  String get thumbAssetPath => 'assets/species_thumbs/$id.jpg';

  String get riskBadgeLabel {
    switch (toxicityLevel) {
      case 'TOXIC':
        return 'TÓXICA';
      case 'PSYCHOACTIVE_TOXIC_CAUTION':
        return 'PSICOACTIVA / ALERTA';
      case 'EDIBLE_CONFIRM_LOOKALIKES':
      case 'EDIBLE_OR_MEDICINAL_CONFIRM':
        return 'COMESTIBLE (CONFIRMAR)';
      case 'INEDIBLE_WOODY':
        return 'NO COMESTIBLE (LEÑOSA)';
      case 'INEDIBLE_CAUTION':
        return 'NO COMESTIBLE (PRECAUCIÓN)';
      default:
        return 'NO COMESTIBLE / DESCONOCIDA';
    }
  }

  factory FungiSpecies.fromJson(Map<String, dynamic> json) {
    return FungiSpecies(
      id: json['id'] as String,
      scientificName: json['scientific_name'] as String,
      commonNamesCo: (json['common_names_co'] as List<dynamic>)
          .map((e) => e.toString())
          .toList(),
      toxicityLevel: json['toxicity_level'] as String,
      biosecurityAlert: json['biosecurity_alert'] as bool? ?? false,
      gbifCoStillImageCount: json['gbif_co_still_image_count'] as int? ?? 0,
      colombiaNotes: json['colombia_notes'] as String? ?? '',
      safetyNote: json['safety_note'] as String? ?? '',
    );
  }
}
