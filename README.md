# Locket Note - Nhật Ký Chi Tiêu Qua Ảnh (Offline-First)

Locket Note là ứng dụng di động quản lý chi tiêu thông minh bằng cách chụp ảnh món đồ vừa mua, tự động đóng dấu chìm (watermark) ngày giờ và địa điểm lên ảnh, hỗ trợ phân loại, tổng kết chi tiêu hàng tháng và xuất báo cáo CSV. Ứng dụng hoạt động ngoại tuyến hoàn chỉnh (Offline-First) với giao diện kính lỏng (Liquid Glassmorphism) mượt mà.

---

## 1. Môi Trường & Cài Đặt Trên Ổ D: (Quy Tắc Đĩa 0.10)

Để đảm bảo ổ `C:` không bị đầy, toàn bộ công cụ phát triển và bộ nhớ đệm được cấu hình cố định tại ổ `D:`:

- **Flutter SDK**: `D:\dev\flutter` (Version 3.47.9 stable, Dart 3.13.7)
- **Android SDK**: `D:\dev\android-sdk` (platforms;android-36, build-tools 36.0.0, platform-tools, cmdline-tools 12.0)
- **Java JDK**: `D:\dev\jdk` (OpenJDK 17 Temurin)
- **Pub Cache**: `D:\dev\pub-cache`
- **Gradle User Home**: `D:\dev\gradle-home`
- **Thư mục Temp**: `D:\dev\temp`
- **Thư mục Downloads**: `D:\dev\downloads`

### Các biến môi trường đã thiết lập:
```powershell
[System.Environment]::SetEnvironmentVariable('PUB_CACHE', 'D:\dev\pub-cache', 'User')
[System.Environment]::SetEnvironmentVariable('GRADLE_USER_HOME', 'D:\dev\gradle-home', 'User')
[System.Environment]::SetEnvironmentVariable('ANDROID_HOME', 'D:\dev\android-sdk', 'User')
[System.Environment]::SetEnvironmentVariable('ANDROID_SDK_ROOT', 'D:\dev\android-sdk', 'User')
[System.Environment]::SetEnvironmentVariable('JAVA_HOME', 'D:\dev\jdk', 'User')
```

---

## 2. Hướng Dẫn Cấu Hình Firebase

