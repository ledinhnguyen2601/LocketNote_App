import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/expense.dart';

void main() {
  group('Expense Model Tests', () {
    test('Expense.create generates valid UUID and timestamps', () {
      final expense = Expense.create(
        title: 'Bữa trưa',
        amountVnd: 55000,
        category: 'Ăn uống',
        takenAt: 1700000000000,
        localImagePath: '/data/photos/test.jpg',
        localThumbPath: '/data/thumbs/test.jpg',
      );

      expect(expense.id, isNotEmpty);
      expect(expense.title, 'Bữa trưa');
      expect(expense.amountVnd, 55000);
      expect(expense.category, 'Ăn uống');
      expect(expense.syncStatus, 'pending');
      expect(expense.deleted, false);
      expect(expense.createdAt, greaterThan(0));
      expect(expense.updatedAt, greaterThan(0));
    });

    test('toMap and fromMap preserve all SQLite fields', () {
      final expense = Expense.create(
        title: 'Xăng xe',
        amountVnd: 80000,
        category: 'Đi lại',
        takenAt: 1700000000000,
        lat: 10.762622,
        lng: 106.660172,
        address: 'Quận 10, TP.HCM',
        localImagePath: 'photos/xyz.jpg',
        localThumbPath: 'thumbs/xyz.jpg',
      );

      final map = expense.toMap();
      expect(map['deleted'], 0);
      expect(map['amountVnd'], 80000);
      expect(map['localImagePath'], 'photos/xyz.jpg');

      final reconstructed = Expense.fromMap(map);
      expect(reconstructed.id, expense.id);
      expect(reconstructed.title, expense.title);
      expect(reconstructed.amountVnd, 80000);
      expect(reconstructed.lat, 10.762622);
      expect(reconstructed.deleted, false);
    });

    test('toFirestoreMap excludes localImagePath and localThumbPath (Part 4.1)', () {
      final expense = Expense.create(
        title: 'Sách giáo khoa',
        amountVnd: 120000,
        takenAt: 1700000000000,
        localImagePath: 'photos/secret_local.jpg',
        localThumbPath: 'thumbs/secret_local.jpg',
      );

      final firestoreMap = expense.toFirestoreMap();
      expect(firestoreMap.containsKey('localImagePath'), false);
      expect(firestoreMap.containsKey('localThumbPath'), false);
      expect(firestoreMap['amountVnd'], 120000);
      expect(firestoreMap['syncStatus'], 'synced');
    });
  });
}

