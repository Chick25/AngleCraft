import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../app_theme.dart';
import '../data/sample_poses.dart';
import '../models/saved_angle.dart';
import '../widgets/ghost_overlay.dart';
import '../widgets/grid_alignment_guide.dart';
import '../widgets/level_indicator.dart';
import '../widgets/pose_skeleton_overlay.dart';
import '../widgets/save_angle_name_dialog.dart';
import 'angle_vault_screen.dart';
import 'gallery_screen.dart';
import 'pose_catalog_screen.dart';
import '../widgets/smart_grid.dart';
import '../widgets/smart_grid_painter.dart';
import '../models/pose_item.dart';
import '../services/camera_service.dart';
import '../services/backlight_warning_service.dart';
import '../services/grid_composition_service.dart';
import '../services/pose_detection_service.dart';
import '../services/pose_matching_service.dart';
import '../services/sensor_service.dart';
import '../services/spontaneous_pose_service.dart';
import '../services/storage_service.dart';
import 'settings_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  static const _poseFrameInterval = Duration(milliseconds: 360);
  static const _spontaneousPoseFrameInterval = Duration(milliseconds: 1000);
  static const _backlightOnlyFrameInterval = Duration(milliseconds: 1400);

  final CameraService _cameraService = CameraService();
  final PoseDetectionService _poseDetectionService = PoseDetectionService();
  final SensorService _sensorService = SensorService();
  FlashMode _flashMode = FlashMode.off;
  String _photoAspect = '4:3';
  int _timerSeconds = 0;
  int _timerRemaining = 0;
  final ValueNotifier<({double roll, double pitch})?> _levelReading =
      ValueNotifier(null);
  String? _sensorError;
  // Khởi tạo các trạng thái hiển thị
  double _ghostOpacity = 0.4;
  double _gridOpacity = 0.72;
  bool _isGridVisible = true;
  GridType _gridType = GridType.thirds;
  String? _selectedPosePath;
  PoseItem? _selectedCatalogPose;
  PoseItem? _selectedUploadedPose;
  String? _uploadedPoseError;
  final ValueNotifier<GhostTransform> _ghostTransform = ValueNotifier(
    const GhostTransform(),
  );
  bool _isPickingPose = false;
  int _ghostRevision = 0;

  bool _isInitialized = false;
  bool _isCapturing = false;
  bool _isCaptureInProgress = false;
  String? _cameraError;
  final GlobalKey _cameraPreviewKey = GlobalKey();
  double _minZoomLevel = 1;
  double _maxZoomLevel = 1;
  double _zoomLevel = 1;
  double _appliedZoomLevel = 1;
  int _zoomRequestId = 0;
  Timer? _zoomDebounce;
  double _minExposureOffset = 0;
  double _maxExposureOffset = 0;
  double _exposureOffset = 0;
  double _appliedExposureOffset = 0;
  String? _exposureError;
  int _exposureRequestId = 0;
  Timer? _exposureDebounce;
  ({double value, int requestId})? _pendingExposureRequest;
  bool _isApplyingExposureRequest = false;
  Offset? _focusPoint;
  bool _isExposureControlVisible = false;
  bool _isFocusIndicatorVisible = false;
  Timer? _focusIndicatorTimer;
  Timer? _poseSuccessTimer;
  Timer? _backlightWarningTimer;
  Timer? _captureNotificationTimer;
  OverlayEntry? _captureNotificationEntry;
  double _pinchStartZoom = 1;
  bool _isCameraPinchZoomEnabled = false;
  bool _isZoomControlVisible = false;
  bool _isPoseAssistEnabled = false;
  bool _isSpontaneousPoseAssistEnabled = false;
  bool _isGridCompositionAssistEnabled = false;
  bool _areCameraSlidersSuspended = false;
  Future<void>? _poseStreamStart;
  Future<void>? _poseStreamStop;
  DateTime? _lastPoseFrameStartedAt;
  bool _isPoseFrameProcessing = false;
  final PoseMatchStreak _poseMatchStreak = PoseMatchStreak();
  int _poseSessionRevision = 0;
  DetectedPoseFrame? _detectedPoseFrame;
  int _detectedPoseCount = 0;
  PoseMatchResult? _poseMatchResult;
  JointCorrection? _primaryPoseCorrection;
  PoseLandmarkType? _pendingPoseCorrectionJoint;
  String? _pendingPoseCorrectionDirection;
  int _pendingPoseCorrectionStreak = 0;
  final List<int> _recentPoseScores = [];
  String? _poseAssistError;
  SpontaneousPoseAdvice? _spontaneousPoseAdvice;
  SpontaneousPoseCategory _spontaneousPoseCategory =
      SpontaneousPoseCategory.unknown;
  int _spontaneousCategoryStreak = 0;
  String? _gridCompositionAdvice;
  PoseMatchDifficulty _poseDifficulty = PoseMatchDifficulty.medium;
  LevelDisplayMode _levelDisplayMode = LevelDisplayMode.auto;
  double? _targetTiltDegrees;
  bool _showPoseMatchedToast = false;
  bool _backlightWarningEnabled = false;
  DateTime? _backlightLastShownAt;
  BacklightSensitivity _backlightSensitivity = BacklightSensitivity.balanced;
  BacklightWarningResult? _backlightWarning;
  bool _showCaptureNotifications = true;

  bool get _hasActivePoseGuides =>
      _isPoseAssistEnabled ||
      _isSpontaneousPoseAssistEnabled ||
      _isGridCompositionAssistEnabled;

  PoseItem? get _selectedTargetPose =>
      _selectedCatalogPose ?? _selectedUploadedPose;

  bool get _shouldAnalyzeCameraFrames =>
      _hasActivePoseGuides ||
      (_backlightWarningEnabled &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android);

  double get _selectedPhotoAspectRatio => switch (_photoAspect) {
    '1:1' => 1,
    '16:9' => 16 / 9,
    _ => 4 / 3,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _loadCameraSettings();
    _startListeningToLevel();
  }

  void _startListeningToLevel() {
    _sensorService.startListening(
      (roll, pitch) {
        _levelReading.value = (roll: roll, pitch: pitch);
        if (_sensorError != null && mounted) {
          setState(() => _sensorError = null);
        }
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _sensorError = 'Không thể đọc cảm biến';
          _levelReading.value = null;
        });
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startListeningToLevel();
      unawaited(_syncCameraAnalysisStream());
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _sensorService.stopListening();
      if (mounted) {
        setState(() => _resetPoseMatchSession());
      }
      final controller = _cameraService.controller;
      if (controller != null) {
        unawaited(
          _stopImageStream(controller).catchError((
            Object error,
            StackTrace stackTrace,
          ) {
            debugPrint(
              'Không thể dừng luồng camera khi app chuyển nền: $error',
            );
          }),
        );
      }
    }
  }

  void _resetPoseMatchSession({bool clearFrame = true}) {
    _poseSessionRevision++;
    _poseSuccessTimer?.cancel();
    _showPoseMatchedToast = false;
    _poseMatchStreak.reset();
    _poseMatchResult = null;
    _detectedPoseCount = 0;
    _primaryPoseCorrection = null;
    _pendingPoseCorrectionJoint = null;
    _pendingPoseCorrectionDirection = null;
    _pendingPoseCorrectionStreak = 0;
    _recentPoseScores.clear();
    if (clearFrame) _detectedPoseFrame = null;
  }

  PoseMatchResult? _smoothPoseScore(PoseMatchResult? result) {
    if (result == null || !result.isSupported || result.score == 0) {
      _recentPoseScores.clear();
      return result;
    }

    _recentPoseScores.add(result.score);
    if (_recentPoseScores.length > 3) _recentPoseScores.removeAt(0);
    final smoothedScore =
        (_recentPoseScores.reduce((first, second) => first + second) /
                _recentPoseScores.length)
            .round();
    return result.withScore(smoothedScore);
  }

  void _updatePrimaryPoseCorrection(PoseMatchResult? result) {
    if (result == null || result.isMatched || result.corrections.isEmpty) {
      _primaryPoseCorrection = null;
      _pendingPoseCorrectionJoint = null;
      _pendingPoseCorrectionDirection = null;
      _pendingPoseCorrectionStreak = 0;
      return;
    }

    final currentJoint = _primaryPoseCorrection?.joint;
    if (currentJoint != null) {
      for (final correction in result.corrections) {
        if (correction.joint == currentJoint) {
          final direction = _poseCorrectionDirection(
            _correctionDeltaOnPreview(correction, _detectedPoseFrame),
          );
          if (direction ==
              _poseCorrectionDirection(
                _correctionDeltaOnPreview(
                  _primaryPoseCorrection!,
                  _detectedPoseFrame,
                ),
              )) {
            _primaryPoseCorrection = correction;
            _pendingPoseCorrectionJoint = null;
            _pendingPoseCorrectionDirection = null;
            _pendingPoseCorrectionStreak = 0;
            return;
          }
          _updateCorrectionCandidate(correction, direction);
          if (_pendingPoseCorrectionStreak >= 2) {
            _primaryPoseCorrection = correction;
            _pendingPoseCorrectionJoint = null;
            _pendingPoseCorrectionDirection = null;
            _pendingPoseCorrectionStreak = 0;
          } else {
            _primaryPoseCorrection = null;
          }
          return;
        }
      }
    }

    final candidate = result.corrections.first;
    _updateCorrectionCandidate(
      candidate,
      _poseCorrectionDirection(
        _correctionDeltaOnPreview(candidate, _detectedPoseFrame),
      ),
    );
    _primaryPoseCorrection = _pendingPoseCorrectionStreak >= 2
        ? candidate
        : null;
  }

  void _updateCorrectionCandidate(
    JointCorrection correction,
    String direction,
  ) {
    if (_pendingPoseCorrectionJoint == correction.joint &&
        _pendingPoseCorrectionDirection == direction) {
      _pendingPoseCorrectionStreak++;
    } else {
      _pendingPoseCorrectionJoint = correction.joint;
      _pendingPoseCorrectionDirection = direction;
      _pendingPoseCorrectionStreak = 1;
    }
  }

  String _poseCorrectionDirection(Offset delta) {
    if (delta.dy.abs() > delta.dx.abs() * 1.2) {
      return delta.dy < 0 ? 'up' : 'down';
    }
    if (delta.dx.abs() > delta.dy.abs() * 1.2) {
      return delta.dx < 0 ? 'left' : 'right';
    }
    return 'diagonal:${delta.dx.sign}:${delta.dy.sign}';
  }

  Offset _correctionDeltaOnPreview(
    JointCorrection correction,
    DetectedPoseFrame? frame,
  ) {
    if (frame == null) return correction.delta;
    final horizontalDirection = switch (frame.rotation) {
      InputImageRotation.rotation270deg => -1.0,
      InputImageRotation.rotation0deg || InputImageRotation.rotation180deg =>
        frame.lensDirection == CameraLensDirection.front ? -1.0 : 1.0,
      InputImageRotation.rotation90deg => 1.0,
    };
    return Offset(
      correction.delta.dx * horizontalDirection,
      correction.delta.dy,
    );
  }

  String _poseCorrectionInstruction(
    JointCorrection correction,
    DetectedPoseFrame? frame,
  ) {
    final delta = _correctionDeltaOnPreview(correction, frame);
    final joint = correction.label.toLowerCase();
    if (delta.dy.abs() > delta.dx.abs() * 1.2) {
      return delta.dy < 0 ? 'Đưa $joint lên.' : 'Hạ $joint xuống.';
    }
    if (delta.dx.abs() > delta.dy.abs() * 1.2) {
      return delta.dx < 0
          ? 'Di chuyển $joint sang trái.'
          : 'Di chuyển $joint sang phải.';
    }
    return 'Điều chỉnh nhẹ $joint theo mũi tên.';
  }

  static Offset _mapPreviewPointToSensor(
    Offset point, {
    required double viewportAspectRatio,
    required double sensorAspectRatio,
  }) {
    if (viewportAspectRatio > sensorAspectRatio) {
      final visibleHeight = sensorAspectRatio / viewportAspectRatio;
      return Offset(
        point.dx,
        ((point.dy - (1 - visibleHeight) / 2) / visibleHeight)
            .clamp(0.0, 1.0)
            .toDouble(),
      );
    }

    final visibleWidth = viewportAspectRatio / sensorAspectRatio;
    return Offset(
      ((point.dx - (1 - visibleWidth) / 2) / visibleWidth)
          .clamp(0.0, 1.0)
          .toDouble(),
      point.dy,
    );
  }

  Future<void> _loadCameraSettings() async {
    try {
      final difficultyName = StorageService.getSetting<String>(
        'poseDifficulty',
      );
      final levelModeName = StorageService.getSetting<String>('levelMode');
      final sensitivityName = StorageService.getSetting<String>(
        'backlightSensitivity',
      );
      final difficulty = PoseMatchDifficulty.values.firstWhere(
        (value) => value.name == difficultyName,
        orElse: () => PoseMatchDifficulty.medium,
      );
      final levelMode = LevelDisplayMode.values.firstWhere(
        (value) => value.name == levelModeName,
        orElse: () => LevelDisplayMode.auto,
      );
      final sensitivity = BacklightSensitivity.values.firstWhere(
        (value) => value.name == sensitivityName,
        orElse: () => BacklightSensitivity.balanced,
      );
      final warningEnabled =
          StorageService.getSetting<bool>('backlightWarningEnabled') ?? false;
      final showCaptureNotifications =
          StorageService.getSetting<bool>('showCaptureNotifications') ?? true;
      if (!mounted) return;
      setState(() {
        _poseDifficulty = difficulty;
        _levelDisplayMode = levelMode;
        _backlightSensitivity = sensitivity;
        _backlightWarningEnabled = warningEnabled;
        _showCaptureNotifications = showCaptureNotifications;
        _resetPoseMatchSession();
      });
      if (!showCaptureNotifications) _dismissCaptureNotification();
      await _syncCameraAnalysisStream();
    } catch (error) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể tải cài đặt camera: $error')),
        );
      });
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    if (!mounted) return;
    await _loadCameraSettings();
    await _syncCameraAnalysisStream();
  }

  Future<void> _syncCameraAnalysisStream() async {
    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (_shouldAnalyzeCameraFrames) {
      try {
        await _ensurePoseStream(controller);
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể bật phân tích camera: $error')),
        );
      }
    } else {
      await _stopImageStream(controller);
    }
  }

  void _updateBacklightWarning(BacklightWarningResult? result) {
    final shouldShow =
        result != null &&
        _backlightWarningEnabled &&
        _exposureOffset.abs() < 0.05;
    if (!shouldShow) {
      _backlightLastShownAt = null;
      _backlightWarningTimer?.cancel();
      if (_backlightWarning != null && mounted) {
        setState(() => _backlightWarning = null);
      }
      return;
    }
    final now = DateTime.now();
    final lastShownAt = _backlightLastShownAt;
    if (lastShownAt != null &&
        now.difference(lastShownAt) < const Duration(seconds: 5)) {
      return;
    }
    _backlightLastShownAt = now;
    setState(() => _backlightWarning = result);
    _backlightWarningTimer?.cancel();
    _backlightWarningTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _backlightWarning = null);
    });
  }

  Future<void> _disableBacklightWarning() async {
    _backlightWarningTimer?.cancel();
    setState(() {
      _backlightWarningEnabled = false;
      _backlightWarning = null;
      _backlightLastShownAt = null;
    });
    Object? saveError;
    try {
      await StorageService.setSetting('backlightWarningEnabled', false);
    } catch (error) {
      saveError = error;
    }
    await _syncCameraAnalysisStream();
    if (saveError != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tắt cảnh báo ngược sáng: $saveError'),
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _zoomDebounce?.cancel();
    _exposureDebounce?.cancel();
    _focusIndicatorTimer?.cancel();
    _poseSuccessTimer?.cancel();
    _backlightWarningTimer?.cancel();
    _dismissCaptureNotification();
    unawaited(
      _releaseCameraResources().catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint('Không thể giải phóng camera: $error');
      }),
    );
    _sensorService.stopListening();
    _levelReading.dispose();
    _ghostTransform.dispose();
    super.dispose();
  }

  Future<void> _releaseCameraResources() async {
    final controller = _cameraService.controller;
    try {
      if (controller != null) await _stopImageStream(controller);
    } finally {
      try {
        await _poseDetectionService.close();
      } finally {
        await _cameraService.dispose();
      }
    }
  }

  Future<void> _initCamera() async {
    try {
      await _cameraService.initializeCamera();
      final controller = _cameraService.controller!;
      final minimumZoom = await controller.getMinZoomLevel();
      final maximumZoom = await controller.getMaxZoomLevel();
      var minimumExposure = 0.0;
      var maximumExposure = 0.0;
      String? exposureError;
      try {
        final supportedMinimum = await controller.getMinExposureOffset();
        final supportedMaximum = await controller.getMaxExposureOffset();
        if (supportedMinimum > supportedMaximum) {
          throw StateError('Camera trả về dải phơi sáng không hợp lệ.');
        }
        minimumExposure = supportedMinimum;
        maximumExposure = supportedMaximum;
        if (minimumExposure == maximumExposure) {
          exposureError = 'Camera không hỗ trợ điều chỉnh phơi sáng.';
        }
      } catch (error) {
        exposureError = 'Không thể đọc dải phơi sáng: $error';
      }
      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _minZoomLevel = minimumZoom;
        _maxZoomLevel = maximumZoom;
        _zoomLevel = minimumZoom;
        _appliedZoomLevel = minimumZoom;
        _minExposureOffset = minimumExposure;
        _maxExposureOffset = maximumExposure;
        _exposureOffset = 0.clamp(minimumExposure, maximumExposure).toDouble();
        _appliedExposureOffset = _exposureOffset;
        _exposureError = exposureError;
      });
      await _syncCameraAnalysisStream();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _cameraError = 'Không thể khởi tạo camera: $error';
      });
    }
  }

  String _gridLabel(GridType type) {
    switch (type) {
      case GridType.thirds:
        return 'Quy tắc 1/3';
      case GridType.goldenRatio:
        return 'Tỷ lệ vàng';
      case GridType.goldenTriangle:
        return 'Tam giác vàng';
      case GridType.diagonal:
        return 'Đường chéo';
    }
  }

  String get _flashLabel => switch (_flashMode) {
    FlashMode.off => 'Tắt',
    FlashMode.auto => 'Tự động',
    FlashMode.always => 'Luôn bật khi chụp',
    FlashMode.torch => 'Đèn pin liên tục',
  };

  IconData get _flashIcon => switch (_flashMode) {
    FlashMode.off => Icons.flash_off,
    FlashMode.auto => Icons.flash_auto,
    FlashMode.always => Icons.flash_on,
    FlashMode.torch => Icons.light_mode,
  };

  Widget _cameraSetupButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFF343943)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _cycleFlash(StateSetter setSheetState) async {
    final modes = <FlashMode>[
      FlashMode.off,
      FlashMode.auto,
      FlashMode.always,
      FlashMode.torch,
    ];
    final nextIndex = (modes.indexOf(_flashMode) + 1) % modes.length;
    final nextMode = modes[nextIndex];
    try {
      await _cameraService.setFlashMode(nextMode);
      if (!mounted) return;
      setState(() => _flashMode = nextMode);
      setSheetState(() {});
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể đổi đèn flash: $error')),
      );
    }
  }

  Future<void> _showGridSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF202020),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Thiết lập Shot',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _cameraSetupButton(
                        icon: _flashIcon,
                        label: _flashLabel,
                        onPressed: () => _cycleFlash(setSheetState),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tỷ lệ khung hình',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 8),
                Row(
                  children: ['4:3', '1:1', '16:9'].map((aspect) {
                    final selected = _photoAspect == aspect;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(aspect),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: AppTheme.accent,
                          labelStyle: TextStyle(
                            color: selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) {
                            setState(() => _photoAspect = aspect);
                            setSheetState(() {});
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Đếm ngược',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [0, 3, 10].map((seconds) {
                    final selected = _timerSeconds == seconds;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(seconds == 0 ? 'Tắt' : '${seconds}s'),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: AppTheme.accent,
                          labelStyle: TextStyle(
                            color: selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) {
                            setState(() => _timerSeconds = seconds);
                            setSheetState(() {});
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Độ mờ lớp phủ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.grid_on, color: Colors.white70),
                    Expanded(
                      child: Slider(
                        value: _gridOpacity,
                        min: 0,
                        max: 1,
                        divisions: 20,
                        label: '${(_gridOpacity * 100).round()}%',
                        activeColor: Colors.yellowAccent,
                        onChanged: (value) {
                          setState(() => _gridOpacity = value);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '${(_gridOpacity * 100).round()}%',
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Độ mờ ảnh mẫu',
                  style: TextStyle(color: Colors.white),
                ),
                Row(
                  children: [
                    const Icon(Icons.image_outlined, color: Colors.white70),
                    Expanded(
                      child: Slider(
                        value: _ghostOpacity,
                        min: 0,
                        max: 1,
                        divisions: 20,
                        label: '${(_ghostOpacity * 100).round()}%',
                        activeColor: Colors.yellowAccent,
                        onChanged: (value) {
                          setState(() => _ghostOpacity = value);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '${(_ghostOpacity * 100).round()}%',
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickGhostImage() async {
    if (_isPickingPose) return;

    final messenger = ScaffoldMessenger.of(context);
    if (_hasActivePoseGuides) await _stopAllPoseGuides();
    if (!mounted) return;
    setState(() {
      _isPickingPose = true;
      _areCameraSlidersSuspended = true;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (!mounted || image == null) return;
      setState(() {
        _selectedPosePath = image.path;
        _selectedCatalogPose = null;
        _selectedUploadedPose = null;
        _uploadedPoseError = null;
        _ghostTransform.value = const GhostTransform();
        _ghostRevision++;
      });
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        const message =
            'AI phân tích ảnh mẫu hiện chỉ hỗ trợ Android. '
            'Ảnh vẫn dùng được để căn thủ công.';
        setState(() => _uploadedPoseError = message);
        messenger.showSnackBar(SnackBar(content: Text(message)));
        return;
      }

      try {
        final detectedPose = await _poseDetectionService.detectPoseInFile(
          image.path,
        );
        final landmarks = detectedPose == null
            ? null
            : PoseMatchingService.customLandmarksFromPose(detectedPose);
        if (!mounted) return;
        if (landmarks == null) {
          const message =
              'Không tìm thấy đủ khớp cơ thể trong ảnh mẫu. '
              'Ảnh vẫn dùng được để căn thủ công.';
          setState(() => _uploadedPoseError = message);
          messenger.showSnackBar(SnackBar(content: Text(message)));
          return;
        }
        setState(() {
          _selectedUploadedPose = PoseItem(
            id: 'uploaded-${DateTime.now().microsecondsSinceEpoch}',
            title: 'Dáng từ ảnh mẫu',
            description: 'Dáng được nhận diện từ ảnh đã chọn.',
            category: PoseCategory.travel,
            style: PoseStyle.standing,
            customLandmarks: landmarks,
          );
        });
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Đã phân tích dáng ảnh mẫu. Bật hướng dẫn AI để căn theo dáng.',
            ),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        final message =
            'Không thể phân tích dáng trong ảnh mẫu: $error. '
            'Ảnh vẫn dùng được để căn thủ công.';
        setState(() => _uploadedPoseError = message);
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Không thể chọn ảnh mẫu: $error')),
      );
    } finally {
      if (mounted) {
        await WidgetsBinding.instance.endOfFrame;
        setState(() {
          _isPickingPose = false;
          _areCameraSlidersSuspended = false;
        });
      }
    }
  }

  void _resetGhostTransform() {
    setState(() {
      _ghostTransform.value = const GhostTransform();
      _ghostRevision++;
    });
  }

  void _setGhostScale(double scale) {
    _ghostTransform.value = GhostTransform(
      offsetX: _ghostTransform.value.offsetX,
      offsetY: _ghostTransform.value.offsetY,
      scale: scale,
      rotation: _ghostTransform.value.rotation,
    );
  }

  void _removeGhostImage() {
    if (_hasActivePoseGuides) unawaited(_stopAllPoseGuides());
    setState(() {
      _selectedPosePath = null;
      _selectedCatalogPose = null;
      _selectedUploadedPose = null;
      _uploadedPoseError = null;
      _ghostTransform.value = const GhostTransform();
    });
  }

  Future<T?> _withCameraSlidersSuspended<T>(
    Future<T?> Function() action,
  ) async {
    setState(() => _areCameraSlidersSuspended = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return null;
    try {
      return await action();
    } finally {
      if (mounted) {
        setState(() => _areCameraSlidersSuspended = false);
      }
    }
  }

  Future<void> _selectCatalogPose() async {
    if (_hasActivePoseGuides) await _stopAllPoseGuides();
    if (!mounted) return;
    final pose = await _withCameraSlidersSuspended(
      () => Navigator.of(context).push<PoseItem>(
        MaterialPageRoute(builder: (_) => const PoseCatalogScreen()),
      ),
    );
    if (!mounted || pose == null) return;
    setState(() {
      _selectedCatalogPose = pose;
      _selectedPosePath = null;
      _selectedUploadedPose = null;
      _uploadedPoseError = null;
      _ghostTransform.value = const GhostTransform();
      _ghostRevision++;
      _resetPoseMatchSession();
      _targetTiltDegrees = pose.recommendedTiltDegrees;
      _poseMatchResult =
          pose.style == PoseStyle.standing || pose.style == PoseStyle.handOnHip
          ? null
          : PoseMatchingService.evaluate(null, pose);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã chọn mẫu “${pose.title}”. Nhấn nút căn dáng AI để bắt đầu so khớp.',
        ),
      ),
    );
  }

  Future<void> _openAngleVault() async {
    if (_hasActivePoseGuides) await _stopAllPoseGuides();
    if (!mounted) return;
    final angle = await _withCameraSlidersSuspended(
      () => Navigator.of(context).push<SavedAngle>(
        MaterialPageRoute(builder: (_) => const AngleVaultScreen()),
      ),
    );
    if (!mounted || angle == null) return;

    PoseItem? pose;
    for (final item in [...samplePoses, ...StorageService.getCustomPoses()]) {
      if (item.id == angle.poseId) {
        pose = item;
        break;
      }
    }
    final gridType = GridType.values.firstWhere(
      (type) => type.name == angle.gridType,
      orElse: () => GridType.thirds,
    );
    setState(() {
      _selectedCatalogPose = pose;
      _selectedPosePath = pose == null ? angle.ghostImagePath : null;
      _selectedUploadedPose = null;
      _uploadedPoseError = null;
      _ghostTransform.value = angle.ghostTransform;
      _ghostOpacity = angle.ghostOpacity;
      _gridOpacity = angle.gridOpacity;
      _isGridVisible = angle.isGridVisible;
      _gridType = gridType;
      _ghostRevision++;
      _resetPoseMatchSession();
      _targetTiltDegrees =
          angle.targetTiltDegrees ?? pose?.recommendedTiltDegrees;
      _poseMatchResult = pose == null
          ? null
          : PoseMatchingService.evaluate(null, pose);
      _photoAspect = angle.cameraAspect;
      _flashMode = FlashMode.values.firstWhere(
        (mode) => mode.name == angle.flashMode,
        orElse: () => FlashMode.off,
      );
      _timerSeconds = angle.timerSeconds;
      _zoomLevel = angle.zoomLevel;
      _exposureOffset = angle.exposureOffset;
    });
    unawaited(_applyLoadedCameraRecipe());
  }

  Future<void> _applyLoadedCameraRecipe() async {
    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.setZoomLevel(
        _zoomLevel.clamp(_minZoomLevel, _maxZoomLevel).toDouble(),
      );
      await controller.setExposureOffset(
        _exposureOffset
            .clamp(_minExposureOffset, _maxExposureOffset)
            .toDouble(),
      );
      try {
        await controller.setFlashMode(_flashMode);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Không thể áp dụng chế độ flash đã lưu: $error'),
            ),
          );
        }
      }
      if (mounted) setState(() => _appliedZoomLevel = _zoomLevel);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Một số thiết lập góc chụp không áp dụng được: $error',
            ),
          ),
        );
      }
    }
  }

  SavedAngle _newAngleSnapshot() {
    final now = DateTime.now();
    final lens = _cameraService.controller?.description.lensDirection;
    return SavedAngle(
      id: now.microsecondsSinceEpoch.toString(),
      name: 'Góc chụp',
      createdAt: now,
      photoPath: '',
      ghostImagePath: _selectedPosePath,
      poseId: _selectedCatalogPose?.id,
      gridType: _gridType.name,
      isGridVisible: _isGridVisible,
      gridOpacity: _gridOpacity,
      ghostOpacity: _ghostOpacity,
      ghostTransform: _ghostTransform.value,
      targetTiltDegrees: _targetTiltDegrees ?? _levelReading.value?.roll ?? 0,
      zoomLevel: _zoomLevel,
      exposureOffset: _exposureOffset,
      cameraAspect: _photoAspect,
      flashMode: _flashMode.name,
      timerSeconds: _timerSeconds,
      lensDirection: lens?.name ?? 'back',
    );
  }

  Future<void> _saveCapturedAngle(String photoPath, SavedAngle snapshot) async {
    if (!mounted) return;
    final name = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => SaveAngleNameDialog(
        initialName:
            'Góc chụp ${snapshot.createdAt.day}/${snapshot.createdAt.month}',
      ),
    );
    if (!mounted || name == null) return;

    try {
      await StorageService.saveAngle(
        snapshot.copyWith(name: name, photoPath: photoPath),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu góc chụp vào Angle Vault.'),
          duration: Duration(seconds: 4),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể lưu góc chụp: $error')));
    }
  }

  void _showCaptureNotification(
    String message, {
    required String photoPath,
    required SavedAngle snapshot,
  }) {
    _dismissCaptureNotification();
    final entry = OverlayEntry(
      builder: (overlayContext) => Positioned.fill(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Material(
                  color: const Color(0xF0222222),
                  elevation: 16,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              color: Colors.greenAccent,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Đã chụp ảnh',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng thông báo',
                              visualDensity: VisualDensity.compact,
                              onPressed: _dismissCaptureNotification,
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white70,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            message,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: () {
                              _dismissCaptureNotification();
                              unawaited(
                                _saveCapturedAngle(photoPath, snapshot),
                              );
                            },
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: const Text('Lưu góc'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _captureNotificationEntry = entry;
    Overlay.of(context).insert(entry);
    _captureNotificationTimer = Timer(
      const Duration(seconds: 4),
      _dismissCaptureNotification,
    );
  }

  void _dismissCaptureNotification() {
    _captureNotificationTimer?.cancel();
    _captureNotificationTimer = null;
    final entry = _captureNotificationEntry;
    _captureNotificationEntry = null;
    if (entry == null) return;
    entry.remove();
    entry.dispose();
  }

  Future<void> _capturePhoto() async {
    if (_isCaptureInProgress) return;
    if (_timerSeconds > 0) {
      setState(() {
        _timerRemaining = _timerSeconds;
        _isCaptureInProgress = true;
      });
      for (var seconds = _timerSeconds; seconds > 0; seconds--) {
        if (!mounted) return;
        setState(() => _timerRemaining = seconds);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!mounted) return;
      setState(() => _timerRemaining = 0);
    }
    final snapshot = _newAngleSnapshot();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isCapturing = true;
      _isCaptureInProgress = true;
    });
    String? capturedPath;
    String? galleryWarning;
    String? flashWarning;
    Object? captureError;
    try {
      if (_shouldAnalyzeCameraFrames) await _pausePoseStreamForCapture();
      if (!mounted) return;
      try {
        await _cameraService.setFlashMode(_flashMode);
      } catch (error) {
        flashWarning = 'Không thể bật flash: $error';
      }
      await WidgetsBinding.instance.endOfFrame;
      final temporaryPath = await _cameraService.capturePicture();
      if (temporaryPath == null) {
        throw StateError('Camera chưa sẵn sàng.');
      }

      if (mounted) setState(() => _isCapturing = false);
      capturedPath = await _cameraService.saveCapturedPicture(temporaryPath);
    } on GalleryExportException catch (error) {
      capturedPath = error.localPath;
      galleryWarning = error.toString();
    } catch (error) {
      captureError = error;
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
    await _resumePoseStreamAfterCapture();
    if (mounted) setState(() => _isCaptureInProgress = false);

    if (!mounted) return;
    if (capturedPath == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            captureError == null
                ? 'Camera chưa sẵn sàng.'
                : captureError is StateError
                ? captureError.message.toString()
                : 'Chụp ảnh thất bại: $captureError',
          ),
        ),
      );
      return;
    }

    final captureMessages = [
      galleryWarning == null
          ? 'Ảnh đã lưu vào bộ sưu tập.'
          : 'Ảnh đã lưu trong ứng dụng. $galleryWarning',
      ?flashWarning,
    ];
    if (_showCaptureNotifications) {
      _showCaptureNotification(
        captureMessages.join(' '),
        photoPath: capturedPath,
        snapshot: snapshot,
      );
    } else {
      final warnings = [?galleryWarning, ?flashWarning];
      if (warnings.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(warnings.join(' '))));
      }
    }
  }

  Future<void> _openGallery() async {
    await _withCameraSlidersSuspended(
      () => Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => const GalleryScreen())),
    );
  }

  Future<void> _togglePoseAssist() async {
    if (_isPoseAssistEnabled) {
      await _stopPoseAssist();
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final targetPose = _selectedTargetPose;
    if (targetPose == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _uploadedPoseError ??
                'Hãy chọn một dáng trong thư viện hoặc ảnh mẫu có người.',
          ),
        ),
      );
      return;
    }
    if (!PoseMatchingService.supports(targetPose)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            PoseMatchingService.evaluate(null, targetPose).feedback,
          ),
        ),
      );
      return;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Hướng dẫn dáng bằng AI hiện hỗ trợ Android.'),
        ),
      );
      return;
    }

    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Camera chưa sẵn sàng.')),
      );
      return;
    }

    setState(() {
      _isPoseAssistEnabled = true;
      _poseAssistError = null;
      _lastPoseFrameStartedAt = null;
      _resetPoseMatchSession();
    });
    try {
      await _ensurePoseStream(controller);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPoseAssistEnabled = false;
        _poseAssistError = null;
      });
      if (!_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      messenger.showSnackBar(
        SnackBar(content: Text('Không thể bật nhận diện dáng: $error')),
      );
    }
  }

  Future<void> _toggleSpontaneousPoseAssist() async {
    if (_isSpontaneousPoseAssistEnabled) {
      final controller = _cameraService.controller;
      setState(() {
        _isSpontaneousPoseAssistEnabled = false;
        _spontaneousPoseAdvice = null;
        _spontaneousPoseCategory = SpontaneousPoseCategory.unknown;
        _spontaneousCategoryStreak = 0;
        if (!_isPoseAssistEnabled && !_isGridCompositionAssistEnabled) {
          _lastPoseFrameStartedAt = null;
          _detectedPoseFrame = null;
        }
      });
      if (controller != null && !_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      return;
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gợi ý chụp ngẫu hứng hiện chỉ hỗ trợ Android.'),
        ),
      );
      return;
    }

    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Camera chưa sẵn sàng.')));
      return;
    }

    setState(() {
      _isSpontaneousPoseAssistEnabled = true;
      _lastPoseFrameStartedAt = null;
      _detectedPoseFrame = null;
      _spontaneousPoseAdvice = const SpontaneousPoseAdvice(
        title: 'Đang tìm người',
        detail: 'Hãy đưa người và hai vai vào khung rõ hơn.',
      );
      _spontaneousPoseCategory = SpontaneousPoseCategory.unknown;
      _spontaneousCategoryStreak = 0;
    });
    try {
      await _ensurePoseStream(controller);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSpontaneousPoseAssistEnabled = false;
        _spontaneousPoseAdvice = null;
      });
      if (!_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể bật gợi ý ngẫu hứng: $error')),
      );
    }
  }

  Future<void> _toggleGridCompositionAssist() async {
    if (_isGridCompositionAssistEnabled) {
      final controller = _cameraService.controller;
      setState(() {
        _isGridCompositionAssistEnabled = false;
        _gridCompositionAdvice = null;
      });
      if (controller != null && !_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    if (!_isGridVisible) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hãy bật lưới trước khi bật gợi ý AI.')),
      );
      return;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Gợi ý bố cục bằng AI hiện hỗ trợ Android.'),
        ),
      );
      return;
    }

    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Camera chưa sẵn sàng.')),
      );
      return;
    }

    setState(() {
      _isGridCompositionAssistEnabled = true;
      _lastPoseFrameStartedAt = null;
      _detectedPoseFrame = null;
      _gridCompositionAdvice = null;
    });
    try {
      await _ensurePoseStream(controller);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isGridCompositionAssistEnabled = false;
        _gridCompositionAdvice = null;
      });
      if (!_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      messenger.showSnackBar(
        SnackBar(content: Text('Không thể bật gợi ý bố cục: $error')),
      );
    }
  }

  Future<void> _ensurePoseStream(CameraController controller) async {
    final pendingStop = _poseStreamStop;
    if (pendingStop != null) await pendingStop;
    if (controller.value.isStreamingImages) return;
    final pendingStart = _poseStreamStart;
    if (pendingStart != null) {
      await pendingStart;
      return;
    }

    final start = controller.startImageStream((image) {
      _processPoseFrame(image, controller);
    });
    _poseStreamStart = start;
    try {
      await start;
    } finally {
      if (identical(_poseStreamStart, start)) _poseStreamStart = null;
    }
    if (!_shouldAnalyzeCameraFrames) await _stopImageStream(controller);
  }

  Future<void> _toggleGridVisibility() async {
    final hidingGrid = _isGridVisible;
    setState(() {
      _isGridVisible = !hidingGrid;
      if (hidingGrid && _isGridCompositionAssistEnabled) {
        _isGridCompositionAssistEnabled = false;
        _gridCompositionAdvice = null;
      }
    });
    if (hidingGrid && !_shouldAnalyzeCameraFrames) {
      _lastPoseFrameStartedAt = null;
      final controller = _cameraService.controller;
      if (controller != null) await _stopImageStream(controller);
    }
  }

  void _scheduleZoom(double value) {
    _zoomRequestId++;
    setState(() => _zoomLevel = value);
    _zoomDebounce?.cancel();
    _zoomDebounce = Timer(
      const Duration(milliseconds: 100),
      () => _applyZoom(value),
    );
  }

  void _startCameraZoomGesture(ScaleStartDetails details) {
    _pinchStartZoom = _zoomLevel;
  }

  void _updateCameraZoomGesture(ScaleUpdateDetails details) {
    if (details.pointerCount < 2) return;
    final zoom = (_pinchStartZoom * details.scale)
        .clamp(_minZoomLevel, _maxZoomLevel)
        .toDouble();
    _scheduleZoom(zoom);
  }

  Future<void> _applyZoom(double value) async {
    _zoomDebounce?.cancel();
    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) return;
    final requestId = ++_zoomRequestId;
    try {
      await controller.setZoomLevel(value);
      if (!mounted || requestId != _zoomRequestId) return;
      setState(() {
        _zoomLevel = value;
        _appliedZoomLevel = value;
      });
    } catch (error) {
      if (!mounted || requestId != _zoomRequestId) return;
      setState(() => _zoomLevel = _appliedZoomLevel);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể thay đổi mức zoom: $error')),
      );
    }
  }

  Future<void> _focusAt(Offset localPosition) async {
    final renderObject = _cameraPreviewKey.currentContext?.findRenderObject();
    final controller = _cameraService.controller;
    if (renderObject is! RenderBox ||
        controller == null ||
        !controller.value.isInitialized ||
        renderObject.size.isEmpty) {
      return;
    }

    final displayPoint = Offset(
      (localPosition.dx / renderObject.size.width).clamp(0.0, 1.0).toDouble(),
      (localPosition.dy / renderObject.size.height).clamp(0.0, 1.0).toDouble(),
    );
    final isLandscape = renderObject.size.width > renderObject.size.height;
    final cameraAspectRatio = isLandscape
        ? controller.value.aspectRatio
        : 1 / controller.value.aspectRatio;
    final viewportAspectRatio = isLandscape
        ? _selectedPhotoAspectRatio
        : 1 / _selectedPhotoAspectRatio;
    final sensorPoint = _mapPreviewPointToSensor(
      displayPoint,
      viewportAspectRatio: viewportAspectRatio,
      sensorAspectRatio: cameraAspectRatio,
    );
    final cameraPoint =
        controller.description.lensDirection == CameraLensDirection.front
        ? Offset(1 - sensorPoint.dx, sensorPoint.dy)
        : sensorPoint;
    _focusIndicatorTimer?.cancel();
    setState(() {
      _focusPoint = displayPoint;
      _isFocusIndicatorVisible = true;
    });
    _focusIndicatorTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isFocusIndicatorVisible = false);
    });

    final errors = <String>[];
    try {
      await controller.setFocusPoint(cameraPoint);
    } catch (error) {
      errors.add('lấy nét: $error');
    }
    try {
      await controller.setExposurePoint(cameraPoint);
    } catch (error) {
      errors.add('đo sáng: $error');
    }
    if (errors.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể ${errors.join(' hoặc ')} tại điểm chạm.'),
        ),
      );
    }
  }

  void _toggleExposureControl() {
    setState(() => _isExposureControlVisible = !_isExposureControlVisible);
  }

  void _scheduleExposureOffset(double value) {
    final boundedValue = value
        .clamp(_minExposureOffset, _maxExposureOffset)
        .toDouble();
    _exposureRequestId++;
    setState(() {
      _exposureOffset = boundedValue;
      if (boundedValue.abs() >= 0.05) _backlightWarning = null;
    });
    _exposureDebounce?.cancel();
    final requestId = _exposureRequestId;
    _exposureDebounce = Timer(
      const Duration(milliseconds: 50),
      () => _queueExposureOffset(boundedValue, requestId),
    );
  }

  void _applyExposureOffset(double value) {
    _exposureDebounce?.cancel();
    _queueExposureOffset(
      value.clamp(_minExposureOffset, _maxExposureOffset).toDouble(),
      _exposureRequestId,
    );
  }

  void _queueExposureOffset(double value, int requestId) {
    _pendingExposureRequest = (value: value, requestId: requestId);
    if (_isApplyingExposureRequest) return;
    unawaited(_drainExposureRequests());
  }

  Future<void> _drainExposureRequests() async {
    _isApplyingExposureRequest = true;
    try {
      while (mounted && _pendingExposureRequest != null) {
        final request = _pendingExposureRequest!;
        _pendingExposureRequest = null;
        final controller = _cameraService.controller;
        if (controller == null || !controller.value.isInitialized) return;

        try {
          final appliedValue = await controller.setExposureOffset(
            request.value,
          );
          _appliedExposureOffset = appliedValue;
          if (!mounted || request.requestId != _exposureRequestId) continue;
          setState(() => _exposureError = null);
        } catch (error) {
          if (!mounted || request.requestId != _exposureRequestId) continue;
          setState(() {
            _exposureOffset = _appliedExposureOffset;
            _exposureError = 'Không thể thay đổi phơi sáng: $error';
          });
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_exposureError!)));
        }
      }
    } finally {
      _isApplyingExposureRequest = false;
      if (mounted && _pendingExposureRequest != null) {
        unawaited(_drainExposureRequests());
      }
    }
  }

  Widget _buildExposureControl() {
    if (_maxExposureOffset <= _minExposureOffset) {
      return Tooltip(
        message: _exposureError ?? 'Camera không hỗ trợ điều chỉnh phơi sáng.',
        child: const Icon(Icons.exposure, color: Colors.white70),
      );
    }

    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wb_sunny_outlined, color: Colors.white70, size: 18),
          const SizedBox(height: 4),
          RotatedBox(
            quarterTurns: 3,
            child: SizedBox(
              width: 136,
              height: 40,
              child: Slider(
                key: const ValueKey('camera-exposure-slider'),
                min: _minExposureOffset,
                max: _maxExposureOffset,
                value: _exposureOffset
                    .clamp(_minExposureOffset, _maxExposureOffset)
                    .toDouble(),
                activeColor: Colors.yellowAccent,
                onChanged: _scheduleExposureOffset,
                onChangeEnd: _applyExposureOffset,
              ),
            ),
          ),
          Text(
            '${_exposureOffset.toStringAsFixed(1)} EV',
            style: const TextStyle(color: Colors.white, fontSize: 10),
          ),
          IconButton(
            key: const ValueKey('camera-exposure-reset'),
            tooltip: 'Đặt phơi sáng về 0 EV',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            onPressed: () => _scheduleExposureOffset(
              0.clamp(_minExposureOffset, _maxExposureOffset).toDouble(),
            ),
            icon: const Icon(
              Icons.restart_alt,
              color: Colors.white70,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusIndicator(Size size) {
    final point = _focusPoint;
    if (point == null) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: (point.dx * size.width - 24)
          .clamp(0.0, size.width > 48 ? size.width - 48 : 0.0)
          .toDouble(),
      top: (point.dy * size.height - 24)
          .clamp(0.0, size.height > 48 ? size.height - 48 : 0.0)
          .toDouble(),
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _isFocusIndicatorVisible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.yellowAccent, width: 1.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.center_focus_weak,
              color: Colors.yellowAccent,
              size: 30,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildZoomControl() {
    if (_maxZoomLevel <= _minZoomLevel) return const SizedBox.shrink();
    if (!_isZoomControlVisible) {
      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
          child: Tooltip(
            message: 'Điều chỉnh zoom chính xác',
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                key: const ValueKey('camera-zoom-toggle'),
                borderRadius: BorderRadius.circular(24),
                onTap: () => setState(() => _isZoomControlVisible = true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.zoom_in,
                        color: Colors.white70,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_zoomLevel.toStringAsFixed(1)}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          const Icon(Icons.zoom_out, color: Colors.white70),
          Expanded(
            child: Slider(
              key: const ValueKey('camera-zoom-slider'),
              min: _minZoomLevel,
              max: _maxZoomLevel,
              value: _zoomLevel.clamp(_minZoomLevel, _maxZoomLevel),
              activeColor: Colors.yellowAccent,
              onChanged: _scheduleZoom,
              onChangeEnd: _applyZoom,
            ),
          ),
          Text(
            '${_zoomLevel.toStringAsFixed(1)}x',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            key: const ValueKey('camera-zoom-collapse'),
            tooltip: 'Thu gọn thanh zoom',
            onPressed: () => setState(() => _isZoomControlVisible = false),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Future<void> _stopPoseAssist() async {
    final controller = _cameraService.controller;
    if (mounted) {
      setState(() {
        _isPoseAssistEnabled = false;
        _poseAssistError = null;
        _resetPoseMatchSession(
          clearFrame:
              !_isGridCompositionAssistEnabled &&
              !_isSpontaneousPoseAssistEnabled,
        );
        if (!_isGridCompositionAssistEnabled &&
            !_isSpontaneousPoseAssistEnabled) {
          _lastPoseFrameStartedAt = null;
          _gridCompositionAdvice = null;
        }
      });
    }
    if (controller != null && !_shouldAnalyzeCameraFrames) {
      await _stopImageStream(controller);
    }
  }

  Future<void> _stopAllPoseGuides() async {
    final controller = _cameraService.controller;
    if (mounted) {
      setState(() {
        _isPoseAssistEnabled = false;
        _isSpontaneousPoseAssistEnabled = false;
        _isGridCompositionAssistEnabled = false;
        _poseAssistError = null;
        _lastPoseFrameStartedAt = null;
        _resetPoseMatchSession();
        _spontaneousPoseAdvice = null;
        _gridCompositionAdvice = null;
      });
    }
    if (controller != null && !_shouldAnalyzeCameraFrames) {
      await _stopImageStream(controller);
    }
  }

  Future<void> _pausePoseStreamForCapture() async {
    final controller = _cameraService.controller;
    if (controller != null) await _stopImageStream(controller);
    if (!mounted) return;
    setState(() {
      _lastPoseFrameStartedAt = null;
      _resetPoseMatchSession();
      _gridCompositionAdvice = null;
    });
  }

  Future<void> _resumePoseStreamAfterCapture() async {
    if (!mounted || !_shouldAnalyzeCameraFrames) return;
    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) {
      setState(() {
        _isPoseAssistEnabled = false;
        _isSpontaneousPoseAssistEnabled = false;
        _isGridCompositionAssistEnabled = false;
        _lastPoseFrameStartedAt = null;
        _resetPoseMatchSession();
        _spontaneousPoseAdvice = null;
        _gridCompositionAdvice = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Camera chưa sẵn sàng để tiếp tục gợi ý AI.'),
        ),
      );
      return;
    }
    try {
      await _ensurePoseStream(controller);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPoseAssistEnabled = false;
        _isSpontaneousPoseAssistEnabled = false;
        _isGridCompositionAssistEnabled = false;
        _lastPoseFrameStartedAt = null;
        _resetPoseMatchSession();
        _spontaneousPoseAdvice = null;
        _gridCompositionAdvice = null;
      });
      await _stopImageStream(controller);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể tiếp tục gợi ý AI: $error')),
      );
    }
  }

  Future<void> _stopImageStream(CameraController controller) {
    final pendingStop = _poseStreamStop;
    if (pendingStop != null) return pendingStop;

    late final Future<void> stop;
    stop = _stopImageStreamAfterStart(controller).whenComplete(() {
      if (identical(_poseStreamStop, stop)) _poseStreamStop = null;
    });
    _poseStreamStop = stop;
    return stop;
  }

  Future<void> _stopImageStreamAfterStart(CameraController controller) async {
    final pendingStart = _poseStreamStart;
    if (pendingStart != null) await pendingStart;
    if (controller.value.isStreamingImages) {
      await controller.stopImageStream();
    }
  }

  Future<void> _processPoseFrame(
    CameraImage image,
    CameraController controller,
  ) async {
    final targetPose = _selectedTargetPose;
    final poseSessionRevision = _poseSessionRevision;
    if (!_shouldAnalyzeCameraFrames || _isPoseFrameProcessing) {
      return;
    }
    final now = DateTime.now();
    final lastFrameStartedAt = _lastPoseFrameStartedAt;
    final frameInterval = !_hasActivePoseGuides
        ? _backlightOnlyFrameInterval
        : _isSpontaneousPoseAssistEnabled &&
              !_isPoseAssistEnabled &&
              !_isGridCompositionAssistEnabled
        ? _spontaneousPoseFrameInterval
        : _poseFrameInterval;
    if (lastFrameStartedAt != null &&
        now.difference(lastFrameStartedAt) < frameInterval) {
      return;
    }
    _lastPoseFrameStartedAt = now;
    _isPoseFrameProcessing = true;

    try {
      if (_backlightWarningEnabled) {
        final backlightRotation = PoseDetectionService.rotationForCamera(
          controller.description,
          controller.value.deviceOrientation,
        );
        final backlightWarning = BacklightWarningService.evaluate(
          image,
          null,
          sensitivity: _backlightSensitivity,
          rotation: backlightRotation,
        );
        _updateBacklightWarning(backlightWarning);
      }

      if (_poseAssistError != null) return;

      if (!_isPoseAssistEnabled &&
          !_isSpontaneousPoseAssistEnabled &&
          !_isGridCompositionAssistEnabled) {
        return;
      }

      if (_isPoseAssistEnabled && targetPose == null) {
        return;
      }

      final frame = await _poseDetectionService.processImage(
        image,
        controller.description,
        controller.value.deviceOrientation,
      );
      if (!mounted ||
          _isCapturing ||
          !_shouldAnalyzeCameraFrames ||
          frame == null) {
        return;
      }
      final currentTargetPose = _selectedTargetPose;
      final poseSessionIsCurrent =
          _isPoseAssistEnabled &&
          poseSessionRevision == _poseSessionRevision &&
          targetPose?.id == currentTargetPose?.id;
      if (_isPoseAssistEnabled && !poseSessionIsCurrent) return;
      final result = poseSessionIsCurrent
          ? PoseMatchingService.evaluate(
              frame.pose,
              targetPose!,
              matchThreshold: _poseDifficulty.threshold,
              swapViewerRelativeSides:
                  frame.lensDirection == CameraLensDirection.back,
            )
          : null;
      final displayedResult = poseSessionIsCurrent
          ? _smoothPoseScore(result)
          : null;
      final compositionAdvice = _isGridCompositionAssistEnabled
          ? GridCompositionService.evaluate(frame, _gridType)
          : null;
      final spontaneousAdvice = _isSpontaneousPoseAssistEnabled
          ? SpontaneousPoseService.evaluate(frame.pose)
          : null;
      final wasMatched = _poseMatchStreak.isMatched;
      var stableSpontaneousAdvice = _spontaneousPoseAdvice;
      if (_isSpontaneousPoseAssistEnabled && spontaneousAdvice != null) {
        if (spontaneousAdvice.category == SpontaneousPoseCategory.unknown) {
          _spontaneousPoseCategory = SpontaneousPoseCategory.unknown;
          _spontaneousCategoryStreak = 0;
          stableSpontaneousAdvice = spontaneousAdvice;
        } else if (spontaneousAdvice.category == _spontaneousPoseCategory) {
          _spontaneousCategoryStreak = (_spontaneousCategoryStreak + 1)
              .clamp(0, 3)
              .toInt();
          if (_spontaneousCategoryStreak >= 2) {
            stableSpontaneousAdvice = spontaneousAdvice;
          }
        } else {
          _spontaneousPoseCategory = spontaneousAdvice.category;
          _spontaneousCategoryStreak = 1;
          if (_spontaneousPoseAdvice == null) {
            stableSpontaneousAdvice = spontaneousAdvice;
          }
        }
      }
      setState(() {
        if (poseSessionIsCurrent) {
          _detectedPoseFrame = frame;
          _detectedPoseCount = frame.poses.length;
          _poseMatchResult = displayedResult;
          _poseMatchStreak.update(result?.isMatched == true);
          _updatePrimaryPoseCorrection(displayedResult);
        } else if (!_isPoseAssistEnabled) {
          _detectedPoseFrame = frame;
          _detectedPoseCount = frame.poses.length;
        }
        _gridCompositionAdvice = compositionAdvice;
        _spontaneousPoseAdvice = stableSpontaneousAdvice;
      });
      if (poseSessionIsCurrent && !wasMatched && _poseMatchStreak.isMatched) {
        _showPoseMatchCelebration();
      }
    } catch (error) {
      if (!mounted || !_shouldAnalyzeCameraFrames) return;
      final messenger = ScaffoldMessenger.of(context);
      final poseAssistWasEnabled = _isPoseAssistEnabled;
      setState(() {
        _isPoseAssistEnabled = poseAssistWasEnabled;
        _isSpontaneousPoseAssistEnabled = false;
        _isGridCompositionAssistEnabled = false;
        _poseAssistError = poseAssistWasEnabled
            ? 'Lỗi phân tích chủ thể: $error'
            : null;
        _lastPoseFrameStartedAt = null;
        _resetPoseMatchSession();
        _spontaneousPoseAdvice = null;
        _gridCompositionAdvice = null;
      });
      if (!_shouldAnalyzeCameraFrames) {
        await _stopImageStream(controller);
      }
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Lỗi phân tích chủ thể: $error')),
      );
    } finally {
      _isPoseFrameProcessing = false;
    }
  }

  void _showPoseMatchCelebration() {
    _poseSuccessTimer?.cancel();
    unawaited(HapticFeedback.lightImpact());
    setState(() => _showPoseMatchedToast = true);
    _poseSuccessTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _showPoseMatchedToast = false);
    });
  }

  Widget _buildSpontaneousPoseStatus() {
    final advice =
        _spontaneousPoseAdvice ??
        const SpontaneousPoseAdvice(
          title: 'Đang tìm tư thế',
          detail: 'Hãy đưa người vào khung để nhận gợi ý.',
        );
    return Container(
      key: const ValueKey('spontaneousPoseStatus'),
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.lightBlueAccent.withValues(alpha: 0.8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.touch_app_outlined,
            color: Colors.lightBlueAccent,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  advice.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Text(
                  advice.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Tắt gợi ý chụp ngẫu hứng',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: _toggleSpontaneousPoseAssist,
            icon: const Icon(Icons.close, color: Colors.white70, size: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildPoseAssistStatus() {
    final isMatched = _poseMatchStreak.isMatched;
    final result = _poseMatchResult;
    final selectedPose = _selectedTargetPose;
    final isAlmostMatched =
        !isMatched &&
        result != null &&
        result.isSupported &&
        (result.isMatched || result.score >= _poseDifficulty.threshold - 10);
    final correction = _primaryPoseCorrection;
    final message =
        _poseAssistError ??
        (isMatched
            ? 'Hoàn hảo! Giữ nguyên tư thế.'
            : _detectedPoseFrame == null
            ? 'Đang nhận diện tư thế...'
            : _detectedPoseFrame!.pose == null
            ? 'Đứng vào khung hình để bắt đầu.'
            : result == null
            ? 'Đang nhận diện tư thế...'
            : !result.isSupported || result.score == 0
            ? result.feedback
            : isAlmostMatched
            ? correction == null
                  ? 'Gần hoàn thành! Giữ nguyên tư thế để xác nhận.'
                  : 'Gần hoàn thành! ${_poseCorrectionInstruction(correction, _detectedPoseFrame)}'
            : correction == null
            ? 'Đang xác nhận điểm cần điều chỉnh...'
            : _poseCorrectionInstruction(correction, _detectedPoseFrame));
    final statusTitle = isMatched
        ? 'ĐÃ KHỚP · SẴN SÀNG CHỤP'
        : _poseAssistError != null
        ? 'KHÔNG THỂ NHẬN DIỆN'
        : _detectedPoseFrame == null
        ? 'ĐANG NHẬN DIỆN'
        : _detectedPoseFrame!.pose == null
        ? 'CHƯA THẤY NGƯỜI'
        : result == null
        ? 'ĐANG NHẬN DIỆN'
        : !result.isSupported
        ? 'CHƯA HỖ TRỢ'
        : result.score == 0
        ? 'CẦN ĐỦ KHỚP'
        : isAlmostMatched
        ? 'GẦN KHỚP'
        : 'ĐANG CĂN DÁNG';
    final color = isMatched
        ? Colors.greenAccent
        : result?.score == 0
        ? Colors.orangeAccent
        : isAlmostMatched
        ? Colors.yellowAccent
        : Colors.white;

    return Container(
      key: const ValueKey('poseAssistStatus'),
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.8)),
      ),
      child: Row(
        children: [
          Icon(
            isMatched ? Icons.check_circle : Icons.accessibility_new,
            color: color,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _showPoseMatchedToast
                      ? 'KHỚP TỐT · SẴN SÀNG CHỤP'
                      : '$statusTitle · ${selectedPose?.title ?? 'MẪU ĐÃ CHỌN'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
                if (_detectedPoseCount > 1) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Có $_detectedPoseCount người; AI chỉ chấm một người.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 10),
                  ),
                ],
                if (result != null &&
                    result.isSupported &&
                    result.score > 0) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: result.score / 100,
                      minHeight: 3,
                      backgroundColor: Colors.white24,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (result != null && result.isSupported && result.score > 0) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Điểm so khớp hình học ước tính, không phải xác suất.',
              child: Text(
                '${result.score}/100',
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLevelIndicator() =>
      ValueListenableBuilder<({double roll, double pitch})?>(
        valueListenable: _levelReading,
        builder: (context, reading, child) => LevelIndicatorWidget(
          roll: reading?.roll ?? 0,
          pitch: reading?.pitch ?? 0,
          targetRoll: _targetTiltDegrees,
          isAvailable: reading != null && _sensorError == null,
          errorMessage: _sensorError ?? 'Đang đọc cảm biến',
          mode: _levelDisplayMode,
          onModeChanged: (mode) {
            setState(() => _levelDisplayMode = mode);
            final messenger = ScaffoldMessenger.of(context);
            StorageService.setSetting('levelMode', mode.name).catchError((
              Object error,
            ) {
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Không thể lưu chế độ thước: $error')),
                );
              }
            });
          },
          onTargetRollChanged: (value) =>
              setState(() => _targetTiltDegrees = value),
        ),
      );

  Widget _buildBacklightWarning() {
    final warning = _backlightWarning;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: warning == null
          ? const SizedBox.shrink(key: ValueKey('backlight-warning-hidden'))
          : Container(
              key: const ValueKey('backlight-warning-visible'),
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.orangeAccent),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.wb_sunny_outlined,
                    color: Colors.orangeAccent,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Ngược sáng · nền sáng hơn ${warning.difference}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tăng EV',
                    visualDensity: VisualDensity.compact,
                    onPressed: _maxExposureOffset > _exposureOffset + 0.05
                        ? () => _scheduleExposureOffset(
                            (_exposureOffset + 1)
                                .clamp(_minExposureOffset, _maxExposureOffset)
                                .toDouble(),
                          )
                        : null,
                    icon: const Icon(
                      Icons.add_circle_outline,
                      color: Colors.yellowAccent,
                      size: 18,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tắt cảnh báo ngược sáng',
                    visualDensity: VisualDensity.compact,
                    onPressed: _disableBacklightWarning,
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white70,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildCameraFrame() {
    final controller = _cameraService.controller;
    if (!_isInitialized ||
        controller == null ||
        !controller.value.isInitialized) {
      return Center(
        child: _cameraError != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _cameraError!,
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              )
            : const CircularProgressIndicator(color: Colors.yellowAccent),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = constraints.maxWidth > constraints.maxHeight;
        final cameraAspectRatio = controller.value.aspectRatio;
        final sensorFrameAspectRatio = isLandscape
            ? cameraAspectRatio
            : 1 / cameraAspectRatio;
        final frameAspectRatio = isLandscape
            ? _selectedPhotoAspectRatio
            : 1 / _selectedPhotoAspectRatio;

        final hasGhostOverlay =
            _selectedPosePath != null || _selectedCatalogPose != null;
        return Center(
          child: AspectRatio(
            aspectRatio: frameAspectRatio,
            child: GestureDetector(
              key: _cameraPreviewKey,
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _focusAt(details.localPosition),
              onDoubleTap: _toggleExposureControl,
              onScaleStart: hasGhostOverlay ? null : _startCameraZoomGesture,
              onScaleUpdate: hasGhostOverlay ? null : _updateCameraZoomGesture,
              child: LayoutBuilder(
                builder: (context, previewConstraints) {
                  final maxExposureTop = (previewConstraints.maxHeight - 160)
                      .clamp(8.0, double.infinity)
                      .toDouble();
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: previewConstraints.maxWidth,
                            height:
                                previewConstraints.maxWidth /
                                sensorFrameAspectRatio,
                            child: CameraPreview(controller),
                          ),
                        ),
                      ),
                      if (!_isCapturing) ...[
                        SmartGridWidget(
                          showGrid: _isGridVisible,
                          gridType: _gridType,
                          opacity: _gridOpacity,
                        ),
                        if (_isGridVisible && _isGridCompositionAssistEnabled)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: GridAlignmentGuide(
                              gridType: _gridType,
                              liveAdvice: _isGridCompositionAssistEnabled
                                  ? _gridCompositionAdvice ??
                                        'Đang tìm người trong khung hình...'
                                  : null,
                            ),
                          ),
                        if (_selectedPosePath != null ||
                            _selectedCatalogPose != null)
                          ValueListenableBuilder<GhostTransform>(
                            valueListenable: _ghostTransform,
                            builder: (context, transform, child) =>
                                GhostOverlayWidget(
                                  key: ValueKey(
                                    '${_selectedCatalogPose?.id ?? _selectedPosePath}-$_ghostRevision',
                                  ),
                                  imagePath: _selectedPosePath,
                                  pose: _selectedCatalogPose,
                                  opacity: _ghostOpacity,
                                  isAsset: false,
                                  initialTransform: transform,
                                  onCameraTap: _focusAt,
                                  onExposureDoubleTap: _toggleExposureControl,
                                  onCameraScaleStart: _isCameraPinchZoomEnabled
                                      ? _startCameraZoomGesture
                                      : null,
                                  onCameraScaleUpdate: _isCameraPinchZoomEnabled
                                      ? _updateCameraZoomGesture
                                      : null,
                                  onTransformEnd: (transform) {
                                    _ghostTransform.value = transform;
                                  },
                                ),
                          ),
                        if (_isPoseAssistEnabled &&
                            _detectedPoseFrame?.pose != null &&
                            _detectedPoseFrame != null)
                          Positioned.fill(
                            child: PoseSkeletonOverlay(
                              pose: _detectedPoseFrame!.pose!,
                              imageSize: _detectedPoseFrame!.imageSize,
                              previewAspectRatio: sensorFrameAspectRatio,
                              rotation: _detectedPoseFrame!.rotation,
                              lensDirection: _detectedPoseFrame!.lensDirection,
                              isMatched: _poseMatchStreak.isMatched,
                              corrections: _primaryPoseCorrection == null
                                  ? const <JointCorrection>[]
                                  : [_primaryPoseCorrection!],
                              showSkeleton: true,
                            ),
                          ),
                        if (_isSpontaneousPoseAssistEnabled &&
                            !_isPoseAssistEnabled &&
                            _detectedPoseFrame?.pose != null &&
                            _detectedPoseFrame != null &&
                            _spontaneousPoseAdvice?.corrections.isNotEmpty ==
                                true)
                          Positioned.fill(
                            child: PoseSkeletonOverlay(
                              pose: _detectedPoseFrame!.pose!,
                              imageSize: _detectedPoseFrame!.imageSize,
                              previewAspectRatio: sensorFrameAspectRatio,
                              rotation: _detectedPoseFrame!.rotation,
                              lensDirection: _detectedPoseFrame!.lensDirection,
                              isMatched: false,
                              corrections: _spontaneousPoseAdvice!.corrections,
                              showSkeleton: false,
                            ),
                          ),
                        if (_focusPoint != null &&
                            _isExposureControlVisible &&
                            !_areCameraSlidersSuspended)
                          Positioned(
                            top:
                                (_focusPoint!.dy *
                                            previewConstraints.maxHeight -
                                        80)
                                    .clamp(8.0, maxExposureTop)
                                    .toDouble(),
                            left: _focusPoint!.dx < 0.5 ? null : 8.0,
                            right: _focusPoint!.dx < 0.5 ? 8.0 : null,
                            child: _buildExposureControl(),
                          ),
                        _buildFocusIndicator(
                          Size(
                            previewConstraints.maxWidth,
                            previewConstraints.maxHeight,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeAreaInsets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Keep the preview at the sensor aspect ratio so it is never stretched.
          Positioned.fill(child: _buildCameraFrame()),
          if (!_isCapturing && _isSpontaneousPoseAssistEnabled)
            Positioned(
              top: safeAreaInsets.top + 112,
              left: 16,
              right: 16,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: _buildSpontaneousPoseStatus(),
                ),
              ),
            ),
          if (_timerRemaining > 0)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 150,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xCC101318),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$_timerRemaining',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),

          // 4. Tầng giao diện điều khiển (Control Panel & Thước cân bằng ở trên cùng)
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Header thanh công cụ trên (Tỷ lệ ảnh, bật tắt flash, v.v.)
                  if (!_isCapturing)
                    Flexible(
                      fit: FlexFit.loose,
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 8.0,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    "AngleCraft",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      height: 1,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      IconButton(
                                        tooltip: _isPoseAssistEnabled
                                            ? 'Tắt căn dáng AI'
                                            : _selectedTargetPose == null
                                            ? 'Chọn mẫu trước khi căn dáng AI'
                                            : 'Căn dáng AI theo “${_selectedTargetPose!.title}”',
                                        icon: Icon(
                                          Icons.center_focus_strong,
                                          color: _isPoseAssistEnabled
                                              ? (_poseMatchStreak.isMatched
                                                    ? Colors.greenAccent
                                                    : Colors.yellowAccent)
                                              : Colors.white,
                                        ),
                                        onPressed: _togglePoseAssist,
                                      ),
                                      IconButton(
                                        tooltip: _isSpontaneousPoseAssistEnabled
                                            ? 'Tắt gợi ý chụp ngẫu hứng'
                                            : 'Bật gợi ý chụp ngẫu hứng',
                                        icon: Icon(
                                          Icons.person_search_outlined,
                                          color: _isSpontaneousPoseAssistEnabled
                                              ? Colors.lightBlueAccent
                                              : Colors.white,
                                        ),
                                        onPressed: _toggleSpontaneousPoseAssist,
                                      ),
                                      IconButton(
                                        tooltip: 'Mở thư viện dáng chụp',
                                        icon: const Icon(
                                          Icons.accessibility_new,
                                          color: Colors.white,
                                        ),
                                        onPressed: _selectCatalogPose,
                                      ),
                                      PopupMenuButton<GridType>(
                                        tooltip: 'Chọn kiểu lưới',
                                        initialValue: _gridType,
                                        onSelected: (type) =>
                                            setState(() => _gridType = type),
                                        itemBuilder: (context) => GridType
                                            .values
                                            .map(
                                              (type) => PopupMenuItem<GridType>(
                                                value: type,
                                                child: Text(_gridLabel(type)),
                                              ),
                                            )
                                            .toList(),
                                        icon: const Icon(
                                          Icons.grid_4x4,
                                          color: Colors.white,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: _isGridVisible
                                            ? 'Ẩn lưới'
                                            : 'Hiện lưới',
                                        icon: Icon(
                                          _isGridVisible
                                              ? Icons.grid_on
                                              : Icons.grid_off,
                                          color: Colors.white,
                                        ),
                                        onPressed: _toggleGridVisibility,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xB312151A),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: const Color(0x26FFFFFF),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_backlightWarningEnabled)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 4,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black54,
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.wb_sunny_outlined,
                                                  color: Colors.greenAccent,
                                                  size: 15,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  _cameraService
                                                              .controller
                                                              ?.value
                                                              .isStreamingImages ==
                                                          true
                                                      ? 'Đang theo dõi sáng'
                                                      : 'Đang bật cảnh báo',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      IconButton(
                                        tooltip: _isGridCompositionAssistEnabled
                                            ? 'Tắt gợi ý căn lưới bằng AI'
                                            : 'Bật gợi ý căn lưới bằng AI',
                                        icon: Icon(
                                          Icons.auto_awesome,
                                          color: _isGridCompositionAssistEnabled
                                              ? Colors.yellowAccent
                                              : Colors.white,
                                        ),
                                        onPressed: _toggleGridCompositionAssist,
                                      ),
                                      IconButton(
                                        tooltip: 'Mở bộ sưu tập ảnh',
                                        onPressed: _openGallery,
                                        icon: const Icon(
                                          Icons.photo_library_outlined,
                                          color: Colors.white,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Mở Angle Vault',
                                        onPressed: _openAngleVault,
                                        icon: const Icon(
                                          Icons.bookmarks_outlined,
                                          color: Colors.yellowAccent,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Cài đặt',
                                        onPressed: _openSettings,
                                        icon: const Icon(
                                          Icons.settings_outlined,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_selectedPosePath != null ||
                                  _selectedCatalogPose != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _GhostActionButton(
                                        tooltip: _isCameraPinchZoomEnabled
                                            ? 'Pinch đang zoom camera · Chạm để chỉnh mẫu'
                                            : 'Pinch đang chỉnh mẫu · Chạm để zoom camera',
                                        icon: _isCameraPinchZoomEnabled
                                            ? Icons.pan_tool_alt
                                            : Icons.camera_alt_outlined,
                                        label: _isCameraPinchZoomEnabled
                                            ? 'Chỉnh mẫu'
                                            : 'Zoom camera',
                                        onPressed: () => setState(
                                          () => _isCameraPinchZoomEnabled =
                                              !_isCameraPinchZoomEnabled,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _GhostActionButton(
                                        tooltip:
                                            'Đặt lại vị trí và kích thước mẫu',
                                        icon: Icons.restart_alt,
                                        onPressed: _resetGhostTransform,
                                      ),
                                      const SizedBox(width: 8),
                                      _GhostActionButton(
                                        tooltip: 'Gỡ mẫu',
                                        icon: Icons.close,
                                        onPressed: _removeGhostImage,
                                      ),
                                    ],
                                  ),
                                ),
                              if (!_areCameraSlidersSuspended &&
                                  !_isCameraPinchZoomEnabled &&
                                  (_selectedPosePath != null ||
                                      _selectedCatalogPose != null))
                                Container(
                                  margin: const EdgeInsets.only(top: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.image_outlined,
                                        color: Colors.white70,
                                      ),
                                      Expanded(
                                        child:
                                            ValueListenableBuilder<
                                              GhostTransform
                                            >(
                                              valueListenable: _ghostTransform,
                                              builder:
                                                  (context, transform, child) =>
                                                      Slider(
                                                        key: const ValueKey(
                                                          'ghost-scale-slider',
                                                        ),
                                                        min: 0.5,
                                                        max: 4,
                                                        value: transform.scale
                                                            .clamp(0.5, 4)
                                                            .toDouble(),
                                                        activeColor:
                                                            Colors.yellowAccent,
                                                        onChanged:
                                                            _setGhostScale,
                                                      ),
                                            ),
                                      ),
                                      SizedBox(
                                        width: 42,
                                        child:
                                            ValueListenableBuilder<
                                              GhostTransform
                                            >(
                                              valueListenable: _ghostTransform,
                                              builder:
                                                  (
                                                    context,
                                                    transform,
                                                    child,
                                                  ) => Text(
                                                    '${transform.scale.toStringAsFixed(1)}x',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                    ),
                                                    textAlign: TextAlign.end,
                                                  ),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  if (!_isCapturing && _isPoseAssistEnabled)
                    Offstage(child: _buildPoseAssistStatus()),

                  if (!_isCapturing) _buildBacklightWarning(),

                  if (!_isCapturing && !_areCameraSlidersSuspended)
                    _buildZoomControl(),

                  // Footer nút chụp ảnh và chọn dáng
                  if (!_isCapturing)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Container(
                        height: 82,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(
                          color: const Color(0xCC101318),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: const Color(0x26FFFFFF)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            // Nút mở bộ sưu tập chọn dáng
                            IconButton(
                              icon: _isPickingPose
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.yellowAccent,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.add_photo_alternate_outlined,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                              tooltip: _selectedPosePath == null
                                  ? 'Chọn ảnh mẫu từ thư viện'
                                  : 'Đổi ảnh mẫu',
                              onPressed: _isPickingPose
                                  ? null
                                  : _pickGhostImage,
                            ),
                            // Nút chụp ảnh chính
                            FloatingActionButton(
                              elevation: 8,
                              highlightElevation: 12,
                              backgroundColor: AppTheme.accent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                              onPressed: _isCaptureInProgress
                                  ? null
                                  : _capturePhoto,
                              child: _isCaptureInProgress
                                  ? const SizedBox(
                                      width: 26,
                                      height: 26,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: Colors.black,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.camera,
                                      color: Colors.black,
                                      size: 36,
                                    ),
                            ),
                            // Nút cài đặt/thêm hiệu ứng
                            IconButton(
                              icon: const Icon(
                                Icons.tune,
                                color: Colors.white,
                                size: 32,
                              ),
                              tooltip: 'Điều chỉnh độ mờ',
                              onPressed: _showGridSettings,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!_isCapturing && _isPoseAssistEnabled)
            Positioned(
              left: 12,
              right: 12,
              bottom: safeAreaInsets.bottom + 188,
              child: IgnorePointer(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: _buildPoseAssistStatus(),
                  ),
                ),
              ),
            ),
          if (!_isCapturing)
            Positioned(
              left: 0,
              right: 0,
              bottom: 112,
              child: Center(child: _buildLevelIndicator()),
            ),
        ],
      ),
    );
  }
}

class _GhostActionButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final String? label;
  final VoidCallback onPressed;

  const _GhostActionButton({
    required this.tooltip,
    required this.icon,
    this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: label == null ? const CircleBorder() : const StadiumBorder(),
      child: Tooltip(
        message: tooltip,
        child: label == null
            ? IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                icon: Icon(icon, color: Colors.white),
              )
            : TextButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, color: Colors.white, size: 18),
                label: Text(label!),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
      ),
    );
  }
}
