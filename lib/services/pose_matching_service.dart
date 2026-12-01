import 'dart:math' as math;
import 'dart:ui';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../models/pose_item.dart';

enum PoseMatchDifficulty {
  easy(75, 'Thấp'),
  medium(85, 'Trung bình'),
  hard(92, 'Cao');

  final int threshold;
  final String label;

  const PoseMatchDifficulty(this.threshold, this.label);
}

class PoseMatchStreak {
  final int requiredFrames;
  int _count = 0;

  PoseMatchStreak({this.requiredFrames = 3}) : assert(requiredFrames > 0);

  int get count => _count;
  bool get isMatched => _count >= requiredFrames;

  bool update(bool matched) {
    _count = matched ? (_count + 1).clamp(0, requiredFrames).toInt() : 0;
    return isMatched;
  }

  void reset() => _count = 0;
}

class PoseMatchResult {
  final bool isSupported;
  final bool isMatched;
  final int score;
  final String feedback;
  final List<JointCorrection> corrections;

  const PoseMatchResult({
    required this.isSupported,
    required this.isMatched,
    required this.score,
    required this.feedback,
    this.corrections = const [],
  });

  PoseMatchResult withScore(int value) => PoseMatchResult(
    isSupported: isSupported,
    isMatched: isMatched,
    score: value,
    feedback: feedback,
    corrections: corrections,
  );
}

class JointCorrection {
  final PoseLandmarkType joint;
  final Offset delta;
  final double proximity;

  const JointCorrection({
    required this.joint,
    required this.delta,
    required this.proximity,
  });

  String get label {
    final side = joint.name.startsWith('left')
        ? 'trái'
        : joint.name.startsWith('right')
        ? 'phải'
        : '';
    final name = switch (joint) {
      PoseLandmarkType.leftShoulder || PoseLandmarkType.rightShoulder => 'Vai',
      PoseLandmarkType.leftElbow || PoseLandmarkType.rightElbow => 'Khuỷu tay',
      PoseLandmarkType.leftWrist || PoseLandmarkType.rightWrist => 'Cổ tay',
      PoseLandmarkType.leftHip || PoseLandmarkType.rightHip => 'Hông',
      PoseLandmarkType.leftKnee || PoseLandmarkType.rightKnee => 'Đầu gối',
      PoseLandmarkType.leftAnkle ||
      PoseLandmarkType.rightAnkle => 'Mắt cá chân',
      PoseLandmarkType.nose => 'Mũi',
      _ => 'Khớp',
    };
    return side.isEmpty ? name : '$name $side';
  }
}

class PoseMatchingService {
  static const _confidenceThreshold = 0.5;
  static const _minimumCustomLandmarkCount = 8;
  static const _minimumCustomCoverage = 0.8;
  static const _customScoreDistance = 0.18;
  static const _bodyLandmarks = [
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
  ];
  static const _oppositeSideLandmarks = {
    PoseLandmarkType.leftShoulder: PoseLandmarkType.rightShoulder,
    PoseLandmarkType.rightShoulder: PoseLandmarkType.leftShoulder,
    PoseLandmarkType.leftElbow: PoseLandmarkType.rightElbow,
    PoseLandmarkType.rightElbow: PoseLandmarkType.leftElbow,
    PoseLandmarkType.leftWrist: PoseLandmarkType.rightWrist,
    PoseLandmarkType.rightWrist: PoseLandmarkType.leftWrist,
    PoseLandmarkType.leftHip: PoseLandmarkType.rightHip,
    PoseLandmarkType.rightHip: PoseLandmarkType.leftHip,
    PoseLandmarkType.leftKnee: PoseLandmarkType.rightKnee,
    PoseLandmarkType.rightKnee: PoseLandmarkType.leftKnee,
    PoseLandmarkType.leftAnkle: PoseLandmarkType.rightAnkle,
    PoseLandmarkType.rightAnkle: PoseLandmarkType.leftAnkle,
  };

