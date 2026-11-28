import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

enum BacklightSensitivity {
  subtle(55, 'Nhẹ'),
  balanced(40, 'Trung bình'),
  sensitive(25, 'Mạnh');

  final int luminanceDifference;
  final String label;

  const BacklightSensitivity(this.luminanceDifference, this.label);
}

class BacklightWarningResult {
  final int subjectLuminance;
  final int backgroundLuminance;

  const BacklightWarningResult({
    required this.subjectLuminance,
    required this.backgroundLuminance,
  });

  int get difference => backgroundLuminance - subjectLuminance;
}

class BacklightWarningService {
  static const _confidenceThreshold = 0.5;

  static BacklightWarningResult? evaluate(
    CameraImage image,
    Pose? pose, {
    required BacklightSensitivity sensitivity,
  }) {
    if (pose == null ||
        image.planes.isEmpty ||
        image.width < 2 ||
        image.height < 2) {
      return null;
    }

    final visibleLandmarks = pose.landmarks.values
        .where((landmark) => landmark.likelihood >= _confidenceThreshold)
        .toList();
    if (visibleLandmarks.length < 4) return null;

    final plane = image.planes.first;
    final pixelStride = plane.bytesPerPixel ?? 1;
    final sampleStep = math
        .max(2, math.min(image.width, image.height) ~/ 80)
        .toInt();
    final radius = math
        .max(2, math.min(image.width, image.height) ~/ 60)
        .toInt();
    final marginX = math.max(1, image.width ~/ 10).toInt();
    final marginY = math.max(1, image.height ~/ 10).toInt();
    var subjectTotal = 0;
    var subjectCount = 0;
    var backgroundTotal = 0;
    var backgroundCount = 0;

    for (final landmark in visibleLandmarks) {
      final centerX = landmark.x.round();
      final centerY = landmark.y.round();
      for (var y = centerY - radius; y <= centerY + radius; y += sampleStep) {
        for (var x = centerX - radius; x <= centerX + radius; x += sampleStep) {
          final value = _luminanceAt(
            plane.bytes,
            plane.bytesPerRow,
            pixelStride,
            image.width,
            image.height,
            x,
            y,
          );
          if (value != null) {
            subjectTotal += value;
            subjectCount++;
          }
        }
      }
    }

    for (var y = 0; y < image.height; y += sampleStep) {
      for (var x = 0; x < image.width; x += sampleStep) {
        if (x >= marginX &&
            x < image.width - marginX &&
            y >= marginY &&
            y < image.height - marginY) {
          continue;
        }
        final value = _luminanceAt(
          plane.bytes,
          plane.bytesPerRow,
          pixelStride,
          image.width,
          image.height,
          x,
          y,
        );
        if (value != null) {
          backgroundTotal += value;
          backgroundCount++;
        }
      }
    }

    if (subjectCount == 0 || backgroundCount == 0) return null;
    final result = BacklightWarningResult(
      subjectLuminance: (subjectTotal / subjectCount).round(),
      backgroundLuminance: (backgroundTotal / backgroundCount).round(),
    );
    return shouldWarn(
          result.subjectLuminance,
          result.backgroundLuminance,
          sensitivity,
        )
        ? result
        : null;
  }

  static bool shouldWarn(
    int subjectLuminance,
    int backgroundLuminance,
    BacklightSensitivity sensitivity,
  ) =>
      backgroundLuminance - subjectLuminance >= sensitivity.luminanceDifference;

  static int? _luminanceAt(
    List<int> bytes,
    int bytesPerRow,
    int pixelStride,
    int width,
    int height,
    int x,
    int y,
  ) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final index = y * bytesPerRow + x * pixelStride;
    return index < bytes.length ? bytes[index] : null;
  }
}
