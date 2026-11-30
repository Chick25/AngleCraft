import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UpdateService {
  // Thay thế bằng đường dẫn Repository GitHub của bạn (Ví dụ: owner/repo)
  static const String repoOwner = 'Chicky25';
  static const String repoName = 'AngleCraft';

  static Future<void> checkForUpdates(
    BuildContext context, {
    required ValueChanged<String> onStatus,
  }) async {
    try {
      onStatus("Đang kiểm tra phiên bản mới...");

      // 1. Lấy thông tin version hiện tại của app
      PackageInfo packageInfo = await PackageInfo.fromPlatform();
      String currentVersion = packageInfo.version; // Ví dụ: "1.0.0"

      // 2. Gọi API GitHub Releases lấy bản mới nhất
      final url = Uri.parse(
        'https://api.github.com/repos/$repoOwner/$repoName/releases/latest',
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final latestVersion =
            (data['tag_name'] as String?) ?? ""; // Ví dụ: "v1.1.0"

        // Lấy link tải file .apk từ phần assets của release trên GitHub
        final assets = data['assets'] as List<dynamic>? ?? const [];
        var apkUrl = "";
        for (var asset in assets) {
          final assetMap = asset as Map<String, dynamic>;
          if ((assetMap['name'] as String? ?? '').endsWith('.apk')) {
            apkUrl = assetMap['browser_download_url'] as String? ?? '';
            break;
          }
        }

        // 3. So sánh version (bỏ chữ 'v' nếu có)
        String cleanCurrent = currentVersion.replaceAll('v', '');
        String cleanLatest = latestVersion.replaceAll('v', '');

        if (cleanLatest.compareTo(cleanCurrent) > 0 && apkUrl.isNotEmpty) {
          // Có bản mới -> Tiến hành tải về
          onStatus("Đang tải phiên bản $latestVersion...");
          await _downloadAndInstallApk(apkUrl, onStatus);
        } else {
          onStatus("Ứng dụng của bạn đã là phiên bản mới nhất.");
        }
      } else {
        onStatus("Không thể kết nối đến máy chủ cập nhật.");
      }
    } catch (e) {
      onStatus("Lỗi cập nhật: $e");
    }
  }

  static Future<void> _downloadAndInstallApk(
    String url,
    ValueChanged<String> onStatus,
  ) async {
    try {
      // Tải file APK vào thư mục tạm của điện thoại
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/update.apk';

      final client = http.Client();
      final request = await client.send(http.Request('GET', Uri.parse(url)));
      final file = File(filePath);

      final sink = file.openWrite();
      await request.stream.pipe(sink);
      await sink.close();

      onStatus("Tải xong! Đang mở trình cài đặt...");

      // Mở file APK để hệ thống Android hiển thị bảng cài đặt đè
      final result = await OpenFilex.open(filePath);
      if (result.type != ResultType.done) {
        onStatus("Không thể mở trình cài đặt: ${result.message}");
      }
    } catch (e) {
      onStatus("Lỗi khi tải file APK: $e");
    }
  }
}
