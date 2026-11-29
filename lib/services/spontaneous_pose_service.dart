import 'dart:ui';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'pose_matching_service.dart';

class SpontaneousPoseAdvice {
  final String title;
  final String detail;
  final List<JointCorrection> corrections;

  const SpontaneousPoseAdvice({
    required this.title,
    required this.detail,
    this.corrections = const [],
  });
}

class SpontaneousPoseService {
  static const _confidenceThreshold = 0.5;
  static const _handOnHipDistance = 0.3;

  static SpontaneousPoseAdvice evaluate(Pose? pose) {
    if (pose == null) {
      return const SpontaneousPoseAdvice(
        title: 'Đang tìm người',
        detail: 'Hãy đưa người và hai vai vào khung rõ hơn.',
      );
    }

    final leftShoulder = _landmark(pose, PoseLandmarkType.leftShoulder);
    final rightShoulder = _landmark(pose, PoseLandmarkType.rightShoulder);
    final leftElbow = _landmark(pose, PoseLandmarkType.leftElbow);
    final rightElbow = _landmark(pose, PoseLandmarkType.rightElbow);
    final leftWrist = _landmark(pose, PoseLandmarkType.leftWrist);
    final rightWrist = _landmark(pose, PoseLandmarkType.rightWrist);
    final leftHip = _landmark(pose, PoseLandmarkType.leftHip);
    final rightHip = _landmark(pose, PoseLandmarkType.rightHip);
    final leftKnee = _landmark(pose, PoseLandmarkType.leftKnee);
    final rightKnee = _landmark(pose, PoseLandmarkType.rightKnee);
    final leftAnkle = _landmark(pose, PoseLandmarkType.leftAnkle);
    final rightAnkle = _landmark(pose, PoseLandmarkType.rightAnkle);

    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null ||
        leftKnee == null ||
        rightKnee == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return const SpontaneousPoseAdvice(
        title: 'Đưa cả người vào khung',
        detail: 'Lùi nhẹ để camera nhìn rõ vai, hông, đầu gối và cổ chân.',
      );
    }

    final shoulderWidth = (leftShoulder.x - rightShoulder.x).abs();
    final torsoLength =
        (_distance(leftShoulder, leftHip) +
            _distance(rightShoulder, rightHip)) /
        2;
    if (shoulderWidth == 0 || torsoLength == 0) {
      return const SpontaneousPoseAdvice(
        title: 'Đưa cả người vào khung',
        detail: 'Lùi nhẹ để camera nhìn rõ vai, hông, đầu gối và cổ chân.',
      );
    }

    final legsAreStanding =
        leftKnee.y - leftHip.y > torsoLength * 0.25 &&
        rightKnee.y - rightHip.y > torsoLength * 0.25 &&
        leftAnkle.y - leftKnee.y > torsoLength * 0.18 &&
        rightAnkle.y - rightKnee.y > torsoLength * 0.18;
    if (!legsAreStanding) {
      return const SpontaneousPoseAdvice(
        title: 'Chưa nhận diện dáng đứng',
        detail: 'Đứng thẳng và lùi nhẹ để thấy rõ toàn thân.',
      );
    }

    final shoulderTilt = (leftShoulder.y - rightShoulder.y).abs();
    if (shoulderTilt / shoulderWidth > 0.12) {
      final higherShoulder = leftShoulder.y < rightShoulder.y
          ? PoseLandmarkType.leftShoulder
          : PoseLandmarkType.rightShoulder;
      final higherPoint = higherShoulder == PoseLandmarkType.leftShoulder
          ? leftShoulder
          : rightShoulder;
      final lowerPoint = higherShoulder == PoseLandmarkType.leftShoulder
          ? rightShoulder
          : leftShoulder;
      final side = higherShoulder == PoseLandmarkType.leftShoulder
          ? 'trái'
          : 'phải';
      return SpontaneousPoseAdvice(
        title: 'Thả vai cân hơn',
        detail: 'Hạ vai $side của người mẫu nhẹ để hai vai cân hơn.',
        corrections: [
          JointCorrection(
            joint: higherShoulder,
            delta: Offset(0, lowerPoint.y - higherPoint.y),
            proximity: 0,
          ),
        ],
      );
    }

    final arms = [
      _ArmPose(
        side: 'trái',
        wristType: PoseLandmarkType.leftWrist,
        wrist: leftWrist,
        elbow: leftElbow,
        hip: leftHip,
      ),
      _ArmPose(
        side: 'phải',
        wristType: PoseLandmarkType.rightWrist,
        wrist: rightWrist,
        elbow: rightElbow,
        hip: rightHip,
      ),
    ].where((arm) => arm.wrist != null && arm.elbow != null).toList();
    if (arms.isEmpty) {
      return const SpontaneousPoseAdvice(
        title: 'Đưa hai tay vào khung',
        detail: 'Cần nhìn rõ khuỷu tay và cổ tay để chỉ cách tạo dáng.',
      );
    }

    arms.sort(
      (first, second) => _distance(
        second.wrist!,
        second.hip,
      ).compareTo(_distance(first.wrist!, first.hip)),
    );
    final arm = arms.first;
    final wrist = arm.wrist!;
    final hip = arm.hip;
    final wristHipDistance = _distance(wrist, hip);
    if (wristHipDistance <= torsoLength * _handOnHipDistance) {
      return SpontaneousPoseAdvice(
        title: 'Tư thế sẵn sàng',
        detail: 'Tay ${arm.side} đã gần hông. Giữ dáng và thử nghiêng nhẹ vai.',
      );
    }

    final targetDistance = torsoLength * _handOnHipDistance;
    final target = Offset(
      hip.x + (wrist.x - hip.x) * targetDistance / wristHipDistance,
      hip.y + (wrist.y - hip.y) * targetDistance / wristHipDistance,
    );
    return SpontaneousPoseAdvice(
      title: 'Đưa tay ${arm.side} lên hông',
      detail:
          'Đưa bàn tay ${arm.side} của người mẫu về phía hông ${arm.side}, gập khuỷu tay nhẹ.',
      corrections: [
        JointCorrection(
          joint: arm.wristType,
          delta: Offset(target.dx - wrist.x, target.dy - wrist.y),
          proximity: 0,
        ),
      ],
    );
  }

  static double _distance(PoseLandmark first, PoseLandmark second) =>
      Offset(first.x - second.x, first.y - second.y).distance;

  static PoseLandmark? _landmark(Pose pose, PoseLandmarkType type) {
    final landmark = pose.landmarks[type];
    if (landmark == null || landmark.likelihood < _confidenceThreshold) {
      return null;
    }
    return landmark;
  }
}

class _ArmPose {
  final String side;
  final PoseLandmarkType wristType;
  final PoseLandmark? wrist;
  final PoseLandmark? elbow;
  final PoseLandmark hip;

  const _ArmPose({
    required this.side,
    required this.wristType,
    required this.wrist,
    required this.elbow,
    required this.hip,
  });
}
