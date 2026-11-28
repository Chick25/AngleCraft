import 'dart:math' as math;

import 'package:flutter/material.dart';

enum LevelDisplayMode { compact, auto, expanded, hidden }

extension LevelDisplayModeLabel on LevelDisplayMode {
  String get label => switch (this) {
    LevelDisplayMode.compact => 'Luôn hiện gọn',
    LevelDisplayMode.auto => 'Chỉ hiện chi tiết khi lệch',
    LevelDisplayMode.expanded => 'Luôn hiện số độ',
    LevelDisplayMode.hidden => 'Ẩn hoàn toàn',
  };
}

class LevelIndicatorWidget extends StatefulWidget {
  static const double balancedThreshold = 2;
  static const double severeTiltThreshold = 8;

  final double roll;
  final double pitch;
  final double? targetRoll;
  final bool isAvailable;
  final String? errorMessage;
  final LevelDisplayMode mode;
  final ValueChanged<LevelDisplayMode>? onModeChanged;
  final ValueChanged<double?>? onTargetRollChanged;

  const LevelIndicatorWidget({
    super.key,
    this.roll = 0,
    this.pitch = 0,
    this.targetRoll,
    this.isAvailable = true,
    this.errorMessage,
    this.mode = LevelDisplayMode.compact,
    this.onModeChanged,
    this.onTargetRollChanged,
  });

  @override
  State<LevelIndicatorWidget> createState() => _LevelIndicatorWidgetState();
}

