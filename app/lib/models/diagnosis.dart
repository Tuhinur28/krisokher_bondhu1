/// ইতিহাসে জমা থাকা একটি রোগ নির্ণয়ের রেকর্ড।
class Diagnosis {
  final int? id;
  final String imagePath;
  final String label;
  final double confidence;
  final bool isUnknown;
  final DateTime createdAt;
  final bool synced;

  const Diagnosis({
    this.id,
    required this.imagePath,
    required this.label,
    required this.confidence,
    required this.isUnknown,
    required this.createdAt,
    this.synced = false,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'image_path': imagePath,
        'label': label,
        'confidence': confidence,
        'is_unknown': isUnknown ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
        'synced': synced ? 1 : 0,
      };

  factory Diagnosis.fromMap(Map<String, Object?> m) => Diagnosis(
        id: m['id'] as int?,
        imagePath: m['image_path'] as String,
        label: m['label'] as String,
        confidence: (m['confidence'] as num).toDouble(),
        isUnknown: (m['is_unknown'] as int) == 1,
        createdAt: DateTime.parse(m['created_at'] as String),
        synced: (m['synced'] as int) == 1,
      );

  /// Backend-এ পাঠানোর JSON
  Map<String, Object?> toApiJson() => {
        'client_id': id,
        'label': label,
        'confidence': confidence,
        'is_unknown': isUnknown,
        'created_at': createdAt.toIso8601String(),
      };
}
