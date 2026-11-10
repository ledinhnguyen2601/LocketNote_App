import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/services/export_service.dart';

void main() {
  group('CSV Export Tests (Part 4.9 & 5.7)', () {
    test('generateCsvString includes UTF-8 BOM prefix for Excel compatibility', () {
      final csvString = ExportService.generateCsvString([]);
      expect(csvString.startsWith('\uFEFF'), isTrue);
    });

    test('generateCsvString contains correct Vietnamese header row', () {
      final csvString = ExportService.generateCsvString([]);
      expect(csvString, contains('Ngày giờ'));
      expect(csvString, contains('Tên món'));
      expect(csvString, contains('Số tiền'));
      expect(csvString, contains('Danh mục'));
      expect(csvString, contains('Địa điểm'));
      expect(csvString, contains('Ghi chú'));
      expect(csvString, contains('Link ảnh'));
    });

    test('generateCsvString formats expense records accurately with Vietnamese text', () {
      final testExpenses = [
        Expense.create(
          title: 'Cơm tấm sườn bì chả',
          amountVnd: 55000,
          category: 'Ăn uống',
          note: 'Ăn cùng đồng nghiệp',
          address: 'Quận 1, TP. Hồ Chí Minh',
          takenAt: DateTime.utc(2026, 11, 10, 5, 30).millisecondsSinceEpoch,
        ).copyWith(
          imageUrl: 'https://i.ibb.co/test/comtam.jpg',
        ),
      ];

      final csvString = ExportService.generateCsvString(testExpenses);

      expect(csvString, contains('Cơm tấm sườn bì chả'));
      expect(csvString, contains('55.000'));
      expect(csvString, contains('Ăn uống'));
      expect(csvString, contains('Ăn cùng đồng nghiệp'));
      expect(csvString, contains('Quận 1, TP. Hồ Chí Minh'));
      expect(csvString, contains('https://i.ibb.co/test/comtam.jpg'));
    });
  });
}
