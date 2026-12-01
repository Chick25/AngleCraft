import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../services/pose_matching_service.dart';

class PoseSkeletonOverlay extends StatelessWidget {
  final Pose pose;
  final Size imageSize;
  final double previewAspectRatio;
  final InputImageRotation rotation;
  final CameraLensDirection lensDirection;
  final bool isMatched;
  final List<JointCorrection> corrections;
  final bool showSkeleton;

  const PoseSkeletonOverlay({
    super.key,
    required this.pose,
    required this.imageSize,
    required this.previewAspectRatio,
    required this.rotation,
    required this.lensDirection,
    required this.isMatched,
    this.corrections = const [],
    this.showSkeleton = true,
  });

  @visibleForTesting
  static Offset projectPoint({
    required Offset point,
    required Size imageSize,
    required double previewAspectRatio,
    required Size canvasSize,
    required InputImageRotation rotation,
    required CameraLensDirection lensDirection,
    required bool isIOS,
  }) {
    var x = switch (rotation) {
      InputImageRotation.rotation90deg =>
        point.dx / (isIOS ? imageSize.width : imageSize.height),
      InputImageRotation.rotation270deg =>
        1 - point.dx / (isIOS ? imageSize.width : imageSize.height),
      InputImageRotation.rotation0deg || InputImageRotation.rotation180deg =>
        lensDirection == CameraLensDirection.back
            ? point.dx / imageSize.width
            : 1 - point.dx / imageSize.width,
    };
    var y =
        rotation == InputImageRotation.rotation90deg ||
            rotation == InputImageRotation.rotation270deg
        ? point.dy / (isIOS ? imageSize.height : imageSize.width)
        : point.dy / imageSize.height;

    final viewportAspectRatio = canvasSize.width / canvasSize.height;
    if (previewAspectRatio > viewportAspectRatio) {
      final visibleWidth = viewportAspectRatio / previewAspectRatio;
      x = (x - (1 - visibleWidth) / 2) / visibleWidth;
    } else if (previewAspectRatio < viewportAspectRatio) {
      final visibleHeight = previewAspectRatio / viewportAspectRatio;
      y = (y - (1 - visibleHeight) / 2) / visibleHeight;
    }

    return Offset(x * canvasSize.width, y * canvasSize.height);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PoseSkeletonPainter(
      pose: pose,
      imageSize: imageSize,
      previewAspectRatio: previewAspectRatio,
      rotation: rotation,
      lensDirection: lensDirection,
      isMatched: isMatched,
      corrections: corrections,
      showSkeleton: showSkeleton,
    ),
  );
}

class _PoseSkeletonPainter extends CustomPainter {
  final Pose pose;
  final Size imageSize;
  final double previewAspectRatio;
  final InputImageRotation rotation;
  final CameraLensDirection lensDirection;
  final bool isMatched;
  final List<JointCorrection> corrections;
  final bool showSkeleton;

  const _PoseSkeletonPainter({
    required this.pose,
    required this.imageSize,
    required this.previewAspectRatio,
    required this.rotation,
    required this.lensDirection,
    required this.isMatched,
    required this.corrections,
    required this.showSkeleton,
  });

  static const _connections = <(PoseLandmarkType, PoseLandmarkType)>[
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
    (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
    (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip),
    (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
    (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
    (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
    (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
    (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
  ];
  static const _bodyJoints = <PoseLandmarkType>{
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.rightWrist,
    PoseLandmarkType.leftHip,
    PoseLandmarkType.rightHip,
    PoseLandmarkType.leftKnee,
    PoseLandmarkType.rightKnee,
    PoseLandmarkType.leftAnkle,
    PoseLandmarkType.rightAnkle,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final correctionsByJoint = {
      for (final correction in corrections) correction.joint: correction,
    };

    if (showSkeleton) {
      for (final (firstType, secondType) in _connections) {
        final first = pose.landmarks[firstType];
        final second = pose.landmarks[secondType];
        if (first == null ||
            second == null ||
            first.likelihood < 0.35 ||
            second.likelihood < 0.35) {
          continue;
        }
        final firstPoint = _translate(Offset(first.x, first.y), size);
        final secondPoint = _translate(Offset(second.x, second.y), size);
        final color = _jointColor(firstType, correctionsByJoint);
        canvas.drawLine(
          firstPoint,
          secondPoint,
          Paint()
            ..color = color
            ..strokeWidth = size.shortestSide * 0.008
            ..strokeCap = StrokeCap.round,
        );
      }

      for (final type in _bodyJoints) {
        final landmark = pose.landmarks[type];
        if (landmark == null) continue;
        if (landmark.likelihood < 0.35) continue;
        canvas.drawCircle(
          _translate(Offset(landmark.x, landmark.y), size),
          size.shortestSide * 0.012,
          Paint()..color = _jointColor(type, correctionsByJoint),
        );
      }
    }

    for (final correction in corrections) {
      final landmark = pose.landmarks[correction.joint];
      if (landmark == null || landmark.likelihood < 0.35) continue;
      final start = _translate(Offset(landmark.x, landmark.y), size);
      final rawEnd = _translate(
        Offset(
          landmark.x + correction.delta.dx,
          landmark.y + correction.delta.dy,
        ),
        size,
      );
      final vector = rawEnd - start;
      if (vector.distance < 1) continue;
      final maximumLength = size.shortestSide * 0.16;
      final end =
          start +
          vector * (math.min(vector.distance, maximumLength) / vector.distance);
      final color = _jointColor(correction.joint, correctionsByJoint);
      final arrowPaint = Paint()
        ..color = color
        ..strokeWidth = size.shortestSide * 0.006
        ..strokeCap = StrokeCap.round;
      final unit = (end - start) / (end - start).distance;
      final headLength = size.shortestSide * 0.025;
      final perpendicular = Offset(-unit.dy, unit.dx);
      canvas
        ..drawLine(start, end, arrowPaint)
        ..drawLine(
          end,
          end - unit * headLength + perpendicular * headLength * 0.55,
          arrowPaint,
        )
        ..drawLine(
          end,
          end - unit * headLength - perpendicular * headLength * 0.55,
          arrowPaint,
        );
    }
  }

  Color _jointColor(
    PoseLandmarkType joint,
    Map<PoseLandmarkType, JointCorrection> correctionsByJoint,
  ) {
    if (isMatched) return Colors.greenAccent;
    final correction = correctionsByJoint[joint];
    if (correction == null) return Colors.greenAccent;
    if (correction.proximity >= 0.75) return Colors.greenAccent;
    if (correction.proximity >= 0.4) return Colors.yellowAccent;
    return Colors.deepOrangeAccent;
  }

  Offset _translate(Offset point, Size canvasSize) {
    return PoseSkeletonOverlay.projectPoint(
      point: point,
      imageSize: imageSize,
      previewAspectRatio: previewAspectRatio,
      canvasSize: canvasSize,
      rotation: rotation,
      lensDirection: lensDirection,
      isIOS: defaultTargetPlatform == TargetPlatform.iOS,
    );
  }

  @override
  bool shouldRepaint(covariant _PoseSkeletonPainter oldDelegate) =>
      oldDelegate.pose != pose ||
      oldDelegate.imageSize != imageSize ||
      oldDelegate.previewAspectRatio != previewAspectRatio ||
      oldDelegate.rotation != rotation ||
      oldDelegate.lensDirection != lensDirection ||
      oldDelegate.isMatched != isMatched ||
      oldDelegate.showSkeleton != showSkeleton ||
      !listEquals(oldDelegate.corrections, corrections);
}
