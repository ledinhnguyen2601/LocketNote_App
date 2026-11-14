import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/parcel_providers.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';
import 'package:locket_note/screens/parcel_screen.dart';

void main() {
  group('_ProofBottomSheet resultsJson Deserialization Widget Tests', () {
    testWidgets('renders comparison table when resultsJson is a Map (ParcelMatchResult.toJson())', (tester) async {
      final comparisons = [
        const FieldComparison(
          fieldKey: 'carrier',
          fieldLabel: 'Đơn vị vận chuyển',
          orderValue: 'Shopee Express',
          parcelValue: 'Shopee Express',
          status: FieldMatchStatus.match,
        ),
        const FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: 'Đã thanh toán (0₫)',
          parcelValue: '250000₫',
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
          note: 'Cảnh báo COD',
        ),
      ];

      final matchResult = ParcelMatchResult(
        verdict: ParcelVerdictStatus.reviewNeeded,
        comparisons: comparisons,
        isPrepaidCodAlert: true,
        advisoryText: 'Cảnh báo lừa đảo COD',
      );

      final checkedOrder = ParcelOrder(
        id: 'checked_order_1',
        trackingCode: 'SPXVN0123456789',
        carrier: 'Shopee Express',
        amountToPay: 0,
        paymentType: 'prepaid',
        status: 'checked',
        checkedAt: DateTime.now().millisecondsSinceEpoch,
        resultsJson: matchResult.toJson(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingParcelOrdersProvider.overrideWithValue(const AsyncValue.data([])),
            checkedParcelOrdersProvider.overrideWithValue(AsyncValue.data([checkedOrder])),
          ],
          child: const MaterialApp(
            home: ParcelScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Switch to "Đã check" tab
      final daCheckTab = find.text('Đã check');
      expect(daCheckTab, findsOneWidget);
      await tester.tap(daCheckTab);
      await tester.pumpAndSettle();

      // Verify the checked order card exists
      expect(find.text('ĐÃ KIỂM TRA'), findsOneWidget);
      expect(find.text('Mã vận đơn: SPXVN0123456789'), findsOneWidget);

      // Tap "Xem biên bản >"
      final xemBienBan = find.text('Xem biên bản >');
      expect(xemBienBan, findsOneWidget);
      await tester.tap(xemBienBan);
      await tester.pumpAndSettle();

      // Verify the proof bottom sheet rendered the comparison table instead of error fallback
      expect(find.text('Biên bản kiểm tra kiện hàng'), findsOneWidget);
      expect(find.text('Chi tiết đối chiếu từng trường'), findsOneWidget);
      expect(find.text('Trường thông tin'), findsOneWidget);
      expect(find.text('Đơn vị vận chuyển'), findsOneWidget);
      expect(find.text('Tiền thu (COD)'), findsOneWidget);
      expect(find.text('Không có dữ liệu chi tiết đối chiếu.'), findsNothing);
    });

    testWidgets('renders comparison table when resultsJson is a legacy List', (tester) async {
      final comparisons = [
        const FieldComparison(
          fieldKey: 'trackingCode',
          fieldLabel: 'Mã vận đơn',
          orderValue: 'GHN987654321',
          parcelValue: 'GHN987654321',
          status: FieldMatchStatus.match,
        ),
      ];

      final jsonListStr = jsonEncode(comparisons.map((c) => c.toMap()).toList());

      final checkedOrder = ParcelOrder(
        id: 'checked_order_2',
        trackingCode: 'GHN987654321',
        carrier: 'GHN',
        amountToPay: 50000,
        paymentType: 'cod',
        status: 'checked',
        checkedAt: DateTime.now().millisecondsSinceEpoch,
        resultsJson: jsonListStr,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingParcelOrdersProvider.overrideWithValue(const AsyncValue.data([])),
            checkedParcelOrdersProvider.overrideWithValue(AsyncValue.data([checkedOrder])),
          ],
          child: const MaterialApp(
            home: ParcelScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Switch to "Đã check" tab
      await tester.tap(find.text('Đã check'));
      await tester.pumpAndSettle();

      // Tap "Xem biên bản >"
      await tester.tap(find.text('Xem biên bản >'));
      await tester.pumpAndSettle();

      // Verify table headers and field row
      expect(find.text('Trường thông tin'), findsOneWidget);
      expect(find.text('Mã vận đơn'), findsOneWidget); // In the comparison table
      expect(find.text('Không có dữ liệu chi tiết đối chiếu.'), findsNothing);
    });
  });
}
