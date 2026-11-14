import 'dart:convert';
import 'package:locket_note/models/parcel_order.dart';

/// Overall verification verdict for a scanned parcel compared against orders.
enum ParcelVerdictStatus {
  match, // KHỚP
  reviewNeeded, // CẦN XEM LẠI
  mismatch, // KHÔNG KHỚP
}

extension ParcelVerdictStatusExtension on ParcelVerdictStatus {
  String get displayTitle {
    switch (this) {
      case ParcelVerdictStatus.match:
        return 'KHỚP';
      case ParcelVerdictStatus.reviewNeeded:
        return 'CẦN XEM LẠI';
      case ParcelVerdictStatus.mismatch:
        return 'KHÔNG KHỚP';
    }
  }
}

/// Match status for an individual field.
enum FieldMatchStatus {
  match, // Khớp
  mismatch, // Không khớp / Khác biệt
  unreadable, // Không đọc được trên nhãn
}

extension FieldMatchStatusExtension on FieldMatchStatus {
  String get displayLabel {
    switch (this) {
      case FieldMatchStatus.match:
        return 'Khớp';
      case FieldMatchStatus.mismatch:
        return 'Không khớp';
      case FieldMatchStatus.unreadable:
        return 'Không đọc được';
    }
  }
}

/// A comparison row between expected order field and scanned parcel field.
class FieldComparison {
  final String fieldKey;
  final String fieldLabel;
  final String? orderValue;
  final String? parcelValue;
  final FieldMatchStatus status;
  final bool isContradiction;
  final String? note;

  const FieldComparison({
    required this.fieldKey,
    required this.fieldLabel,
    this.orderValue,
    this.parcelValue,
    required this.status,
    this.isContradiction = false,
    this.note,
  });

  Map<String, dynamic> toMap() {
    return {
      'fieldKey': fieldKey,
      'fieldLabel': fieldLabel,
      'orderValue': orderValue,
      'parcelValue': parcelValue,
      'status': status.name,
      'isContradiction': isContradiction,
      'note': note,
    };
  }

  factory FieldComparison.fromMap(Map<String, dynamic> map) {
    return FieldComparison(
      fieldKey: map['fieldKey'] as String,
      fieldLabel: map['fieldLabel'] as String,
      orderValue: map['orderValue'] as String?,
      parcelValue: map['parcelValue'] as String?,
      status: FieldMatchStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => FieldMatchStatus.unreadable,
      ),
      isContradiction: (map['isContradiction'] as bool?) ?? false,
      note: map['note'] as String?,
    );
  }
}

/// Scanned data extracted from parcel shipping label (hybrid barcode + OCR).
class ScannedParcelData {
  final String? trackingCode;
  final String? carrier;
  final String? shopName;
  final String? recipientName;
  final String? recipientPhone;
  final String? recipientAddress;
  final int? amountToPay;
  final String? orderId;
  final String rawText;
  final List<String> barcodes;

  const ScannedParcelData({
    this.trackingCode,
    this.carrier,
    this.shopName,
    this.recipientName,
    this.recipientPhone,
    this.recipientAddress,
    this.amountToPay,
    this.orderId,
    this.rawText = '',
    this.barcodes = const [],
  });
}

/// Complete match verdict result.
class ParcelMatchResult {
  final ParcelVerdictStatus verdict;
  final ParcelOrder? matchedOrder;
  final List<FieldComparison> comparisons;
  final bool isPrepaidCodAlert;
  final String? advisoryText;
  final List<ParcelOrder> tiedOrders;

  const ParcelMatchResult({
    required this.verdict,
    this.matchedOrder,
    this.comparisons = const [],
    this.isPrepaidCodAlert = false,
    this.advisoryText,
    this.tiedOrders = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'verdict': verdict.name,
      'matchedOrder': matchedOrder?.toMap(),
      'comparisons': comparisons.map((c) => c.toMap()).toList(),
      'isPrepaidCodAlert': isPrepaidCodAlert,
      'advisoryText': advisoryText,
      'tiedOrders': tiedOrders.map((o) => o.toMap()).toList(),
    };
  }

  factory ParcelMatchResult.fromMap(Map<String, dynamic> map) {
    return ParcelMatchResult(
      verdict: ParcelVerdictStatus.values.firstWhere(
        (e) => e.name == map['verdict'],
        orElse: () => ParcelVerdictStatus.mismatch,
      ),
      matchedOrder: map['matchedOrder'] != null
          ? ParcelOrder.fromMap(map['matchedOrder'] as Map<String, dynamic>)
          : null,
      comparisons: (map['comparisons'] as List<dynamic>?)
              ?.map((c) => FieldComparison.fromMap(c as Map<String, dynamic>))
              .toList() ??
          [],
      isPrepaidCodAlert: (map['isPrepaidCodAlert'] as bool?) ?? false,
      advisoryText: map['advisoryText'] as String?,
      tiedOrders: (map['tiedOrders'] as List<dynamic>?)
              ?.map((o) => ParcelOrder.fromMap(o as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  String toJson() => jsonEncode(toMap());
}
