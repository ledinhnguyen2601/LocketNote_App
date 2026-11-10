import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/app.dart';
import 'package:locket_note/utils/money_format.dart';
import 'package:locket_note/widgets/sync_badge.dart';

void main() {
  testWidgets('App launches and redirects to LoginScreen with auth gate', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: LocketNoteApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Chào mừng bạn đến với'), findsOneWidget);
    expect(find.text('Tiếp tục với Google'), findsOneWidget);
    expect(find.text('Dữ liệu của bạn được lưu an toàn và đồng bộ tự động.'), findsOneWidget);
  });

  test('MoneyFormat formatting and parsing tests', () {
    expect(MoneyFormat.format(1250000), '1.250.000 ₫');
    expect(MoneyFormat.format(0), '0 ₫');
    expect(MoneyFormat.formatWithoutSymbol(1250000), '1.250.000');
    expect(MoneyFormat.parseDigits('1.250.000 ₫'), 1250000);
    expect(MoneyFormat.parseDigits('abc'), 0);
  });

  test('SyncBadge state parser test', () {
    expect(SyncBadgeState.fromString('synced'), SyncBadgeState.synced);
    expect(SyncBadgeState.fromString('syncing'), SyncBadgeState.syncing);
    expect(SyncBadgeState.fromString('pending'), SyncBadgeState.pending);
    expect(SyncBadgeState.fromString('failed'), SyncBadgeState.failed);
    expect(SyncBadgeState.fromString('unknown'), SyncBadgeState.pending);
  });
}
