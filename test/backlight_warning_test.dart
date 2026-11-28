import 'package:angle_craft/services/backlight_warning_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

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

  test('maps rotated pose joints to the camera luminance plane', () {
    const width = 30;
    const height = 20;
    final luminance = List<int>.filled(width * height, 180);
    for (var y = 6; y < 13; y++) {
      for (var x = 10; x < 20; x++) {
        luminance[y * width + x] = 45;
      }
    }

    final pose = Pose(
      landmarks: {
        for (final (type, x, y) in [
          (PoseLandmarkType.leftShoulder, 8.0, 12.0),
          (PoseLandmarkType.rightShoulder, 8.0, 18.0),
          (PoseLandmarkType.leftElbow, 6.0, 10.0),
          (PoseLandmarkType.rightElbow, 6.0, 20.0),
          (PoseLandmarkType.leftWrist, 10.0, 10.0),
          (PoseLandmarkType.rightWrist, 10.0, 20.0),
          (PoseLandmarkType.leftHip, 16.0, 12.0),
          (PoseLandmarkType.rightHip, 16.0, 18.0),
        ])
          type: PoseLandmark(type: type, x: x, y: y, z: 0, likelihood: 0.9),
      },
    );

    final result = BacklightWarningService.evaluateLuminance(
      width: width,
      height: height,
      bytes: luminance,
      bytesPerRow: width,
      pixelStride: 1,
      pose: pose,
      rotation: InputImageRotation.rotation90deg,
      sensitivity: BacklightSensitivity.balanced,
    );

    expect(result, isNotNull);
    expect(result!.subjectLuminance, lessThan(result.backgroundLuminance));
    expect(result.difference, greaterThanOrEqualTo(40));
  });

  test(
    'detects a central dark subject when pose landmarks are unavailable',
    () {
      const width = 30;
      const height = 20;
      final luminance = List<int>.filled(width * height, 180);
      for (var y = 3; y < 17; y++) {
        for (var x = 6; x < 24; x++) {
          luminance[y * width + x] = 45;
        }
      }

      final result = BacklightWarningService.evaluateLuminance(
        width: width,
        height: height,
        bytes: luminance,
        bytesPerRow: width,
        pixelStride: 1,
        pose: null,
        rotation: InputImageRotation.rotation0deg,
        sensitivity: BacklightSensitivity.balanced,
      );

      expect(result, isNotNull);
      expect(result!.difference, greaterThanOrEqualTo(40));
    },
  );

  test('compares the dark subject core against bright backlight', () {
    const width = 40;
    const height = 30;
    final luminance = List<int>.filled(width * height, 220);
    for (var y = 5; y < 25; y++) {
      for (var x = 10; x < 30; x++) {
        luminance[y * width + x] = 50;
      }
    }
    for (var y = 12; y < 18; y++) {
      for (var x = 10; x < 30; x++) {
        luminance[y * width + x] = 240;
      }
    }

    final result = BacklightWarningService.evaluateLuminance(
      width: width,
      height: height,
      bytes: luminance,
      bytesPerRow: width,
      pixelStride: 1,
      pose: null,
      rotation: InputImageRotation.rotation0deg,
      sensitivity: BacklightSensitivity.balanced,
    );

    expect(result, isNotNull);
    expect(result!.subjectLuminance, lessThan(100));
    expect(result.backgroundLuminance, greaterThan(200));
  });
}
