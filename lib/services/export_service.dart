import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../data/expense_repository.dart';
import '../models/expense.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';

class ExportService {
  final ExpenseRepository _repo;

  ExportService({ExpenseRepository? repo}) : _repo = repo ?? ExpenseRepository();

  /// Converts a list of expenses to a CSV string with standard columns (Part 4.9).
  static String generateCsvString(List<Expense> expenses) {
    final List<List<dynamic>> rows = [
      ['Ngày giờ', 'Tên món', 'Số tiền', 'Danh mục', 'Địa điểm', 'Ghi chú', 'Link ảnh'],
    ];

    for (final exp in expenses) {
      rows.add([
        AppDateFormat.formatDateTime(exp.takenAt),
        exp.title,
        MoneyFormat.formatWithoutSymbol(exp.amountVnd),
        exp.category,
        exp.address ?? '',
        exp.note ?? '',
        exp.imageUrl ?? '',
      ]);
    }

    final csvData = csv.encode(rows);

    // UTF-8 with BOM prefix (\uFEFF) so Excel on Windows parses Vietnamese diacritics natively (Part 4.9)
    return '\uFEFF$csvData';
  }

  /// Exports an entire month's expenses to a CSV file and prompts the native share sheet.
  Future<File> exportMonthToCsv(int year, int month, {String? uid}) async {
    final expenses = await _repo.getExpensesForMonth(
      year,
      month,
      uid: uid,
      limit: 10000,
    );

    final csvContent = generateCsvString(expenses);

    final tempDir = await getTemporaryDirectory();
    final fileName = 'chi_tieu_thang_${month}_$year.csv';
    final file = File('${tempDir.path}/$fileName');

    await file.writeAsString(csvContent);
    return file;
  }

  /// Exports and triggers the system share dialog using share_plus.
  Future<void> exportAndShare(int year, int month, {String? uid}) async {
    final file = await exportMonthToCsv(year, month, uid: uid);
    await SharePlus.instance.share(
      ShareParams(
        text: 'Báo cáo chi tiêu tháng $month/$year từ Locket Note',
        files: [XFile(file.path)],
      ),
    );
  }
}
