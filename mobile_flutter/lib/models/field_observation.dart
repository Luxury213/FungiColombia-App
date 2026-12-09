class FieldObservation {
  const FieldObservation({
    this.id,
    required this.createdAtIso,
    required this.imagePath,
    required this.predictedSpecies,
    required this.confidence,
    required this.isUnknown,
    required this.biosecurityAlert,
    required this.notes,
    this.latitude,
    this.longitude,
  });

  final int? id;
  final String createdAtIso;
  final String imagePath;
  final String predictedSpecies;
  final double confidence;
  final bool isUnknown;
  final bool biosecurityAlert;
  final String notes;
  final double? latitude;
  final double? longitude;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'created_at': createdAtIso,
      'image_path': imagePath,
      'predicted_species': predictedSpecies,
      'confidence': confidence,
      'is_unknown': isUnknown ? 1 : 0,
      'biosecurity_alert': biosecurityAlert ? 1 : 0,
      'notes': notes,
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
      confidence: (map['confidence'] as num).toDouble(),
      isUnknown: (map['is_unknown'] as int? ?? 0) == 1,
      biosecurityAlert: (map['biosecurity_alert'] as int? ?? 0) == 1,
      notes: map['notes'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
    );
  }
}
