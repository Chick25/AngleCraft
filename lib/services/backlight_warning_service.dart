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
    required InputImageRotation rotation,
  }) {
    if (image.planes.isEmpty) return null;
    final plane = image.planes.first;
    return evaluateLuminance(
      width: image.width,
      height: image.height,
      bytes: plane.bytes,
      bytesPerRow: plane.bytesPerRow,
      pixelStride: plane.bytesPerPixel ?? 1,
      pose: pose,
      rotation: rotation,
      sensitivity: sensitivity,
    );
  }

  static BacklightWarningResult? evaluateLuminance({
    required int width,
    required int height,
    required List<int> bytes,
    required int bytesPerRow,
    required int pixelStride,
    required Pose? pose,
    required InputImageRotation rotation,
    required BacklightSensitivity sensitivity,
  }) {
    if (width < 2 || height < 2 || bytesPerRow <= 0 || pixelStride <= 0) {
      return null;
    }

    final sampleStep = math.max(2, math.min(width, height) ~/ 80).toInt();
    final marginX = math.max(1, width ~/ 10).toInt();
    final marginY = math.max(1, height ~/ 10).toInt();
    var subjectCount = 0;
    var backgroundCount = 0;
    final subjectSamples = <int>[];
    final backgroundSamples = <int>[];

    final subjectBounds = pose == null
        ? null
        : _subjectBounds(pose, width, height, rotation);
    final subjectRegion =
        subjectBounds ??
        (
          (width * 0.25).round(),
          (height * 0.15).round(),
          (width * 0.75).round(),
          (height * 0.85).round(),
        );
    for (var y = subjectRegion.$2; y < subjectRegion.$4; y += sampleStep) {
      for (var x = subjectRegion.$1; x < subjectRegion.$3; x += sampleStep) {
        final value = _luminanceAt(
          bytes,
          bytesPerRow,
          pixelStride,
          width,
          height,
          x,
          y,
        );
        if (value != null) {
          subjectCount++;
          subjectSamples.add(value);
        }
      }
    }

    for (var y = 0; y < height; y += sampleStep) {
      for (var x = 0; x < width; x += sampleStep) {
        if (x >= marginX &&
            x < width - marginX &&
            y >= marginY &&
            y < height - marginY) {
          continue;
        }
        final value = _luminanceAt(
          bytes,
          bytesPerRow,
          pixelStride,
          width,
          height,
          x,
          y,
        );
        if (value != null) {
          backgroundCount++;
          backgroundSamples.add(value);
        }
      }
    }

    if (subjectCount == 0 || backgroundCount == 0) return null;
    subjectSamples.sort();
    backgroundSamples.sort();
    final subjectEnd = math
        .max(1, (subjectSamples.length * 0.35).ceil())
        .toInt();
    final subjectHigh = subjectEnd < subjectSamples.length
        ? subjectEnd
        : subjectSamples.length;
    var subjectLuminance = 0;
    for (var i = 0; i < subjectHigh; i++) {
      subjectLuminance += subjectSamples[i];
    }
    subjectLuminance = (subjectLuminance / subjectHigh).round();

    final backgroundStart = math
        .max(0, (backgroundSamples.length * 0.65).floor())
        .toInt();
    var backgroundLuminance = 0;
    var backgroundHighCount = 0;
    for (var i = backgroundStart; i < backgroundSamples.length; i++) {
      backgroundLuminance += backgroundSamples[i];
      backgroundHighCount++;
    }
    if (backgroundHighCount == 0) {
      backgroundLuminance = backgroundSamples.last;
    } else {
      backgroundLuminance = (backgroundLuminance / backgroundHighCount).round();
    }

    final result = BacklightWarningResult(
      subjectLuminance: subjectLuminance,
      backgroundLuminance: backgroundLuminance,
    );
    return shouldWarn(
          result.subjectLuminance,
          result.backgroundLuminance,
          sensitivity,
        )
        ? result
        : null;
  }

  static (int, int, int, int)? _subjectBounds(
    Pose pose,
    int width,
    int height,
    InputImageRotation rotation,
  ) {
    final points = <(double, double)>[];
    for (final landmark in pose.landmarks.values) {
      if (landmark.likelihood < _confidenceThreshold) continue;
      final point = _toImageCoordinates(
        landmark.x,
        landmark.y,
        width,
        height,
        rotation,
      );
      if (point != null) points.add(point);
    }
    if (points.length < 4) return null;

    final minX = points.map((point) => point.$1).reduce(math.min);
    final maxX = points.map((point) => point.$1).reduce(math.max);
    final minY = points.map((point) => point.$2).reduce(math.min);
    final maxY = points.map((point) => point.$2).reduce(math.max);
    final padding = math.max(2, math.min(width, height) * 0.04);
    final left = (minX + padding).round().clamp(0, width - 1).toInt();
    final top = (minY + padding).round().clamp(0, height - 1).toInt();
    final right = (maxX - padding).round().clamp(left + 1, width).toInt();
    final bottom = (maxY - padding).round().clamp(top + 1, height).toInt();
    if (right - left < 2 || bottom - top < 2) return null;
    return (left, top, right, bottom);
  }

  static bool shouldWarn(
    int subjectLuminance,
    int backgroundLuminance,
    BacklightSensitivity sensitivity,
  ) =>
      backgroundLuminance - subjectLuminance >= sensitivity.luminanceDifference;

  static (double, double)? _toImageCoordinates(
    double x,
    double y,
    int width,
    int height,
    InputImageRotation rotation,
  ) {
    final point = switch (rotation) {
      InputImageRotation.rotation90deg => (y, height - x),
      InputImageRotation.rotation180deg => (width - x, height - y),
      InputImageRotation.rotation270deg => (width - y, x),
      InputImageRotation.rotation0deg => (x, y),
    };
    if (point.$1 < 0 ||
        point.$2 < 0 ||
        point.$1 >= width ||
        point.$2 >= height) {
      return null;
    }
    return point;
  }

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