class _LevelIndicatorWidgetState extends State<LevelIndicatorWidget> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant LevelIndicatorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _expanded = widget.mode == LevelDisplayMode.expanded;
    }
  }

  double get _relativeRoll => widget.roll - (widget.targetRoll ?? 0);

  bool get _isBalanced =>
      widget.isAvailable &&
      _relativeRoll.abs() <=
          (widget.targetRoll == null
              ? LevelIndicatorWidget.balancedThreshold
              : 1.5);

  Color get _statusColor {
    if (!widget.isAvailable) return Colors.white54;
    if (_isBalanced) return Colors.greenAccent;
    return _relativeRoll.abs() > LevelIndicatorWidget.severeTiltThreshold
        ? Colors.redAccent
        : Colors.orangeAccent;
  }

  bool get _showExpanded =>
      widget.mode == LevelDisplayMode.expanded ||
      _expanded ||
      (widget.mode == LevelDisplayMode.auto &&
          (widget.isAvailable &&
              _relativeRoll.abs() > LevelIndicatorWidget.balancedThreshold));

  @override
  Widget build(BuildContext context) {
    if (widget.mode == LevelDisplayMode.hidden) return const SizedBox.shrink();
    final statusText = !widget.isAvailable
        ? widget.errorMessage ?? 'Đang đọc cảm biến'
        : _isBalanced
        ? (widget.targetRoll == null ? 'Đã cân bằng' : 'Đã khớp góc nghiêng')
        : _relativeRoll.abs() > LevelIndicatorWidget.severeTiltThreshold
        ? 'Lệch góc nghiêm trọng'
        : 'Máy đang nghiêng';

    return GestureDetector(
      onTap: () => setState(() => _expanded = !_showExpanded),
      onLongPress: _showOptions,
      child: Semantics(
        button: true,
        label: widget.isAvailable
            ? '$statusText. Roll ${_formatAngle(widget.roll)} độ, '
                  'pitch ${_formatAngle(widget.pitch)} độ.'
            : statusText,
        child: _showExpanded
            ? _expandedView(statusText)
            : _compactView(statusText),
      ),
    );
  }

  Widget _compactView(String statusText) => Container(
    key: const ValueKey('level-indicator-compact'),
    width: 180,
    height: 12,
    padding: const EdgeInsets.symmetric(vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(8),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _statusColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Tooltip(message: statusText, child: const SizedBox.expand()),
    ),
  );

  Widget _expandedView(String statusText) => Container(
    key: const ValueKey('level-indicator-expanded'),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.82),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _statusColor, width: 1.5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 64,
          height: 64,
          child: CustomPaint(
            painter: _LevelBubblePainter(
              roll: _relativeRoll,
              color: _statusColor,
              enabled: widget.isAvailable,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 152,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    !widget.isAvailable
                        ? Icons.sensors_off
                        : _isBalanced
                        ? Icons.check_circle
                        : Icons.warning_amber_rounded,
                    color: _statusColor,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: _statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              CustomPaint(
                size: const Size(145, 14),
                painter: _TiltRulerPainter(
                  roll: widget.roll,
                  targetRoll: widget.targetRoll,
                  color: _statusColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.isAvailable
                    ? widget.targetRoll == null
                          ? 'Ngang  ${_formatAngle(widget.roll)}°'
                          : '${_formatAngle(widget.roll)}° / '
                                '${_formatAngle(widget.targetRoll!)}°'
                    : 'Ngang  --',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              Text(
                widget.isAvailable
                    ? 'Góc chụp  ${_formatAngle(widget.pitch)}°'
                    : 'Góc chụp  --',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _showOptions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF202020),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in LevelDisplayMode.values)
              ListTile(
                leading: Icon(
                  mode == widget.mode
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: mode == widget.mode
                      ? Colors.yellowAccent
                      : Colors.white70,
                ),
                title: Text(
                  mode.label,
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(context, 'mode:${mode.name}'),
              ),
            ListTile(
              leading: const Icon(Icons.lock_outline, color: Colors.white70),
              title: const Text(
                'Khóa góc này',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'lock'),
            ),
            ListTile(
              leading: const Icon(Icons.exposure_zero, color: Colors.white70),
              title: const Text(
                'Cân bằng tuyệt đối (0°)',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'unlock'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action.startsWith('mode:')) {
      final modeName = action.substring('mode:'.length);
      final mode = LevelDisplayMode.values.firstWhere(
        (value) => value.name == modeName,
      );
      widget.onModeChanged?.call(mode);
    } else if (action == 'lock' && widget.isAvailable) {
      widget.onTargetRollChanged?.call(widget.roll);
    } else if (action == 'unlock') {
      widget.onTargetRollChanged?.call(null);
    }
  }

  String _formatAngle(double angle) =>
      '${angle > 0 ? '+' : ''}${angle.toStringAsFixed(1)}';
}

class _TiltRulerPainter extends CustomPainter {
  final double roll;
  final double? targetRoll;
  final Color color;

  const _TiltRulerPainter({
    required this.roll,
    required this.targetRoll,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final linePaint = Paint()
      ..color = Colors.white38
      ..strokeWidth = 2;
    canvas.drawLine(Offset(0, centerY), Offset(size.width, centerY), linePaint);
    final currentX = ((roll + 30) / 60 * size.width)
        .clamp(0.0, size.width)
        .toDouble();
    canvas.drawLine(
      Offset(currentX, 1),
      Offset(currentX, size.height - 1),
      Paint()
        ..color = color
        ..strokeWidth = 3,
    );
    if (targetRoll case final target?) {
      final targetX = ((target + 30) / 60 * size.width)
          .clamp(0.0, size.width)
          .toDouble();
      canvas.drawLine(
        Offset(targetX, 1),
        Offset(targetX, size.height - 1),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TiltRulerPainter oldDelegate) =>
      oldDelegate.roll != roll ||
      oldDelegate.targetRoll != targetRoll ||
      oldDelegate.color != color;
}

class _LevelBubblePainter extends CustomPainter {
  final double roll;
  final Color color;
  final bool enabled;

  const _LevelBubblePainter({
    required this.roll,
    required this.color,
    required this.enabled,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 2;
    final backgroundPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;
    final outlinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final guidePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas
      ..drawCircle(center, radius, backgroundPaint)
      ..drawCircle(center, radius, outlinePaint)
      ..drawCircle(center, radius * 0.55, guidePaint)
      ..drawCircle(center, radius * 0.12, guidePaint)
      ..drawLine(
        Offset(center.dx - radius * 0.72, center.dy),
        Offset(center.dx + radius * 0.72, center.dy),
        guidePaint,
      )
      ..drawLine(
        Offset(center.dx, center.dy - radius * 0.72),
        Offset(center.dx, center.dy + radius * 0.72),
        guidePaint,
      );

    if (!enabled) return;

    final maximumOffset = radius * 0.7;
    final rollOffset = _mapAngleToOffset(roll, maximumOffset);
    final bubbleOffset = Offset(rollOffset, 0);
    final bubblePaint = Paint()
      ..color = color.withValues(alpha: 0.86)
      ..style = PaintingStyle.fill;
    final bubbleHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.fill;
    final bubbleCenter = center + bubbleOffset;

    canvas
      ..drawCircle(bubbleCenter, radius * 0.2, bubblePaint)
      ..drawCircle(
        bubbleCenter.translate(-radius * 0.055, -radius * 0.06),
        radius * 0.045,
        bubbleHighlight,
      );
  }

  double _mapAngleToOffset(double angle, double maximumOffset) {
    final effectiveAngle =
        (angle.abs() - LevelIndicatorWidget.balancedThreshold).clamp(0.0, 10.0);
    if (effectiveAngle == 0) return 0;
    return angle.sign * (effectiveAngle / 10) * maximumOffset;
  }

  @override
  bool shouldRepaint(covariant _LevelBubblePainter oldDelegate) =>
      oldDelegate.roll != roll ||
      oldDelegate.color != color ||
      oldDelegate.enabled != enabled;
}
