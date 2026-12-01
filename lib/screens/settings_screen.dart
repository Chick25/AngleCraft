import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../services/backlight_warning_service.dart';
import '../services/pose_matching_service.dart';
import '../services/storage_service.dart';
import '../widgets/level_indicator.dart';
import '../services/update_service.dart'; // Import service cập nhật vừa viết

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _statusMessage = "";
  PoseMatchDifficulty _poseDifficulty = PoseMatchDifficulty.medium;
  LevelDisplayMode _levelMode = LevelDisplayMode.compact;
  BacklightSensitivity _backlightSensitivity = BacklightSensitivity.balanced;
  bool _backlightWarningEnabled = false;
  bool _showCaptureNotifications = true;

  bool get _supportsBacklightWarning =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _poseDifficulty = PoseMatchDifficulty.values.firstWhere(
      (value) =>
          value.name == StorageService.getSetting<String>('poseDifficulty'),
      orElse: () => PoseMatchDifficulty.medium,
    );
    _levelMode = LevelDisplayMode.values.firstWhere(
      (value) => value.name == StorageService.getSetting<String>('levelMode'),
      orElse: () => LevelDisplayMode.auto,
    );
    _backlightSensitivity = BacklightSensitivity.values.firstWhere(
      (value) =>
          value.name ==
          StorageService.getSetting<String>('backlightSensitivity'),
      orElse: () => BacklightSensitivity.balanced,
    );
    _backlightWarningEnabled =
        StorageService.getSetting<bool>('backlightWarningEnabled') ?? false;
    _showCaptureNotifications =
        StorageService.getSetting<bool>('showCaptureNotifications') ?? true;
  }

  Future<void> _saveSetting(String key, Object value) async {
    try {
      await StorageService.setSetting(key, value);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể lưu cài đặt: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Cài đặt ứng dụng")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Pose Coach',
            style: TextStyle(color: Colors.yellowAccent, fontSize: 16),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Độ khó khớp dáng',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Ngưỡng điểm: Thấp 75 · Trung bình 85 · Cao 92',
              style: TextStyle(color: Colors.white60),
            ),
            trailing: DropdownButton<PoseMatchDifficulty>(
              value: _poseDifficulty,
              dropdownColor: const Color(0xFF202020),
              style: const TextStyle(color: Colors.white),
              items: PoseMatchDifficulty.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _poseDifficulty = value);
                _saveSetting('poseDifficulty', value.name);
              },
            ),
          ),
          const Divider(color: Colors.white24),
          const Text(
            'Thông báo',
            style: TextStyle(color: Colors.yellowAccent, fontSize: 16),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Thông báo sau khi chụp',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Tắt để chụp liên tục mà không che khung hình.',
              style: TextStyle(color: Colors.white60),
            ),
            value: _showCaptureNotifications,
            activeTrackColor: Colors.yellowAccent,
            onChanged: (value) {
              setState(() => _showCaptureNotifications = value);
              _saveSetting('showCaptureNotifications', value);
            },
          ),
          const Divider(color: Colors.white24),
          const Text(
            'Thước cân bằng',
            style: TextStyle(color: Colors.yellowAccent, fontSize: 16),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Cách hiển thị',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Có thể chạm để mở rộng và nhấn giữ để khóa góc.',
              style: TextStyle(color: Colors.white60),
            ),
            trailing: DropdownButton<LevelDisplayMode>(
              value: _levelMode,
              dropdownColor: const Color(0xFF202020),
              style: const TextStyle(color: Colors.white),
              items: LevelDisplayMode.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _levelMode = value);
                _saveSetting('levelMode', value.name);
              },
            ),
          ),
          const Divider(color: Colors.white24),
          const Text(
            'Cảnh báo ngược sáng',
            style: TextStyle(color: Colors.yellowAccent, fontSize: 16),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Bật cảnh báo ngược sáng',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Phân tích độ sáng cục bộ trên Android; không tải ảnh lên.',
              style: TextStyle(color: Colors.white60),
            ),
            value: _backlightWarningEnabled,
            activeTrackColor: Colors.yellowAccent,
            onChanged: _supportsBacklightWarning
                ? (value) {
                    setState(() => _backlightWarningEnabled = value);
                    _saveSetting('backlightWarningEnabled', value);
                  }
                : null,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: _backlightWarningEnabled,
            title: const Text('Độ nhạy', style: TextStyle(color: Colors.white)),
            trailing: DropdownButton<BacklightSensitivity>(
              value: _backlightSensitivity,
              dropdownColor: const Color(0xFF202020),
              style: const TextStyle(color: Colors.white),
              items: BacklightSensitivity.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value.label),
                    ),
                  )
                  .toList(),
              onChanged: _backlightWarningEnabled
                  ? (value) {
                      if (value == null) return;
                      setState(() => _backlightSensitivity = value);
                      _saveSetting('backlightSensitivity', value.name);
                    }
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.yellowAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () {
              UpdateService.checkForUpdates(
                context,
                onStatus: (status) {
                  setState(() {
                    _statusMessage = status;
                  });
                },
              );
            },
            icon: const Icon(Icons.system_update),
            label: const Text(
              'Kiểm tra phiên bản mới',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 16),
          if (_statusMessage.isNotEmpty)
            Text(
              _statusMessage,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }
}
