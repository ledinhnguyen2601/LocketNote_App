import 'package:uuid/uuid.dart';

class Expense {
  final String id;
  final String? ownerUid;
  final String title;
  final int amountVnd;
  final String category;
  final String? note;
  final int takenAt; // UTC ms
  final double? lat;
  final double? lng;
  final String? address;
  final String? localImagePath; // local only
  final String? localThumbPath; // local only
  final String? imageUrl; // imgBB data.url
  final String? imageDeleteUrl; // imgBB data.delete_url
  final String? thumbUrl; // imgBB data.thumb.url
  final String syncStatus; // pending | syncing | synced | failed
  final int retryCount;
  final String? lastError;
  final bool deleted;
  final int createdAt; // UTC ms
  final int updatedAt; // UTC ms

  const Expense({
    required this.id,
    this.ownerUid,
    required this.title,
    required this.amountVnd,
    this.category = 'Khác',
    this.note,
    required this.takenAt,
    this.lat,
    this.lng,
    this.address,
    this.localImagePath,
    this.localThumbPath,
    this.imageUrl,
    this.imageDeleteUrl,
    this.thumbUrl,
    this.syncStatus = 'pending',
    this.retryCount = 0,
    this.lastError,
    this.deleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Factory to create a new expense with a generated UUID v4 and UTC timestamps.
  factory Expense.create({
    String? ownerUid,
    required String title,
    required int amountVnd,
    String category = 'Khác',
    String? note,
    required int takenAt,
    double? lat,
    double? lng,
    String? address,
    String? localImagePath,
    String? localThumbPath,
  }) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    return Expense(
      id: const Uuid().v4(),
      ownerUid: ownerUid,
      title: title.trim(),
      amountVnd: amountVnd,
      category: category,
      note: note?.trim(),
      takenAt: takenAt,
      lat: lat,
      lng: lng,
      address: address?.trim(),
      localImagePath: localImagePath,
      localThumbPath: localThumbPath,
      syncStatus: 'pending',
      retryCount: 0,
      deleted: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  Expense copyWith({
    String? id,
    String? ownerUid,
    String? title,
    int? amountVnd,
    String? category,
    String? note,
    int? takenAt,
    double? lat,
    double? lng,
    String? address,
    String? localImagePath,
    String? localThumbPath,
    String? imageUrl,
    String? imageDeleteUrl,
    String? thumbUrl,
    String? syncStatus,
    int? retryCount,
    String? lastError,
    bool clearLastError = false,
    bool? deleted,
    int? createdAt,
    int? updatedAt,
  }) {
    return Expense(
      id: id ?? this.id,
      ownerUid: ownerUid ?? this.ownerUid,
      title: title ?? this.title,
      amountVnd: amountVnd ?? this.amountVnd,
      category: category ?? this.category,
      note: note ?? this.note,
      takenAt: takenAt ?? this.takenAt,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      address: address ?? this.address,
      localImagePath: localImagePath ?? this.localImagePath,
      localThumbPath: localThumbPath ?? this.localThumbPath,
      imageUrl: imageUrl ?? this.imageUrl,
      imageDeleteUrl: imageDeleteUrl ?? this.imageDeleteUrl,
      thumbUrl: thumbUrl ?? this.thumbUrl,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      deleted: deleted ?? this.deleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ownerUid': ownerUid,
      'title': title,
      'amountVnd': amountVnd,
      'category': category,
      'note': note,
      'takenAt': takenAt,
      'lat': lat,
      'lng': lng,
      'address': address,
      'localImagePath': localImagePath,
      'localThumbPath': localThumbPath,
      'imageUrl': imageUrl,
      'imageDeleteUrl': imageDeleteUrl,
      'thumbUrl': thumbUrl,
      'syncStatus': syncStatus,
      'retryCount': retryCount,
      'lastError': lastError,
      'deleted': deleted ? 1 : 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as String,
      ownerUid: map['ownerUid'] as String?,
      title: map['title'] as String,
      amountVnd: (map['amountVnd'] as num).toInt(),
      category: (map['category'] as String?) ?? 'Khác',
      note: map['note'] as String?,
      takenAt: (map['takenAt'] as num).toInt(),
      lat: map['lat'] != null ? (map['lat'] as num).toDouble() : null,
      lng: map['lng'] != null ? (map['lng'] as num).toDouble() : null,
      address: map['address'] as String?,
      localImagePath: map['localImagePath'] as String?,
      localThumbPath: map['localThumbPath'] as String?,
      imageUrl: map['imageUrl'] as String?,
      imageDeleteUrl: map['imageDeleteUrl'] as String?,
      thumbUrl: map['thumbUrl'] as String?,
      syncStatus: (map['syncStatus'] as String?) ?? 'pending',
      retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
      lastError: map['lastError'] as String?,
      deleted: map['deleted'] == 1 || map['deleted'] == true,
      createdAt: (map['createdAt'] as num).toInt(),
      updatedAt: (map['updatedAt'] as num).toInt(),
    );
  }

  /// Map for writing to Cloud Firestore (excludes local-only image paths per 4.1 & 4.5)
  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'ownerUid': ownerUid,
      'title': title,
      'amountVnd': amountVnd,
      'category': category,
      'note': note,
      'takenAt': takenAt,
      'lat': lat,
      'lng': lng,
      'address': address,
      'imageUrl': imageUrl,
      'imageDeleteUrl': imageDeleteUrl,
      'thumbUrl': thumbUrl,
      'syncStatus': 'synced',
      'deleted': deleted,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory Expense.fromFirestoreMap(Map<String, dynamic> map, String docId) {
    return Expense(
      id: docId,
      ownerUid: map['ownerUid'] as String?,
      title: (map['title'] as String?) ?? '',
      amountVnd: (map['amountVnd'] as num?)?.toInt() ?? 0,
      category: (map['category'] as String?) ?? 'Khác',
      note: map['note'] as String?,
      takenAt: (map['takenAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      lat: map['lat'] != null ? (map['lat'] as num).toDouble() : null,
      lng: map['lng'] != null ? (map['lng'] as num).toDouble() : null,
      address: map['address'] as String?,
      imageUrl: map['imageUrl'] as String?,
      imageDeleteUrl: map['imageDeleteUrl'] as String?,
      thumbUrl: map['thumbUrl'] as String?,
      syncStatus: 'synced',
      retryCount: 0,
      lastError: null,
      deleted: map['deleted'] == true,
      createdAt: (map['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}