  static bool supports(PoseItem pose) {
    if (pose.id.startsWith('custom-') && !pose.isCustom) return false;
    if (pose.isCustom) {
      final landmarks = pose.customLandmarks;
      if (landmarks == null ||
          landmarks.length < _minimumCustomLandmarkCount ||
          !landmarks.containsKey(PoseLandmarkType.leftShoulder.name) ||
          !landmarks.containsKey(PoseLandmarkType.rightShoulder.name) ||
          !landmarks.containsKey(PoseLandmarkType.leftHip.name) ||
          !landmarks.containsKey(PoseLandmarkType.rightHip.name)) {
        return false;
      }
      if (landmarks.keys.any(
        (name) => !PoseLandmarkType.values.any((type) => type.name == name),
      )) {
        return false;
      }
      if (landmarks.values.any(
        (point) => !point.dx.isFinite || !point.dy.isFinite,
      )) {
        return false;
      }
      final width = _range(landmarks.values, (point) => point.dx);
      final height = _range(landmarks.values, (point) => point.dy);
      return math.sqrt(width * width + height * height) > 1e-6;
    }

    return pose.style == PoseStyle.standing ||
        pose.style == PoseStyle.handOnHip ||
        pose.style == PoseStyle.sitting ||
        pose.style == PoseStyle.walking ||
        pose.style == PoseStyle.travel;
  }

  static Map<String, Offset>? _builtInLandmarks(PoseItem pose) {
    if (pose.style == PoseStyle.couple ||
        pose.style == PoseStyle.family ||
        pose.style == PoseStyle.group) {
      return null;
    }

    final isSitting = pose.style == PoseStyle.sitting;
    final isLeaning = pose.poseVariant == PoseVariant.sittingLean;
    final isWalking =
        pose.style == PoseStyle.walking ||
        pose.style == PoseStyle.travel ||
        pose.poseVariant == PoseVariant.walking ||
        pose.poseVariant == PoseVariant.backpack ||
        pose.poseVariant == PoseVariant.lookout;
    final isCrossedArms = pose.poseVariant == PoseVariant.crossedArms;
    final isLookout = pose.poseVariant == PoseVariant.lookout;
    final hasHandOnHip =
        pose.style == PoseStyle.handOnHip ||
        pose.style == PoseStyle.travel ||
        pose.poseVariant == PoseVariant.confident ||
        pose.poseVariant == PoseVariant.elegant;

    final leftElbow = isSitting
        ? Offset(isLeaning ? -13 : -15, isLeaning ? 40 : 39)
        : isCrossedArms
        ? const Offset(-12, 43)
        : isLookout
        ? const Offset(-16, 26)
        : hasHandOnHip
        ? const Offset(-15, 40)
        : const Offset(-15, 40);
    final rightElbow = isSitting
        ? Offset(isLeaning ? 13 : 15, isLeaning ? 40 : 39)
        : isCrossedArms
        ? const Offset(12, 43)
        : isLookout
        ? const Offset(17, 38)
        : hasHandOnHip
        ? const Offset(16, 39)
        : const Offset(15, 40);
    final leftWrist = isSitting
        ? Offset(isLeaning ? -5 : -13, isLeaning ? 56 : 59)
        : isCrossedArms
        ? const Offset(8, 48)
        : isLookout
        ? const Offset(-6, 10)
        : hasHandOnHip
        ? const Offset(-9, 51)
        : const Offset(-12, 52);
    final rightWrist = isSitting
        ? Offset(isLeaning ? 5 : 13, isLeaning ? 56 : 59)
        : isCrossedArms
        ? const Offset(-8, 48)
        : isLookout
        ? const Offset(12, 52)
        : hasHandOnHip
        ? const Offset(7, 49)
        : const Offset(12, 52);

    final leftKnee = isSitting
        ? Offset(isLeaning ? -13 : -18, 64.5)
        : pose.poseVariant == PoseVariant.oneLeg
        ? const Offset(-13, 72)
        : isWalking
        ? const Offset(-15, 70)
        : const Offset(-7, 74);
    final rightKnee = isSitting
        ? Offset(isLeaning ? 13 : 18, 64.5)
        : pose.poseVariant == PoseVariant.oneLeg
        ? const Offset(10, 74)
        : isWalking
        ? const Offset(16, 68)
        : const Offset(7, 74);
    final leftAnkle = isSitting
        ? Offset(isLeaning ? 18 : -22, isLeaning ? 91 : 91)
        : pose.poseVariant == PoseVariant.oneLeg
        ? const Offset(-18, 96)
        : isWalking
        ? const Offset(-24, 91)
        : const Offset(-10, 96);
    final rightAnkle = isSitting
        ? Offset(isLeaning ? 18 : 22, 91)
        : pose.poseVariant == PoseVariant.oneLeg
        ? const Offset(12, 96)
        : isWalking
        ? const Offset(9, 91)
        : const Offset(10, 96);

    return _normalizePoints({
      'leftShoulder': const Offset(-10, 27),
      'rightShoulder': const Offset(10, 27),
      'leftElbow': leftElbow,
      'rightElbow': rightElbow,
      'leftWrist': leftWrist,
      'rightWrist': rightWrist,
      'leftHip': const Offset(-5, 51),
      'rightHip': const Offset(5, 51),
      'leftKnee': leftKnee,
      'rightKnee': rightKnee,
      'leftAnkle': leftAnkle,
      'rightAnkle': rightAnkle,
    });
  }

