import 'package:uuid/uuid.dart';

DateTime _parseDateTime(dynamic val) {
  if (val == null) return DateTime.now().toUtc();
  if (val is DateTime) return val.toUtc();
  if (val is int) return DateTime.fromMillisecondsSinceEpoch(val, isUtc: true);
  if (val is String) return DateTime.tryParse(val)?.toUtc() ?? DateTime.now().toUtc();
  try {
    return (val as dynamic).toDate().toUtc() as DateTime;
  } catch (_) {
    return DateTime.now().toUtc();
  }
}

class MeterReading {
  final String id;
  final String meterId;
  final String ledgerId;
  final int valueTenths; // Stored as integer: real value * 10 (e.g. 2614.3 -> 26143)
  final String? photoLocalPath;
  final String? thumbPath;
  final String? imageUrl;
  final String? imageDeleteUrl;
  final String? thumbUrl;
  final DateTime takenAt;
  final String source; // 'ocr' | 'manual'
  final String? ocrRaw;
  final bool confirmed;
  final bool isBaseline;
  final int? consumptionTenths;
  final int? amountVnd; // Integer VND
  final String createdBy;
  final String syncStatus;
  final bool deleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MeterReading({
    required this.id,
    required this.meterId,
    required this.ledgerId,
    required this.valueTenths,
    this.photoLocalPath,
    this.thumbPath,
    this.imageUrl,
    this.imageDeleteUrl,
    this.thumbUrl,
    required this.takenAt,
    this.source = 'ocr',
    this.ocrRaw,
    this.confirmed = true,
    this.isBaseline = false,
    this.consumptionTenths,
    this.amountVnd,
    required this.createdBy,
    this.syncStatus = 'pending',
    this.deleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Displays value formatted with 1 decimal (e.g., 2614.3)
  String get displayValue => (valueTenths / 10).toStringAsFixed(1);

  /// Displays consumption formatted with 1 decimal
  String get displayConsumption =>
      consumptionTenths != null ? (consumptionTenths! / 10).toStringAsFixed(1) : '0.0';

  factory MeterReading.create({
    required String meterId,
    required String ledgerId,
    required int valueTenths,
    String? photoLocalPath,
    String? thumbPath,
    DateTime? takenAt,
    String source = 'ocr',
    String? ocrRaw,
    bool confirmed = true,
    bool isBaseline = false,
    int? consumptionTenths,
    int? amountVnd,
    required String createdBy,
  }) {
    final now = DateTime.now().toUtc();
    return MeterReading(
      id: const Uuid().v4(),
      meterId: meterId,
      ledgerId: ledgerId,
      valueTenths: valueTenths,
      photoLocalPath: photoLocalPath,
      thumbPath: thumbPath,
      takenAt: takenAt?.toUtc() ?? now,
      source: source,
      ocrRaw: ocrRaw,
      confirmed: confirmed,
      isBaseline: isBaseline,
      consumptionTenths: consumptionTenths,
      amountVnd: amountVnd,
      createdBy: createdBy,
      syncStatus: 'pending',
      deleted: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'meterId': meterId,
      'ledgerId': ledgerId,
      'valueTenths': valueTenths,
      'photoLocalPath': photoLocalPath,
      'thumbPath': thumbPath,
      'imageUrl': imageUrl,
      'imageDeleteUrl': imageDeleteUrl,
      'thumbUrl': thumbUrl,
      'takenAt': takenAt.millisecondsSinceEpoch,
      'source': source,
      'ocrRaw': ocrRaw,
      'confirmed': confirmed ? 1 : 0,
      'isBaseline': isBaseline ? 1 : 0,
      'consumptionTenths': consumptionTenths,
      'amountVnd': amountVnd,
      'createdBy': createdBy,
      'syncStatus': syncStatus,
      'deleted': deleted ? 1 : 0,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory MeterReading.fromMap(Map<String, dynamic> map) {
    return MeterReading(
      id: map['id'] as String,
      meterId: map['meterId'] as String,
      ledgerId: (map['ledgerId'] as String?) ?? '',
      valueTenths: (map['valueTenths'] as num?)?.toInt() ?? 0,
      photoLocalPath: map['photoLocalPath'] as String?,
      thumbPath: map['thumbPath'] as String?,
      imageUrl: map['imageUrl'] as String?,
      imageDeleteUrl: map['imageDeleteUrl'] as String?,
      thumbUrl: map['thumbUrl'] as String?,
      takenAt: _parseDateTime(map['takenAt']),
      source: (map['source'] as String?) ?? 'ocr',
      ocrRaw: map['ocrRaw'] as String?,
      confirmed: map['confirmed'] == 1 || map['confirmed'] == true,
      isBaseline: map['isBaseline'] == 1 || map['isBaseline'] == true,
      consumptionTenths: (map['consumptionTenths'] as num?)?.toInt(),
      amountVnd: (map['amountVnd'] as num?)?.toInt(),
      createdBy: (map['createdBy'] as String?) ?? '',
      syncStatus: (map['syncStatus'] as String?) ?? 'pending',
      deleted: map['deleted'] == 1 || map['deleted'] == true,
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'meterId': meterId,
      'ledgerId': ledgerId,
      'valueTenths': valueTenths,
      'imageUrl': imageUrl,
      'thumbUrl': thumbUrl,
      'takenAt': takenAt.millisecondsSinceEpoch,
      'source': source,
      'ocrRaw': ocrRaw,
      'confirmed': confirmed,
      'isBaseline': isBaseline,
      'consumptionTenths': consumptionTenths,
      'amountVnd': amountVnd,
      'createdBy': createdBy,
      'syncStatus': syncStatus,
      'deleted': deleted,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory MeterReading.fromFirestoreMap(Map<String, dynamic> map) {
    return MeterReading(
      id: map['id'] as String,
      meterId: map['meterId'] as String,
      ledgerId: (map['ledgerId'] as String?) ?? '',
      valueTenths: (map['valueTenths'] as num?)?.toInt() ?? 0,
      imageUrl: map['imageUrl'] as String?,
      thumbUrl: map['thumbUrl'] as String?,
      takenAt: _parseDateTime(map['takenAt']),
      source: (map['source'] as String?) ?? 'ocr',
      ocrRaw: map['ocrRaw'] as String?,
      confirmed: map['confirmed'] == true,
      isBaseline: map['isBaseline'] == true,
      consumptionTenths: (map['consumptionTenths'] as num?)?.toInt(),
      amountVnd: (map['amountVnd'] as num?)?.toInt(),
      createdBy: (map['createdBy'] as String?) ?? '',
      syncStatus: (map['syncStatus'] as String?) ?? 'pending',
      deleted: map['deleted'] == true,
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }

  MeterReading copyWith({
    String? id,
    String? meterId,
    String? ledgerId,
    int? valueTenths,
    String? photoLocalPath,
    String? thumbPath,
    String? imageUrl,
    String? imageDeleteUrl,
    String? thumbUrl,
    DateTime? takenAt,
    String? source,
    String? ocrRaw,
    bool? confirmed,
    bool? isBaseline,
    int? consumptionTenths,
    int? amountVnd,
    String? createdBy,
    String? syncStatus,
    bool? deleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MeterReading(
      id: id ?? this.id,
      meterId: meterId ?? this.meterId,
      ledgerId: ledgerId ?? this.ledgerId,
      valueTenths: valueTenths ?? this.valueTenths,
      photoLocalPath: photoLocalPath ?? this.photoLocalPath,
      thumbPath: thumbPath ?? this.thumbPath,
      imageUrl: imageUrl ?? this.imageUrl,
      imageDeleteUrl: imageDeleteUrl ?? this.imageDeleteUrl,
      thumbUrl: thumbUrl ?? this.thumbUrl,
      takenAt: takenAt ?? this.takenAt,
      source: source ?? this.source,
      ocrRaw: ocrRaw ?? this.ocrRaw,
      confirmed: confirmed ?? this.confirmed,
      isBaseline: isBaseline ?? this.isBaseline,
      consumptionTenths: consumptionTenths ?? this.consumptionTenths,
      amountVnd: amountVnd ?? this.amountVnd,
      createdBy: createdBy ?? this.createdBy,
      syncStatus: syncStatus ?? this.syncStatus,
      deleted: deleted ?? this.deleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MeterReading &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          meterId == other.meterId &&
          ledgerId == other.ledgerId &&
          valueTenths == other.valueTenths &&
          confirmed == other.confirmed &&
          isBaseline == other.isBaseline &&
          consumptionTenths == other.consumptionTenths &&
          amountVnd == other.amountVnd &&
          deleted == other.deleted;

  @override
  int get hashCode =>
      id.hashCode ^
      meterId.hashCode ^
      ledgerId.hashCode ^
      valueTenths.hashCode ^
      confirmed.hashCode ^
      isBaseline.hashCode ^
      consumptionTenths.hashCode ^
      amountVnd.hashCode ^
      deleted.hashCode;
}
