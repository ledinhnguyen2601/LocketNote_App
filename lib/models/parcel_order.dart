import 'dart:convert';
import 'package:uuid/uuid.dart';

/// Data model representing an expected e-commerce parcel order (Phase E: P1 - P8).
/// Stored strictly locally in SQLite v5 `parcel_orders`.
class ParcelOrder {
  final String id;
  final String trackingCode;
  final String carrier;
  final String? shopName;
  final String? recipientName;
  final String? recipientPhone;
  final String? recipientAddress;
  final int amountToPay;
  final String paymentType; // 'prepaid' or 'cod'
  final String? orderId;
  final String? productNames;
  final String status; // 'pending' or 'checked'
  final int? checkedAt;
  final String? parcelPhotoPath;
  final String? resultsJson;
  final int createdAt;
  final int updatedAt;

  const ParcelOrder({
    required this.id,
    required this.trackingCode,
    required this.carrier,
    this.shopName,
    this.recipientName,
    this.recipientPhone,
    this.recipientAddress,
    this.amountToPay = 0,
    this.paymentType = 'prepaid',
    this.orderId,
    this.productNames,
    this.status = 'pending',
    this.checkedAt,
    this.parcelPhotoPath,
    this.resultsJson,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Factory constructor to create a new pending order.
  factory ParcelOrder.create({
    required String trackingCode,
    required String carrier,
    String? shopName,
    String? recipientName,
    String? recipientPhone,
    String? recipientAddress,
    int amountToPay = 0,
    String paymentType = 'prepaid',
    String? orderId,
    String? productNames,
  }) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    return ParcelOrder(
      id: const Uuid().v4(),
      trackingCode: trackingCode.trim(),
      carrier: carrier.trim(),
      shopName: shopName?.trim(),
      recipientName: recipientName?.trim(),
      recipientPhone: recipientPhone?.trim(),
      recipientAddress: recipientAddress?.trim(),
      amountToPay: amountToPay < 0 ? 0 : amountToPay,
      paymentType: paymentType.toLowerCase() == 'cod' ? 'cod' : 'prepaid',
      orderId: orderId?.trim(),
      productNames: productNames?.trim(),
      status: 'pending',
      createdAt: now,
      updatedAt: now,
    );
  }

  bool get isPending => status == 'pending';
  bool get isChecked => status == 'checked';
  bool get isPrepaid => paymentType.toLowerCase() == 'prepaid' || amountToPay == 0;
  bool get isCod => paymentType.toLowerCase() == 'cod' && amountToPay > 0;

  ParcelOrder copyWith({
    String? id,
    String? trackingCode,
    String? carrier,
    String? shopName,
    String? recipientName,
    String? recipientPhone,
    String? recipientAddress,
    int? amountToPay,
    String? paymentType,
    String? orderId,
    String? productNames,
    String? status,
    int? checkedAt,
    String? parcelPhotoPath,
    String? resultsJson,
    int? createdAt,
    int? updatedAt,
  }) {
    return ParcelOrder(
      id: id ?? this.id,
      trackingCode: trackingCode ?? this.trackingCode,
      carrier: carrier ?? this.carrier,
      shopName: shopName ?? this.shopName,
      recipientName: recipientName ?? this.recipientName,
      recipientPhone: recipientPhone ?? this.recipientPhone,
      recipientAddress: recipientAddress ?? this.recipientAddress,
      amountToPay: amountToPay ?? this.amountToPay,
      paymentType: paymentType ?? this.paymentType,
      orderId: orderId ?? this.orderId,
      productNames: productNames ?? this.productNames,
      status: status ?? this.status,
      checkedAt: checkedAt ?? this.checkedAt,
      parcelPhotoPath: parcelPhotoPath ?? this.parcelPhotoPath,
      resultsJson: resultsJson ?? this.resultsJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'trackingCode': trackingCode,
      'carrier': carrier,
      'shopName': shopName,
      'recipientName': recipientName,
      'recipientPhone': recipientPhone,
      'recipientAddress': recipientAddress,
      'amountToPay': amountToPay,
      'paymentType': paymentType,
      'orderId': orderId,
      'productNames': productNames,
      'status': status,
      'checkedAt': checkedAt,
      'parcelPhotoPath': parcelPhotoPath,
      'resultsJson': resultsJson,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory ParcelOrder.fromMap(Map<String, dynamic> map) {
    return ParcelOrder(
      id: map['id'] as String,
      trackingCode: (map['trackingCode'] as String?) ?? '',
      carrier: (map['carrier'] as String?) ?? 'Khác',
      shopName: map['shopName'] as String?,
      recipientName: map['recipientName'] as String?,
      recipientPhone: map['recipientPhone'] as String?,
      recipientAddress: map['recipientAddress'] as String?,
      amountToPay: (map['amountToPay'] as num?)?.toInt() ?? 0,
      paymentType: (map['paymentType'] as String?) ?? 'prepaid',
      orderId: map['orderId'] as String?,
      productNames: map['productNames'] as String?,
      status: (map['status'] as String?) ?? 'pending',
      checkedAt: (map['checkedAt'] as num?)?.toInt(),
      parcelPhotoPath: map['parcelPhotoPath'] as String?,
      resultsJson: map['resultsJson'] as String?,
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory ParcelOrder.fromJson(String source) => ParcelOrder.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
