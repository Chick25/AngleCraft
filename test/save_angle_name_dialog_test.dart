import 'package:angle_craft/widgets/save_angle_name_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('validates, saves, and disposes the name dialog', (tester) async {
    Future<String?>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              result = showDialog<String>(
                context: context,
                builder: (_) =>
                    const SaveAngleNameDialog(initialName: 'Góc chụp'),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('save-angle-name-field')),
      '',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-angle-confirm')));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên góc chụp.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('save-angle-name-field')),
      '  Hoàng hôn  ',
    );
    await tester.tap(find.byKey(const ValueKey('save-angle-confirm')));
    await tester.pumpAndSettle();

    expect(await result, 'Hoàng hôn');
  });

  testWidgets('cancels the name dialog without returning a value', (
    tester,
  ) async {
    Future<String?>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              result = showDialog<String>(
                context: context,
                builder: (_) =>
                    const SaveAngleNameDialog(initialName: 'Góc chụp'),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    expect(await result, isNull);
  });
}
