import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/screens/add_expense_screen.dart';
import 'package:locket_note/screens/main_home_screen.dart';
import 'package:locket_note/widgets/confirm_dialog.dart';

void main() {
  Widget buildTestableScreen(Widget screen) {
    return ProviderScope(
      child: MaterialApp(
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('vi', 'VN'),
          Locale('en', 'US'),
        ],
        home: screen,
      ),
    );
  }

  testWidgets('AddExpenseScreen back button exists with >=48x48 touch target', (tester) async {
    await tester.pumpWidget(
      buildTestableScreen(
        const AddExpenseScreen(
          rawImagePath: '',
          takenAtUtcMs: 1731300000000,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backButtonFinder = find.byKey(const Key('add_expense_back_button'));
    expect(backButtonFinder, findsOneWidget);

    final size = tester.getSize(backButtonFinder);
    expect(size.width, greaterThanOrEqualTo(48.0));
    expect(size.height, greaterThanOrEqualTo(48.0));
  });

  testWidgets('AddExpenseScreen prompts discard confirmation when modified', (tester) async {
    bool didPop = false;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('vi', 'VN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('vi', 'VN'),
            Locale('en', 'US'),
          ],
          home: Navigator(
            onDidRemovePage: (page) {
              didPop = true;
            },
            pages: const [
              MaterialPage(child: Text('Home')),
              MaterialPage(
                child: AddExpenseScreen(
                  rawImagePath: '',
                  takenAtUtcMs: 1731300000000,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Type a title to make it dirty
    await tester.enterText(find.byType(TextField).first, 'Cơm trưa');
    await tester.pumpAndSettle();

    // Tap back button
    await tester.tap(find.byKey(const Key('add_expense_back_button')));
    await tester.pumpAndSettle();

    // Verify confirmation dialog appears
    expect(find.byType(ConfirmDialog), findsOneWidget);
    expect(find.text('Hủy khoản chi này?'), findsOneWidget);
    expect(find.text('Dữ liệu chưa lưu sẽ mất.'), findsOneWidget);
    expect(find.text('Ở lại'), findsOneWidget);
    expect(find.text('Hủy bỏ'), findsOneWidget);

    // Tap "Ở lại" -> should stay
    await tester.tap(find.text('Ở lại'));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsNothing);
    expect(find.text('Thêm khoản chi'), findsOneWidget);
    expect(didPop, isFalse);

    // Tap back button again and choose "Hủy bỏ"
    await tester.tap(find.byKey(const Key('add_expense_back_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsOneWidget);

    await tester.tap(find.text('Hủy bỏ'));
    await tester.pumpAndSettle();

    // Screen was popped
    expect(didPop, isTrue);
  });

  testWidgets('MainHomeScreen PopScope switches to tab 0 when on other tabs', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      buildTestableScreen(
        const MainHomeScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify initial tab is 0 (Today)
    expect(find.text('Tổng chi hôm nay'), findsOneWidget);

    // Switch to tab 1 (Danh sách)
    await tester.tap(find.text('Danh sách'));
    await tester.pumpAndSettle();

    // Trigger system back via PopScope
    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pumpAndSettle();

    // Verify it switched back to tab 0 (Today)
    expect(find.text('Tổng chi hôm nay'), findsOneWidget);
  });
}
