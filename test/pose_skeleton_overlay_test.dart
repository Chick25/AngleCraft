import 'package:angle_craft/widgets/pose_skeleton_overlay.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

void main() {
  test('projects landmarks through the preview center crop', () {
    final leftVisibleEdge = PoseSkeletonOverlay.projectPoint(
      point: const Offset(25, 50),
      imageSize: const Size(100, 100),
      previewAspectRatio: 2,
      canvasSize: const Size(200, 200),
      rotation: InputImageRotation.rotation0deg,
      lensDirection: CameraLensDirection.back,
      isIOS: false,
    );
    final center = PoseSkeletonOverlay.projectPoint(
      point: const Offset(50, 50),
      imageSize: const Size(100, 100),
      previewAspectRatio: 2,
      canvasSize: const Size(200, 200),
      rotation: InputImageRotation.rotation0deg,
      lensDirection: CameraLensDirection.back,
      isIOS: false,
    );

    expect(leftVisibleEdge.dx, 0);
    expect(center, const Offset(100, 100));
  });

  test('mirrors front-camera landmarks and accounts for image rotation', () {
    final mirrored = PoseSkeletonOverlay.projectPoint(
      point: const Offset(25, 50),
      imageSize: const Size(100, 100),
      previewAspectRatio: 1,
      canvasSize: const Size(200, 200),
      rotation: InputImageRotation.rotation0deg,
      lensDirection: CameraLensDirection.front,
      isIOS: false,
    );
    final rotated = PoseSkeletonOverlay.projectPoint(
      point: const Offset(100, 50),
      imageSize: const Size(100, 200),
      previewAspectRatio: 1,
      canvasSize: const Size(300, 300),
      rotation: InputImageRotation.rotation90deg,
      lensDirection: CameraLensDirection.back,
      isIOS: false,
    );

    expect(mirrored.dx, 150);
    expect(rotated, const Offset(150, 150));
  });
}
