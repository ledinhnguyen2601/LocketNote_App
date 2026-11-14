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

class DeleteRequest {
  final String byUid;
  final String byName;
  final DateTime at;

  const DeleteRequest({
    required this.byUid,
    required this.byName,
    required this.at,
  });

  Map<String, dynamic> toMap() {
    return {
      'byUid': byUid,
      'byName': byName,
      'at': at.millisecondsSinceEpoch,
    };
  }

  factory DeleteRequest.fromMap(Map<String, dynamic> map) {
    return DeleteRequest(
      byUid: (map['byUid'] as String?) ?? '',
      byName: (map['byName'] as String?) ?? '',
      at: _parseDateTime(map['at']),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'byUid': byUid,
      'byName': byName,
      'at': at.millisecondsSinceEpoch,
    };
  }

  factory DeleteRequest.fromFirestoreMap(Map<String, dynamic> map) {
    return DeleteRequest.fromMap(map);
  }

  DeleteRequest copyWith({
    String? byUid,
    String? byName,
    DateTime? at,
  }) {
    return DeleteRequest(
      byUid: byUid ?? this.byUid,
      byName: byName ?? this.byName,
      at: at ?? this.at,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeleteRequest &&
          runtimeType == other.runtimeType &&
          byUid == other.byUid &&
          byName == other.byName &&
          at.millisecondsSinceEpoch == other.at.millisecondsSinceEpoch;

  @override
  int get hashCode => byUid.hashCode ^ byName.hashCode ^ at.millisecondsSinceEpoch.hashCode;
}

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

  // Phase C Group Expense Extensions (G6 & G9)
  final String? ledgerId;
  final String? createdBy;
  final String? createdByName;
  final String? updatedBy;
  final DeleteRequest? deleteRequest;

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
    this.ledgerId,
    this.createdBy,
    this.createdByName,
    this.updatedBy,
    this.deleteRequest,
  });

  bool get hasDeleteRequest => deleteRequest != null;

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
    String? ledgerId,
    String? createdBy,
    String? createdByName,
    String? updatedBy,
    DeleteRequest? deleteRequest,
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
      ledgerId: ledgerId,
      createdBy: createdBy,
      createdByName: createdByName,
      updatedBy: updatedBy,
      deleteRequest: deleteRequest,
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
    String? ledgerId,
    String? createdBy,
    String? createdByName,
    String? updatedBy,
    DeleteRequest? deleteRequest,
    bool clearDeleteRequest = false,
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
      ledgerId: ledgerId ?? this.ledgerId,
      createdBy: createdBy ?? this.createdBy,
      createdByName: createdByName ?? this.createdByName,
      updatedBy: updatedBy ?? this.updatedBy,
      deleteRequest: clearDeleteRequest ? null : (deleteRequest ?? this.deleteRequest),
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
      'ledgerId': ledgerId,
      'createdBy': createdBy,
      'createdByName': createdByName,
      'updatedBy': updatedBy,
      'deleteRequestByUid': deleteRequest?.byUid,
      'deleteRequestByName': deleteRequest?.byName,
      'deleteRequestAt': deleteRequest?.at.millisecondsSinceEpoch,
    };
  }

  factory Expense.fromMap(Map<String, dynamic> map) {
    DeleteRequest? delReq;
    if (map['deleteRequestByUid'] != null && (map['deleteRequestByUid'] as String).isNotEmpty) {
      delReq = DeleteRequest(
        byUid: map['deleteRequestByUid'] as String,
        byName: (map['deleteRequestByName'] as String?) ?? '',
        at: DateTime.fromMillisecondsSinceEpoch(
          (map['deleteRequestAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
          isUtc: true,
        ),
      );
    } else if (map['deleteRequest'] != null && map['deleteRequest'] is Map) {
      delReq = DeleteRequest.fromMap(Map<String, dynamic>.from(map['deleteRequest'] as Map));
    }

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
      ledgerId: map['ledgerId'] as String?,
      createdBy: map['createdBy'] as String?,
      createdByName: map['createdByName'] as String?,
      updatedBy: map['updatedBy'] as String?,
      deleteRequest: delReq,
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
      'ledgerId': ledgerId,
      'createdBy': createdBy,
      'createdByName': createdByName,
      'updatedBy': updatedBy,
      'deleteRequest': deleteRequest?.toFirestoreMap(),
    };
  }

  factory Expense.fromFirestoreMap(Map<String, dynamic> map, String docId) {
    DeleteRequest? delReq;
    if (map['deleteRequest'] != null && map['deleteRequest'] is Map) {
      delReq = DeleteRequest.fromFirestoreMap(
        Map<String, dynamic>.from(map['deleteRequest'] as Map),
      );
    }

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
      ledgerId: map['ledgerId'] as String?,
      createdBy: map['createdBy'] as String?,
      createdByName: map['createdByName'] as String?,
      updatedBy: map['updatedBy'] as String?,
      deleteRequest: delReq,
    );
  }
}
