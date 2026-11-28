import 'package:angle_craft/widgets/level_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows balanced status for a level horizon while aiming down', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LevelIndicatorWidget(
            roll: 1,
            pitch: -45,
            mode: LevelDisplayMode.expanded,
          ),
        ),
      ),
    );

    expect(find.text('Đã cân bằng'), findsOneWidget);
    expect(find.text('Ngang  +1.0°'), findsOneWidget);
    expect(find.text('Góc chụp  -45.0°'), findsOneWidget);
  });

  testWidgets('shows a red warning for severe tilt', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LevelIndicatorWidget(
            roll: 10,
            pitch: 0,
            mode: LevelDisplayMode.expanded,
          ),
        ),
      ),
    );

    expect(find.text('Lệch góc nghiêm trọng'), findsOneWidget);
  });

  testWidgets('does not report balanced before sensor data is available', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LevelIndicatorWidget(
            isAvailable: false,
            errorMessage: 'Đang đọc cảm biến',
            mode: LevelDisplayMode.expanded,
          ),
        ),
      ),
    );

    expect(find.text('Đang đọc cảm biến'), findsOneWidget);
    expect(find.text('Đã cân bằng'), findsNothing);
  });

  testWidgets('compacts the level and expands on tap', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LevelIndicatorWidget(roll: 0))),
    );

    expect(
      find.byKey(const ValueKey('level-indicator-compact')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('level-indicator-compact')));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('level-indicator-expanded')),
      findsOneWidget,
    );
  });

  testWidgets('automatically expands when the camera is tilted', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LevelIndicatorWidget(roll: 5, mode: LevelDisplayMode.auto),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('level-indicator-expanded')),
      findsOneWidget,
    );
  });

  testWidgets('compares roll against the locked target', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LevelIndicatorWidget(
            roll: -11.2,
            targetRoll: -12,
            mode: LevelDisplayMode.expanded,
          ),
        ),
      ),
    );

    expect(find.text('Đã khớp góc nghiêng'), findsOneWidget);
    expect(find.text('-11.2° / -12.0°'), findsOneWidget);
  });
}
