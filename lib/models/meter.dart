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

class Meter {
  final String id;
  final String ledgerId;
  final String name;
  final String kind; // 'electric' | 'water'
  final String unitLabel; // 'kWh' | 'm³'
  final int unitPrice; // Integer VND
  final int fixedFee; // Integer VND
  final int counterDigits; // Default 5
  final bool hasRedDecimalDigit; // True for electric drum, false for water
  final int? reminderDay; // 1 - 31
  final String? reminderTime; // "HH:mm"
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;
  final String syncStatus;

  const Meter({
    required this.id,
    required this.ledgerId,
    required this.name,
    required this.kind,
    required this.unitLabel,
    required this.unitPrice,
    this.fixedFee = 0,
    this.counterDigits = 5,
    this.hasRedDecimalDigit = true,
    this.reminderDay,
    this.reminderTime,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.syncStatus = 'pending',
  });

  bool get isElectric => kind == 'electric';
  bool get isWater => kind == 'water';

  factory Meter.create({
    required String ledgerId,
    required String name,
    required String kind,
    String? unitLabel,
    required int unitPrice,
    int fixedFee = 0,
    int counterDigits = 5,
    bool? hasRedDecimalDigit,
    int? reminderDay,
    String? reminderTime,
    required String createdBy,
  }) {
    final now = DateTime.now().toUtc();
    final defaultUnit = kind == 'electric' ? 'kWh' : 'm³';
    final defaultRed = hasRedDecimalDigit ?? (kind == 'electric');

    return Meter(
      id: const Uuid().v4(),
      ledgerId: ledgerId,
      name: name.trim(),
      kind: kind,
      unitLabel: unitLabel ?? defaultUnit,
      unitPrice: unitPrice,
      fixedFee: fixedFee,
      counterDigits: counterDigits,
      hasRedDecimalDigit: defaultRed,
      reminderDay: reminderDay,
      reminderTime: reminderTime,
      createdBy: createdBy,
      createdAt: now,
      updatedAt: now,
      deleted: false,
      syncStatus: 'pending',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ledgerId': ledgerId,
      'name': name,
      'kind': kind,
      'unitLabel': unitLabel,
      'unitPrice': unitPrice,
      'fixedFee': fixedFee,
      'counterDigits': counterDigits,
      'hasRedDecimalDigit': hasRedDecimalDigit ? 1 : 0,
      'reminderDay': reminderDay,
      'reminderTime': reminderTime,
      'createdBy': createdBy,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'deleted': deleted ? 1 : 0,
      'syncStatus': syncStatus,
    };
  }

  factory Meter.fromMap(Map<String, dynamic> map) {
    return Meter(
      id: map['id'] as String,
      ledgerId: map['ledgerId'] as String,
      name: (map['name'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'electric',
      unitLabel: (map['unitLabel'] as String?) ?? 'kWh',
      unitPrice: (map['unitPrice'] as num?)?.toInt() ?? 0,
      fixedFee: (map['fixedFee'] as num?)?.toInt() ?? 0,
      counterDigits: (map['counterDigits'] as num?)?.toInt() ?? 5,
      hasRedDecimalDigit: map['hasRedDecimalDigit'] == 1 || map['hasRedDecimalDigit'] == true,
      reminderDay: (map['reminderDay'] as num?)?.toInt(),
      reminderTime: map['reminderTime'] as String?,
      createdBy: (map['createdBy'] as String?) ?? '',
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
      deleted: map['deleted'] == 1 || map['deleted'] == true,
      syncStatus: (map['syncStatus'] as String?) ?? 'pending',
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'ledgerId': ledgerId,
      'name': name,
      'kind': kind,
      'unitLabel': unitLabel,
      'unitPrice': unitPrice,
      'fixedFee': fixedFee,
      'counterDigits': counterDigits,
      'hasRedDecimalDigit': hasRedDecimalDigit,
      'reminderDay': reminderDay,
      'reminderTime': reminderTime,
      'createdBy': createdBy,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'deleted': deleted,
      'syncStatus': syncStatus,
    };
  }

  factory Meter.fromFirestoreMap(Map<String, dynamic> map) {
    return Meter(
      id: map['id'] as String,
      ledgerId: map['ledgerId'] as String,
      name: (map['name'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'electric',
      unitLabel: (map['unitLabel'] as String?) ?? 'kWh',
      unitPrice: (map['unitPrice'] as num?)?.toInt() ?? 0,
      fixedFee: (map['fixedFee'] as num?)?.toInt() ?? 0,
      counterDigits: (map['counterDigits'] as num?)?.toInt() ?? 5,
      hasRedDecimalDigit: map['hasRedDecimalDigit'] == true,
      reminderDay: (map['reminderDay'] as num?)?.toInt(),
      reminderTime: map['reminderTime'] as String?,
      createdBy: (map['createdBy'] as String?) ?? '',
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
      deleted: map['deleted'] == true,
      syncStatus: (map['syncStatus'] as String?) ?? 'pending',
    );
  }

  Meter copyWith({
    String? id,
    String? ledgerId,
    String? name,
    String? kind,
    String? unitLabel,
    int? unitPrice,
    int? fixedFee,
    int? counterDigits,
    bool? hasRedDecimalDigit,
    int? reminderDay,
    String? reminderTime,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? syncStatus,
  }) {
    return Meter(
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      unitLabel: unitLabel ?? this.unitLabel,
      unitPrice: unitPrice ?? this.unitPrice,
      fixedFee: fixedFee ?? this.fixedFee,
      counterDigits: counterDigits ?? this.counterDigits,
      hasRedDecimalDigit: hasRedDecimalDigit ?? this.hasRedDecimalDigit,
      reminderDay: reminderDay ?? this.reminderDay,
      reminderTime: reminderTime ?? this.reminderTime,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Meter &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          ledgerId == other.ledgerId &&
          name == other.name &&
          kind == other.kind &&
          unitLabel == other.unitLabel &&
          unitPrice == other.unitPrice &&
          fixedFee == other.fixedFee &&
          counterDigits == other.counterDigits &&
          hasRedDecimalDigit == other.hasRedDecimalDigit &&
          reminderDay == other.reminderDay &&
          reminderTime == other.reminderTime &&
          createdBy == other.createdBy &&
          deleted == other.deleted &&
          syncStatus == other.syncStatus;

  @override
  int get hashCode =>
      id.hashCode ^
      ledgerId.hashCode ^
      name.hashCode ^
      kind.hashCode ^
      unitLabel.hashCode ^
      unitPrice.hashCode ^
      fixedFee.hashCode ^
      counterDigits.hashCode ^
      hasRedDecimalDigit.hashCode ^
      reminderDay.hashCode ^
      reminderTime.hashCode ^
      createdBy.hashCode ^
      deleted.hashCode ^
      syncStatus.hashCode;
}
