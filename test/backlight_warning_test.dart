import 'package:angle_craft/services/backlight_warning_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the selected sensitivity to compare subject and background', () {
    expect(
      BacklightWarningService.shouldWarn(
        100,
        139,
        BacklightSensitivity.balanced,
      ),
      isFalse,
    );
    expect(
      BacklightWarningService.shouldWarn(
        100,
        140,
        BacklightSensitivity.balanced,
      ),
      isTrue,
    );
    expect(
      BacklightWarningService.shouldWarn(
        100,
        125,
        BacklightSensitivity.sensitive,
      ),
      isTrue,
    );
    expect(
      BacklightWarningService.shouldWarn(100, 155, BacklightSensitivity.subtle),
      isTrue,
    );
  });
}
