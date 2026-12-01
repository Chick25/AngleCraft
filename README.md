# AngleCraft

AngleCraft là ứng dụng Flutter hỗ trợ căn bố cục và góc chụp bằng camera điện
thoại. Ứng dụng kết hợp lưới bố cục, thước cân bằng, hướng dẫn dáng chụp và
các công cụ lưu trữ ảnh để giúp bạn chuẩn bị khung hình trước khi chụp.

## Tính năng

### Căn bố cục và góc chụp

- Hiển thị các lưới bố cục: quy tắc một phần ba, tỷ lệ vàng, tam giác vàng và
  đường chéo.
- Thước cân bằng dùng cảm biến chuyển động; có thể mở rộng/thu gọn, chọn chế
  độ hiển thị hoặc khóa góc nghiêng hiện tại.
- Chọn dáng từ thư viện, nhập ảnh tham khảo hoặc tự tạo dáng bằng cách kéo các
  khớp trên hình người. Hướng dẫn dáng có thể chồng lên khung camera.
- Điều chỉnh zoom bằng thao tác chụm, lấy nét bằng cách chạm vào khung xem trước
  và thay đổi EV khi camera hỗ trợ.

### Hỗ trợ dáng chụp bằng AI

Trên Android, AngleCraft có các công cụ hướng dẫn tùy chọn chạy trực tiếp trên
thiết bị:

- **AI Pose Assist:** so khớp các khớp chính với một số dáng tích hợp hoặc ảnh
  tham khảo; hiển thị skeleton các khớp chính của người đang được nhận diện
  cùng mũi tên chỉ hướng điều chỉnh.
- **Gợi ý chụp ngẫu hứng:** đưa ra từng gợi ý điều chỉnh dáng mà không cần chọn
  trước một dáng mẫu.
- **AI Grid Guidance:** nhận diện người để gợi ý vị trí chủ thể trên lưới.
- **Backlight Warning:** cảnh báo khi chủ thể có thể bị tối do ngược sáng.

ML Kit Pose Detection hiện chỉ phân tích người nổi bật nhất trong mỗi khung
hình; nhận diện nhiều người cùng lúc cần một bộ nhận diện khác.
Các kết quả nhận diện là gợi ý hình học, không đảm bảo tư thế giống hệt ảnh mẫu
hay thay thế đánh giá của người chụp. Những kiểu dáng khác trong thư viện là
hướng dẫn thủ công.
Pose Assist chỉ chấm điểm khi nhận diện đủ các khớp trọng yếu; trạng thái khớp
được xác nhận sau ba khung hình liên tiếp. Dáng đôi và dáng nhóm vẫn cần căn
chỉnh thủ công.

### Ảnh và cấu hình chụp

- Chụp ảnh với giao diện hướng dẫn tạm ẩn để ảnh lưu không chứa lưới hay lớp
  phủ.
- Chọn khung xem trước 4:3, 1:1 hoặc 16:9; ảnh chụp vẫn giữ tỷ lệ gốc của
  camera.
- Xem ảnh trong thư viện của ứng dụng, phóng to, chia sẻ hoặc xóa bản sao cục
  bộ.
- Lưu ảnh tham khảo cùng lưới, lớp phủ, vị trí/kích thước lớp phủ và góc camera
  vào **Angle Vault** để dùng lại cấu hình sau này.
- Xem trước các hiệu ứng màu và ánh sáng trong trình xem ảnh; ảnh gốc không bị
  thay đổi.

## Quyền riêng tư

- Phân tích dáng, lưới AI và cảnh báo ngược sáng xử lý khung hình trên thiết bị;
  ứng dụng không tải ảnh phân tích lên máy chủ.
- Ảnh trong Angle Vault và dáng tùy chỉnh được lưu cục bộ trên thiết bị.
- Ảnh chụp được lưu trong thư viện của ứng dụng và có thể xuất sang thư viện
  ảnh của thiết bị. Xóa bản sao trong AngleCraft không xóa bản đã xuất.
- Các tính năng AI nói trên hiện chỉ khả dụng trên Android. Camera và hướng
  dẫn thủ công có thể sử dụng trên nền tảng được các plugin tương ứng hỗ trợ.

## Công nghệ

- Flutter và Dart
- Camera và cảm biến chuyển động
- Google ML Kit Pose Detection
- Hive để lưu cấu hình và dữ liệu cục bộ

## Bắt đầu

### Yêu cầu

- Flutter SDK có Dart SDK đáp ứng ràng buộc trong `pubspec.yaml`
- Android Studio/Android SDK nếu chạy trên Android
- Thiết bị hoặc máy ảo có camera để thử các tính năng chụp ảnh

Kiểm tra môi trường Flutter:

```bash
flutter doctor
```

### Cài đặt và chạy

```bash
git clone https://github.com/Chick25/AngleCraft.git
cd AngleCraft
flutter pub get
flutter run
```

Trên Android, cấp quyền camera và quyền truy cập ảnh khi hệ điều hành yêu cầu.
Để tạo APK phát hành:

```bash
flutter build apk
```

## Kiểm tra chất lượng

Chạy toàn bộ kiểm thử và phân tích mã nguồn:

```bash
flutter test
flutter analyze
```

## Cấu trúc dự án

```text
lib/
  data/       Dữ liệu dáng mẫu
  models/     Mô hình dáng chụp và góc đã lưu
  screens/    Màn hình camera, thư viện, Angle Vault và cài đặt
  services/   Camera, nhận diện, cảm biến và lưu trữ
  widgets/    Lưới, thước cân bằng và lớp phủ dáng
assets/       Tài nguyên của ứng dụng
test/         Kiểm thử widget và dịch vụ
```
