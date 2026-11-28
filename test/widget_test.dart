import 'package:angle_craft/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the AngleCraft camera screen', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('AngleCraft'), findsOneWidget);
  });
}