1. Truy cập [Firebase Console](https://console.firebase.google.com/) và tạo dự án mới (ví dụ: `locket-note-app`).
2. Thêm ứng dụng Android với Package Name:
   ```
   com.locketnote.locket_note
   ```
3. Lấy mã SHA-1 của máy tính:
   ```powershell
   cd D:\LocketNote_App\android
   ./gradlew signingReport
   ```
   Thêm mã SHA-1 vào cài đặt ứng dụng Android trên Firebase Console để hỗ trợ Google Sign-In.
4. Tải tệp `google-services.json` từ Firebase và lưu vào:
   ```
   d:\LocketNote_App\android\app\google-services.json
   ```
5. Bật dịch vụ **Authentication**:
   - Chọn tab **Sign-in method**, kích hoạt nhà cung cấp **Google**.
6. Bật dịch vụ **Cloud Firestore**:
   - Tạo cơ sở dữ liệu Firestore ở chế độ Production.
   - Triển khai quy tắc bảo mật từ tệp `firestore.rules`:
     ```bash
     firebase deploy --only firestore:rules
     ```

> **Lưu ý**: Khi chưa cấu hình Firebase, ứng dụng tự động chạy ở chế độ **Người Dùng Thử Ngoại Tuyến** (Mock User) để bạn có thể trải nghiệm toàn bộ giao diện và tính năng mà không bị gián đoạn.

---

## 3. Cấu Hình Khóa API imgBB

1. Đăng ký tài khoản miễn phí tại [imgBB API](https://api.imgbb.com/).
2. Lấy API Key cá nhân của bạn.
3. Mở tệp `d:\LocketNote_App\lib\config\secrets.dart` và điền khóa của bạn:
   ```dart
   class AppSecrets {
     static const String imgbbApiKey = 'YOUR_ACTUAL_KEY_HERE';
     ...
   }
   ```
4. Tệp `secrets.dart` đã được thêm vào `.gitignore` để đảm bảo bảo mật và không bị đẩy lên kho mã nguồn công khai.

---

## 4. Hướng Dẫn Chạy Trên Điện Thoại Thật (USB Debugging)

1. **Bật chế độ Nhà phát triển trên điện thoại Android**:
   - Vào **Cài đặt** -> **Thông tin điện thoại** -> Nhấn liên tục 7 lần vào **Số bản dựng (Build Number)**.
   - Quay lại Cài đặt -> **Tùy chọn cho nhà phát triển** -> Bật **Gỡ lỗi qua USB (USB Debugging)**.
2. **Kết nối điện thoại vào máy tính qua cáp USB**.
   - Trên màn hình điện thoại, chọn **Cho phép gỡ lỗi USB từ máy tính này**.
3. **Kiểm tra thiết bị kết nối**:
   ```powershell
   $env:PATH = "D:\dev\android-sdk\platform-tools;$env:PATH"
   adb devices
   ```
4. **Chạy ứng dụng**:
   ```powershell
   $env:TEMP = "D:\dev\temp"
   $env:TMP = "D:\dev\temp"
   $env:PUB_CACHE = "D:\dev\pub-cache"
   $env:GRADLE_USER_HOME = "D:\dev\gradle-home"
   $env:JAVA_HOME = "D:\dev\jdk"
   $env:ANDROID_HOME = "D:\dev\android-sdk"
   $env:ANDROID_SDK_ROOT = "D:\dev\android-sdk"
   $env:PATH = "D:\dev\flutter\bin;D:\dev\jdk\bin;D:\dev\android-sdk\platform-tools;$env:PATH"

   cd D:\LocketNote_App
   flutter run -d <mã_thiết_bị>
   ```

---

## 5. Kiến Trúc Ứng Dụng & Tính Năng Nổi Bật

- **Offline-First & Local Source of Truth**: Mọi chi tiêu lưu ngay tức thì vào SQLite địa phương. Không bao giờ treo khi mất mạng hoặc GPS phản hồi chậm.
- **Watermark Engine**: Đóng dấu chìm ngày giờ và địa điểm trực tiếp vào điểm ảnh bằng `dart:ui` Canvas và `TextPainter`, đảm bảo hiển thị hoàn hảo dấu tiếng Việt.
- **Liquid Glassmorphism**: Giao diện kính lỏng tinh tế với hiệu ứng mờ có chọn lọc, gradient background siêu nhẹ tiết kiệm GPU và RAM.
- **Low RAM Footprint**:
  - Máy ảnh hoạt động ở `ResolutionPreset.medium`.
  - Toàn bộ danh sách cuộn chỉ tải thumbnail kích thước `cacheWidth: 128` (2x 64px), không bao giờ nạp ảnh gốc vào danh sách.
  - Phân trang 50 mục/trang lazy-loading.
- **Sync Engine Thông Minh**:
  - Tự động đồng bộ ảnh lên imgBB và tài liệu lên Firestore khi có kết nối mạng.
  - Hỗ trợ chuyển đổi chế độ "Chỉ đồng bộ khi có Wi-Fi".
  - Tự động bù đắp địa chỉ (reverse geocoding backfill) cho các khoản chi chụp khi offline mà không làm thay đổi dấu chìm trên ảnh.
- **Báo Cáo & Phân Tích**:
  - Biểu đồ tròn Donut vẽ bằng CustomPainter phân tích tỉ trọng chi tiêu.
  - Biểu đồ cột chi tiêu theo ngày với ngày cao điểm được tô sáng.
  - Xuất báo cáo CSV chuẩn định dạng `UTF-8 with BOM` mở trực tiếp trên Excel tiếng Việt không lỗi font.
