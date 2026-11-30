import 'package:angle_craft/services/spontaneous_pose_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

void main() {
  test('asks for a visible person when pose is unavailable', () {
    final advice = SpontaneousPoseService.evaluate(null);

    expect(advice.title, 'Đang tìm người');
  });

  test('gives a specific shoulder adjustment with an arrow', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 48),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (44, 140),
      PoseLandmarkType.rightKnee: const (56, 140),
      PoseLandmarkType.leftAnkle: const (44, 180),
      PoseLandmarkType.rightAnkle: const (56, 180),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.detail, contains('Hạ vai'));
    expect(advice.corrections.single.joint, PoseLandmarkType.leftShoulder);
    expect(advice.corrections.single.delta.dy, greaterThan(0));
  });

  test('guides a relaxed standing pose to place one hand on the hip', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 40),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (44, 140),
      PoseLandmarkType.rightKnee: const (56, 140),
      PoseLandmarkType.leftAnkle: const (44, 180),
      PoseLandmarkType.rightAnkle: const (56, 180),
      PoseLandmarkType.leftElbow: const (38, 70),
      PoseLandmarkType.rightElbow: const (62, 70),
      PoseLandmarkType.leftWrist: const (25, 145),
      PoseLandmarkType.rightWrist: const (75, 145),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.title, 'Đưa tay trái lên hông');
    expect(advice.detail, contains('gập khuỷu tay nhẹ'));
    expect(advice.corrections.single.joint, PoseLandmarkType.leftWrist);
    expect(advice.corrections.single.delta.dy, lessThan(0));
  });

  test('does not show an arrow after the hand reaches the hip', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 40),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (44, 140),
      PoseLandmarkType.rightKnee: const (56, 140),
      PoseLandmarkType.leftAnkle: const (44, 180),
      PoseLandmarkType.rightAnkle: const (56, 180),
      PoseLandmarkType.leftElbow: const (35, 75),
      PoseLandmarkType.rightElbow: const (65, 75),
      PoseLandmarkType.leftWrist: const (45, 105),
      PoseLandmarkType.rightWrist: const (55, 105),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.title, 'Tư thế sẵn sàng');
    expect(advice.corrections, isEmpty);
  });

  test('does not suggest a standing pose when the legs are out of frame', () {
    final advice = SpontaneousPoseService.evaluate(
      _pose({
        PoseLandmarkType.leftShoulder: const (40, 40),
        PoseLandmarkType.rightShoulder: const (60, 40),
        PoseLandmarkType.leftHip: const (44, 100),
        PoseLandmarkType.rightHip: const (56, 100),
        PoseLandmarkType.leftElbow: const (38, 70),
        PoseLandmarkType.rightElbow: const (62, 70),
        PoseLandmarkType.leftWrist: const (25, 145),
        PoseLandmarkType.rightWrist: const (75, 145),
      }),
    );

    expect(advice.title, 'Đưa cả người vào khung');
    expect(advice.corrections, isEmpty);
  });

  test('recognizes a seated pose with bent knees', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 40),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (70, 125),
      PoseLandmarkType.rightKnee: const (30, 125),
      PoseLandmarkType.leftAnkle: const (70, 170),
      PoseLandmarkType.rightAnkle: const (30, 170),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.title, 'Nhận diện dáng ngồi');
    expect(advice.detail, contains('ngồi'));
    expect(advice.category, SpontaneousPoseCategory.sitting);
  });

  test('does not classify an upright standing pose as sitting', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 40),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (44, 145),
      PoseLandmarkType.rightKnee: const (56, 145),
      PoseLandmarkType.leftAnkle: const (44, 185),
      PoseLandmarkType.rightAnkle: const (56, 185),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.category, SpontaneousPoseCategory.standing);
    expect(advice.title, isNot('Nhận diện dáng ngồi'));
  });

  test('does not classify a bent standing lunge as sitting', () {
    final pose = _pose({
      PoseLandmarkType.leftShoulder: const (40, 40),
      PoseLandmarkType.rightShoulder: const (60, 40),
      PoseLandmarkType.leftHip: const (44, 100),
      PoseLandmarkType.rightHip: const (56, 100),
      PoseLandmarkType.leftKnee: const (30, 145),
      PoseLandmarkType.rightKnee: const (70, 145),
      PoseLandmarkType.leftAnkle: const (25, 185),
      PoseLandmarkType.rightAnkle: const (75, 185),
    });

    final advice = SpontaneousPoseService.evaluate(pose);

    expect(advice.category, SpontaneousPoseCategory.standing);
    expect(advice.title, isNot('Nhận diện dáng ngồi'));
  });
}

Pose _pose(Map<PoseLandmarkType, (double, double)> points) {
  return Pose(
    landmarks: {
      for (final entry in points.entries)
        entry.key: PoseLandmark(
          type: entry.key,
          x: entry.value.$1,
          y: entry.value.$2,
          z: 0,
          likelihood: 0.9,
        ),
    },
  );
}
