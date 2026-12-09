class FieldObservation {
  const FieldObservation({
    this.id,
    required this.createdAtIso,
    required this.imagePath,
    required this.predictedSpecies,
    this.confirmedSpecies,
    required this.confidence,
    required this.isUnknown,
    required this.biosecurityAlert,
    required this.notes,
    this.contributionConsent = false,
    this.syncStatus = 'local_only',
    this.latitude,
    this.longitude,
  });

  final int? id;
  final String createdAtIso;
  final String imagePath;
  final String predictedSpecies;
  final String? confirmedSpecies;
  final double confidence;
  final bool isUnknown;
  final bool biosecurityAlert;
  final String notes;
  final bool contributionConsent;
  final String syncStatus; // 'local_only' | 'pending_upload' | 'exported'
  final double? latitude;
  final double? longitude;

  String get effectiveSpeciesLabel {
    final c = confirmedSpecies?.trim();
    if (c != null && c.isNotEmpty) return c;
    return isUnknown ? 'Fuera de catálogo' : predictedSpecies;
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'created_at': createdAtIso,
      'image_path': imagePath,
      'predicted_species': predictedSpecies,
      'confirmed_species': confirmedSpecies,
      'confidence': confidence,
      'is_unknown': isUnknown ? 1 : 0,
      'biosecurity_alert': biosecurityAlert ? 1 : 0,
      'notes': notes,
      'contribution_consent': contributionConsent ? 1 : 0,
      'sync_status': syncStatus,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  factory FieldObservation.fromMap(Map<String, Object?> map) {
    return FieldObservation(
      id: map['id'] as int?,
      createdAtIso: map['created_at'] as String,
      imagePath: map['image_path'] as String,
      predictedSpecies: map['predicted_species'] as String,
      confirmedSpecies: map['confirmed_species'] as String?,
      confidence: (map['confidence'] as num).toDouble(),
      isUnknown: (map['is_unknown'] as int? ?? 0) == 1,
      biosecurityAlert: (map['biosecurity_alert'] as int? ?? 0) == 1,
      notes: map['notes'] as String? ?? '',
      contributionConsent: (map['contribution_consent'] as int? ?? 0) == 1,
      syncStatus: map['sync_status'] as String? ?? 'local_only',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
    );
  }
}