  static Map<String, Offset>? customLandmarksFromPose(Pose pose) {
    final points = <String, Offset>{};
    for (final type in _bodyLandmarks) {
      final landmark = pose.landmarks[type];
      if (landmark == null || landmark.likelihood < _confidenceThreshold) {
        continue;
      }
      points[type.name] = Offset(landmark.x, landmark.y);
    }
    final hasShoulders =
        points.containsKey(PoseLandmarkType.leftShoulder.name) &&
        points.containsKey(PoseLandmarkType.rightShoulder.name);
    final hasHips =
        points.containsKey(PoseLandmarkType.leftHip.name) &&
        points.containsKey(PoseLandmarkType.rightHip.name);
    if (points.length < 8 || !hasShoulders || !hasHips) return null;
    return _normalizePoints(points);
  }

  static PoseMatchResult evaluate(
    Pose? pose,
    PoseItem target, {
    int matchThreshold = 85,
    bool swapViewerRelativeSides = true,
  }) {
    if (!supports(target)) {
      final isGroupPose =
          target.style == PoseStyle.couple ||
          target.style == PoseStyle.family ||
          target.style == PoseStyle.group;
      return PoseMatchResult(
        isSupported: false,
        isMatched: false,
        score: 0,
        feedback: target.isCustom || target.id.startsWith('custom-')
            ? 'Dáng tùy chỉnh thiếu khớp hợp lệ. Hãy kiểm tra hoặc tạo lại mẫu.'
            : isGroupPose
            ? 'AI hiện chỉ theo dõi một người. Mẫu đôi/nhóm có thể căn thủ công bằng khung mẫu.'
            : 'Dáng mẫu này chưa được hỗ trợ căn tự động.',
      );
    }
    if (pose == null) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback: 'Đưa người mẫu vào khung hình để bắt đầu căn dáng.',
      );
    }

    if (target.isCustom) {
      return _evaluateCustom(
        pose,
        target,
        matchThreshold,
        swapViewerRelativeSides: swapViewerRelativeSides,
      );
    }

    if (target.style == PoseStyle.standing &&
        target.poseVariant == PoseVariant.relaxed) {
      final landmarks = pose.landmarks;
      final leftElbow = _jointAngle(
        landmarks,
        PoseLandmarkType.leftShoulder,
        PoseLandmarkType.leftElbow,
        PoseLandmarkType.leftWrist,
      );
      final rightElbow = _jointAngle(
        landmarks,
        PoseLandmarkType.rightShoulder,
        PoseLandmarkType.rightElbow,
        PoseLandmarkType.rightWrist,
      );
      return _evaluateStanding(
        landmarks,
        leftElbow,
        rightElbow,
        matchThreshold,
      );
    }

    if (target.style == PoseStyle.handOnHip) {
      final landmarks = pose.landmarks;
      final leftElbow = _jointAngle(
        landmarks,
        PoseLandmarkType.leftShoulder,
        PoseLandmarkType.leftElbow,
        PoseLandmarkType.leftWrist,
      );
      final rightElbow = _jointAngle(
        landmarks,
        PoseLandmarkType.rightShoulder,
        PoseLandmarkType.rightElbow,
        PoseLandmarkType.rightWrist,
      );
      return _evaluateHandOnHip(
        landmarks,
        leftElbow,
        rightElbow,
        matchThreshold,
      );
    }

    final referenceLandmarks = _builtInLandmarks(target);
    if (referenceLandmarks != null) {
      final referencePose = PoseItem(
        id: target.id,
        title: target.title,
        description: target.description,
        category: target.category,
        style: target.style,
        customLandmarks: referenceLandmarks,
        landmarksAreViewerRelative: true,
        poseVariant: target.poseVariant,
      );
      return _evaluateCustom(
        pose,
        referencePose,
        matchThreshold,
        swapViewerRelativeSides: swapViewerRelativeSides,
      );
    }

    final landmarks = pose.landmarks;
    final leftElbow = _jointAngle(
      landmarks,
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.leftElbow,
      PoseLandmarkType.leftWrist,
    );
    final rightElbow = _jointAngle(
      landmarks,
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.rightElbow,
      PoseLandmarkType.rightWrist,
    );

    return _evaluateStanding(landmarks, leftElbow, rightElbow, matchThreshold);
  }

  static PoseMatchResult _evaluateCustom(
    Pose pose,
    PoseItem target,
    int matchThreshold, {
    required bool swapViewerRelativeSides,
  }) {
    final targetLandmarks = target.customLandmarks!;
    final matchedPoints = <String, (Offset, Offset)>{};
    for (final entry in targetLandmarks.entries) {
      final type = PoseLandmarkType.values.byName(entry.key);
      final detectedType =
          target.landmarksAreViewerRelative && swapViewerRelativeSides
          ? _oppositeSideLandmarks[type] ?? type
          : type;
      final detected = pose.landmarks[detectedType];
      if (detected == null || detected.likelihood < _confidenceThreshold) {
        continue;
      }
      matchedPoints[entry.key] = (entry.value, Offset(detected.x, detected.y));
    }

    final minimumLandmarks = math
        .max(
          _minimumCustomLandmarkCount,
          (targetLandmarks.length * _minimumCustomCoverage).ceil(),
        )
        .clamp(0, targetLandmarks.length);
    final hasRequiredShoulders =
        !targetLandmarks.containsKey(PoseLandmarkType.leftShoulder.name) ||
        matchedPoints.containsKey(PoseLandmarkType.leftShoulder.name);
    final hasRequiredRightShoulder =
        !targetLandmarks.containsKey(PoseLandmarkType.rightShoulder.name) ||
        matchedPoints.containsKey(PoseLandmarkType.rightShoulder.name);
    final hasRequiredLeftHip =
        !targetLandmarks.containsKey(PoseLandmarkType.leftHip.name) ||
        matchedPoints.containsKey(PoseLandmarkType.leftHip.name);
    final hasRequiredRightHip =
        !targetLandmarks.containsKey(PoseLandmarkType.rightHip.name) ||
        matchedPoints.containsKey(PoseLandmarkType.rightHip.name);
    if (matchedPoints.length < minimumLandmarks ||
        !hasRequiredShoulders ||
        !hasRequiredRightShoulder ||
        !hasRequiredLeftHip ||
        !hasRequiredRightHip) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback:
            'Đưa toàn bộ cơ thể vào khung hình; giữ rõ hai vai, hông và các khớp cần thiết.',
      );
    }

    final targetPoints = {
      for (final entry in matchedPoints.entries) entry.key: entry.value.$1,
    };
    final detectedPoints = {
      for (final entry in matchedPoints.entries) entry.key: entry.value.$2,
    };
    final alignedPoints = _alignToTarget(targetPoints, detectedPoints);
    final alignmentScale = _alignmentScale(targetPoints, detectedPoints);
    final targetWidth = _range(targetPoints.values, (point) => point.dx);
    final targetHeight = _range(targetPoints.values, (point) => point.dy);
    final targetDiagonal = math.sqrt(
      targetWidth * targetWidth + targetHeight * targetHeight,
    );
    if (targetDiagonal == 0) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback: 'Ảnh mẫu không có đủ khoảng cách giữa các khớp.',
      );
    }
    final normalizedDistances = matchedPoints.keys.map(
      (key) =>
          (targetPoints[key]! - alignedPoints[key]!).distance / targetDiagonal,
    );
    final meanDistance = math.sqrt(
      normalizedDistances
              .map((distance) => distance * distance)
              .reduce((first, second) => first + second) /
          matchedPoints.length,
    );
    final score = (100 * (1 - meanDistance / _customScoreDistance))
        .round()
        .clamp(0, 100);
    final isMatched = score >= matchThreshold.clamp(0, 100);
    final corrections = <JointCorrection>[];
    if (!isMatched && alignmentScale > 0) {
      for (final entry in matchedPoints.entries) {
        final difference = targetPoints[entry.key]! - alignedPoints[entry.key]!;
        final normalizedDistance = difference.distance / targetDiagonal;
        if (normalizedDistance < 0.008) continue;
        final type = PoseLandmarkType.values.byName(entry.key);
        final detectedType =
            target.landmarksAreViewerRelative && swapViewerRelativeSides
            ? _oppositeSideLandmarks[type] ?? type
            : type;
        corrections.add(
          JointCorrection(
            joint: detectedType,
            delta: difference / alignmentScale,
            proximity: (1 - normalizedDistance / _customScoreDistance).clamp(
              0.0,
              1.0,
            ),
          ),
        );
      }
      _sortCorrections(corrections);
    }

    return PoseMatchResult(
      isSupported: true,
      isMatched: isMatched,
      score: score,
      feedback: isMatched
          ? 'Dáng đã khớp ảnh mẫu. Hãy giữ nguyên tư thế.'
          : 'Khung xương là dáng hiện tại; mũi tên chỉ khớp cần chỉnh.',
      corrections: corrections,
    );
  }

  static double _alignmentScale(
    Map<String, Offset> target,
    Map<String, Offset> detected,
  ) {
    final targetCenter = _center(target.values);
    final detectedCenter = _center(detected.values);
    var numerator = 0.0;
    var denominator = 0.0;
    for (final key in target.keys) {
      final targetOffset = target[key]! - targetCenter;
      final detectedOffset = detected[key]! - detectedCenter;
      numerator +=
          targetOffset.dx * detectedOffset.dx +
          targetOffset.dy * detectedOffset.dy;
      denominator += detectedOffset.distanceSquared;
    }
    if (denominator == 0) return 0;
    return (numerator / denominator).clamp(0.0, double.infinity);
  }

  static Map<String, Offset> _alignToTarget(
    Map<String, Offset> target,
    Map<String, Offset> detected,
  ) {
    final targetCenter = _center(target.values);
    final detectedCenter = _center(detected.values);
    var numerator = 0.0;
    var denominator = 0.0;
    for (final key in target.keys) {
      final targetOffset = target[key]! - targetCenter;
      final detectedOffset = detected[key]! - detectedCenter;
      numerator +=
          targetOffset.dx * detectedOffset.dx +
          targetOffset.dy * detectedOffset.dy;
      denominator += detectedOffset.distanceSquared;
    }
    if (denominator == 0 || numerator <= 0) return detected;
    final scale = (numerator / denominator).clamp(0.0, double.infinity);
    return {
      for (final key in detected.keys)
        key: (detected[key]! - detectedCenter) * scale + targetCenter,
    };
  }

  static Offset _center(Iterable<Offset> points) {
    var x = 0.0;
    var y = 0.0;
    var count = 0;
    for (final point in points) {
      x += point.dx;
      y += point.dy;
      count++;
    }
    return Offset(x / count, y / count);
  }

  static double _range(
    Iterable<Offset> points,
    double Function(Offset) coordinate,
  ) {
    final values = points.map(coordinate);
    return values.reduce(math.max) - values.reduce(math.min);
  }

  static void _sortCorrections(List<JointCorrection> corrections) {
    corrections.sort((first, second) {
      final proximityOrder = first.proximity.compareTo(second.proximity);
      return proximityOrder != 0
          ? proximityOrder
          : first.joint.index.compareTo(second.joint.index);
    });
  }

  static Map<String, Offset> _normalizePoints(Map<String, Offset> points) {
    final minX = points.values.map((point) => point.dx).reduce(math.min);
    final maxX = points.values.map((point) => point.dx).reduce(math.max);
    final minY = points.values.map((point) => point.dy).reduce(math.min);
    final maxY = points.values.map((point) => point.dy).reduce(math.max);
    final scale = math.max(maxX - minX, maxY - minY);
    return {
      for (final entry in points.entries)
        entry.key: Offset(
          scale == 0 ? 0.5 : (entry.value.dx - minX) / scale,
          scale == 0 ? 0.5 : (entry.value.dy - minY) / scale,
        ),
    };
  }

  static PoseMatchResult _evaluateStanding(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    double? leftElbow,
    double? rightElbow,
    int matchThreshold,
  ) {
    final elbows = [leftElbow, rightElbow].whereType<double>().toList();
    if (elbows.length < 2) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback: 'Đưa đủ hai vai, khuỷu tay và cổ tay vào khung hình.',
      );
    }

    final knees = [
      _jointAngle(
        landmarks,
        PoseLandmarkType.leftHip,
        PoseLandmarkType.leftKnee,
        PoseLandmarkType.leftAnkle,
      ),
      _jointAngle(
        landmarks,
        PoseLandmarkType.rightHip,
        PoseLandmarkType.rightKnee,
        PoseLandmarkType.rightAnkle,
      ),
    ].whereType<double>().toList();
    if (knees.length < 2) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback: 'Đưa đủ hông, đầu gối và mắt cá chân vào khung hình.',
      );
    }
    final armsStraight = elbows.every((angle) => angle >= 135);
    final legsStraight = knees.every((angle) => angle >= 140);
    final elbowScore = _angleScore(elbows, 165, 35);
    final kneeScore = _angleScore(knees, 180, 35);
    final score = ((elbowScore + kneeScore) / 2).round();
    final isMatched = score >= matchThreshold.clamp(0, 100);
    final corrections = <JointCorrection>[];
    if (!isMatched) {
      corrections.addAll(
        [
          _straightenJointCorrection(
            landmarks,
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.leftElbow,
            PoseLandmarkType.leftWrist,
          ),
          _straightenJointCorrection(
            landmarks,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.rightElbow,
            PoseLandmarkType.rightWrist,
          ),
          _straightenJointCorrection(
            landmarks,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.leftAnkle,
          ),
          _straightenJointCorrection(
            landmarks,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.rightKnee,
            PoseLandmarkType.rightAnkle,
          ),
        ].whereType<JointCorrection>(),
      );
      _sortCorrections(corrections);
    }

    return PoseMatchResult(
      isSupported: true,
      isMatched: isMatched,
      score: score,
      feedback: isMatched
          ? 'Giữ dáng, gần khớp rồi!'
          : armsStraight
          ? legsStraight
                ? 'Giữ dáng, gần khớp rồi!'
                : 'Duỗi chân nhẹ và giữ người thẳng.'
          : 'Thả hai tay tự nhiên dọc theo thân người.',
      corrections: corrections,
    );
  }

  static PoseMatchResult _evaluateHandOnHip(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    double? leftElbow,
    double? rightElbow,
    int matchThreshold,
  ) {
    final torsoLengths = [
      _distance(
        _point(landmarks, PoseLandmarkType.leftShoulder),
        _point(landmarks, PoseLandmarkType.leftHip),
      ),
      _distance(
        _point(landmarks, PoseLandmarkType.rightShoulder),
        _point(landmarks, PoseLandmarkType.rightHip),
      ),
    ].whereType<double>().toList();
    final torsoLength = torsoLengths.isEmpty
        ? null
        : torsoLengths.reduce((first, second) => first + second) /
              torsoLengths.length;
    final leftWristNearHip = _isWristNearHip(
      landmarks,
      PoseLandmarkType.leftWrist,
      PoseLandmarkType.leftHip,
      torsoLength,
    );
    final rightWristNearHip = _isWristNearHip(
      landmarks,
      PoseLandmarkType.rightWrist,
      PoseLandmarkType.rightHip,
      torsoLength,
    );
    final leftHandOnHip =
        leftElbow != null &&
        leftElbow >= 90 &&
        leftElbow <= 155 &&
        leftWristNearHip;
    final rightHandOnHip =
        rightElbow != null &&
        rightElbow >= 90 &&
        rightElbow <= 155 &&
        rightWristNearHip;
    final validArms = [leftElbow, rightElbow].whereType<double>().toList();
    final hasBothTorsoSides = [
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.rightHip,
    ].every((type) => _point(landmarks, type) != null);

    if (validArms.isEmpty ||
        !hasBothTorsoSides ||
        torsoLength == null ||
        torsoLength == 0) {
      return const PoseMatchResult(
        isSupported: true,
        isMatched: false,
        score: 0,
        feedback: 'Đưa thân trên và hai tay vào khung hình.',
      );
    }

    final matched = leftHandOnHip || rightHandOnHip;
    final scores = [
      _handPositionScore(
        landmarks,
        PoseLandmarkType.leftWrist,
        PoseLandmarkType.leftHip,
        torsoLength,
        leftElbow,
      ),
      _handPositionScore(
        landmarks,
        PoseLandmarkType.rightWrist,
        PoseLandmarkType.rightHip,
        torsoLength,
        rightElbow,
      ),
    ];
    final score = matched
        ? 100
        : scores
              .reduce((first, second) => math.max(first, second).toDouble())
              .round();
    final corrections = <JointCorrection>[];
    if (score < matchThreshold) {
      for (final (wristType, hipType, elbowType, elbowAngle, scoreIndex) in [
        (
          PoseLandmarkType.leftWrist,
          PoseLandmarkType.leftHip,
          PoseLandmarkType.leftElbow,
          leftElbow,
          0,
        ),
        (
          PoseLandmarkType.rightWrist,
          PoseLandmarkType.rightHip,
          PoseLandmarkType.rightElbow,
          rightElbow,
          1,
        ),
      ]) {
        final wrist = _point(landmarks, wristType);
        final hip = _point(landmarks, hipType);
        final shoulderType = wristType == PoseLandmarkType.leftWrist
            ? PoseLandmarkType.leftShoulder
            : PoseLandmarkType.rightShoulder;
        final shoulder = _point(landmarks, shoulderType);
        final elbow = _point(landmarks, elbowType);
        if (wrist == null || hip == null || elbowAngle == null) continue;
        final wristDistance = (wrist - hip).distance;
        final allowedWristDistance = torsoLength * 0.35;
        if (wristDistance > allowedWristDistance) {
          final target =
              hip + (wrist - hip) * (allowedWristDistance / wristDistance);
          corrections.add(
            JointCorrection(
              joint: wristType,
              delta: target - wrist,
              proximity: (scores[scoreIndex] / 100).clamp(0.0, 1.0),
            ),
          );
        }
        if (elbowAngle < 90 || elbowAngle > 155) {
          if (shoulder != null && elbow != null) {
            final bend = _bendJointCorrection(
              shoulder,
              elbow,
              wrist,
              elbowType,
            );
            if (bend != null) corrections.add(bend);
          }
        }
      }
      _sortCorrections(corrections);
    }

    return PoseMatchResult(
      isSupported: true,
      isMatched: score >= matchThreshold.clamp(0, 100),
      score: score,
      feedback: score >= matchThreshold.clamp(0, 100)
          ? 'Đẹp rồi! Giữ tay ở hông.'
          : 'Gập một tay và đưa bàn tay về phía hông.',
      corrections: corrections,
    );
  }

  static JointCorrection? _straightenJointCorrection(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType firstType,
    PoseLandmarkType jointType,
    PoseLandmarkType lastType,
  ) {
    final first = _point(landmarks, firstType);
    final joint = _point(landmarks, jointType);
    final last = _point(landmarks, lastType);
    if (first == null || joint == null || last == null) return null;
    final axis = last - first;
    final axisLength = axis.distance;
    if (axisLength == 0) return null;
    final firstLength = (joint - first).distance;
    final lastLength = (last - joint).distance;
    final along =
        ((firstLength * firstLength -
                    lastLength * lastLength +
                    axisLength * axisLength) /
                (2 * axisLength))
            .clamp(0.0, axisLength)
            .toDouble();
    final target = first + axis / axisLength * along;
    final delta = target - joint;
    if (delta.distance < axisLength * 0.015) return null;
    return JointCorrection(
      joint: jointType,
      delta: delta,
      proximity: (1 - delta.distance / axisLength).clamp(0.0, 1.0),
    );
  }

  static JointCorrection? _bendJointCorrection(
    Offset shoulder,
    Offset elbow,
    Offset wrist,
    PoseLandmarkType elbowType,
  ) {
    final armAxis = wrist - shoulder;
    final length = armAxis.distance;
    if (length == 0) return null;
    final perpendicular = Offset(-armAxis.dy / length, armAxis.dx / length);
    final midpoint = shoulder + armAxis / 2;
    final side =
        ((elbow - midpoint).dx * perpendicular.dx +
                (elbow - midpoint).dy * perpendicular.dy) <
            0
        ? -1.0
        : 1.0;
    final target = midpoint + perpendicular * (length * 0.29 * side);
    final delta = target - elbow;
    if (delta.distance < length * 0.015) return null;
    return JointCorrection(
      joint: elbowType,
      delta: delta,
      proximity: (1 - delta.distance / (length * 0.6)).clamp(0.0, 1.0),
    );
  }

  static double _handPositionScore(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType wristType,
    PoseLandmarkType hipType,
    double torsoLength,
    double? elbowAngle,
  ) {
    final wristDistance = _distance(
      _point(landmarks, wristType),
      _point(landmarks, hipType),
    );
    if (wristDistance == null || elbowAngle == null) return 0;
    final distanceScore = (100 - wristDistance / torsoLength * 200)
        .clamp(0, 100)
        .toDouble();
    final bendScore = (100 - (elbowAngle - 125).abs() * 2)
        .clamp(0, 100)
        .toDouble();
    return (distanceScore + bendScore) / 2;
  }

  static bool _isWristNearHip(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType wristType,
    PoseLandmarkType hipType,
    double? torsoLength,
  ) {
    if (torsoLength == null || torsoLength == 0) return false;
    final distance = _distance(
      _point(landmarks, wristType),
      _point(landmarks, hipType),
    );
    return distance != null && distance <= torsoLength * 0.35;
  }

  static double _angleScore(List<double> angles, double target, double range) {
    final averageError =
        angles.fold<double>(
          0,
          (total, angle) => total + (angle - target).abs(),
        ) /
        angles.length;
    return (100 - averageError / range * 100).clamp(0, 100).toDouble();
  }

  static double? _jointAngle(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType firstType,
    PoseLandmarkType jointType,
    PoseLandmarkType lastType,
  ) {
    final first = _point(landmarks, firstType);
    final joint = _point(landmarks, jointType);
    final last = _point(landmarks, lastType);
    if (first == null || joint == null || last == null) return null;

    final firstVector = first - joint;
    final lastVector = last - joint;
    final denominator = firstVector.distance * lastVector.distance;
    if (denominator == 0) return null;
    final cosine =
        (firstVector.dx * lastVector.dx + firstVector.dy * lastVector.dy) /
        denominator;
    return math.acos(cosine.clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  static Offset? _point(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType type,
  ) {
    final landmark = landmarks[type];
    if (landmark == null || landmark.likelihood < _confidenceThreshold) {
      return null;
    }
    return Offset(landmark.x, landmark.y);
  }

  static double? _distance(Offset? first, Offset? second) =>
      first == null || second == null ? null : (first - second).distance;
}
