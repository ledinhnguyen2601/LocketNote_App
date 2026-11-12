import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/widgets/date_time_picker_sheet.dart';

void main() {
  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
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
      home: Scaffold(body: child),
    );
  }

  testWidgets('DateTimePickerSheet renders Cupertino picker and confirm/cancel buttons', (tester) async {
    DateTime? selectedResult;

    await tester.pumpWidget(
      buildTestableWidget(
        Builder(
          builder: (context) {
            return ElevatedButton(
              onPressed: () async {
                selectedResult = await DateTimePickerSheet.show(
                  context,
                  initialDateTime: DateTime(2026, 11, 12, 10, 30),
                );
              },
              child: const Text('Open Picker'),
            );
          },
        ),
      ),
    );

    // Tap button to open date picker sheet
    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    // Verify title and buttons are found
    expect(find.text('Chọn ngày & giờ'), findsOneWidget);
    expect(find.byKey(const Key('date_picker_cancel_button')), findsOneWidget);
    expect(find.byKey(const Key('date_picker_confirm_button')), findsOneWidget);
    expect(find.text('Xong'), findsOneWidget);
    expect(find.text('Hủy'), findsOneWidget);

    // Verify CupertinoDatePicker is rendered
    expect(find.byType(CupertinoDatePicker), findsOneWidget);

    // Tap "Xong" button to confirm
    await tester.tap(find.byKey(const Key('date_picker_confirm_button')));
    await tester.pumpAndSettle();

    // Verify sheet is closed and result is returned
    expect(find.byType(CupertinoDatePicker), findsNothing);
    expect(selectedResult, isNotNull);
  });
}

