## 🚀 8. Hướng dẫn cài đặt và triển khai

### 8.1. Yêu cầu hệ thống (System Requirements)

#### Yêu cầu phần cứng đề xuất

| Thành phần | Tối thiểu đề xuất | Khuyến nghị |
|---|---|---|
| CPU | Intel Core i5 hoặc tương đương | Intel Core i7 / AMD Ryzen 7 |
| RAM | 8 GB khi dùng thiết bị thật | 16–32 GB khi dùng máy ảo |
| Ổ cứng | 25 GB trống | 50 GB trống trên SSD |
| GPU | GPU tích hợp | GPU hỗ trợ tăng tốc đồ họa |
| Virtualization | Intel VT-x / AMD-V | Enabled |
| Camera | Camera điện thoại hoặc Webcam | Camera điện thoại Android |

#### Yêu cầu phần mềm

| Phần mềm | Yêu cầu |
|---|---|
| Hệ điều hành | Windows 10/11 64-bit |
| Flutter SDK | Tương thích với Dart SDK của dự án |
| Dart SDK | ^3.14.2 theo pubspec.yaml |
| Android Studio | Phiên bản tương thích |
| Android SDK | Theo cấu hình Gradle của dự án |
| Android Emulator | Dùng khi chạy máy ảo |
| JDK | Tương thích với Gradle và Android Gradle Plugin |
| Visual Studio Code | Công cụ lập trình |
| Git | Quản lý mã nguồn |
| PowerShell | Thực thi câu lệnh |

---

### 8.2. Cài đặt Git

**Bước 1:** Truy cập trang chủ:

https://git-scm.com/download/win

**Bước 2:** Tải Git for Windows.

**Bước 3:** Chạy file cài đặt và sử dụng các thiết lập mặc định.

**Bước 4:** Mở PowerShell và kiểm tra:

```powershell
git --version
```

**Bước 5:** Thiết lập thông tin người dùng Git nếu cần chỉnh sửa và commit mã nguồn:

```powershell
git config --global user.name "Your Name"
git config --global user.email "your-email@example.com"
```

Kiểm tra cấu hình:

```powershell
git config --global --list
```

---

### 8.3. Cài đặt Flutter SDK

**Bước 1:** Truy cập trang tài liệu Flutter:

https://docs.flutter.dev/install

**Bước 2:** Chọn phương thức cài đặt Flutter SDK trên Windows.

Có thể tải phiên bản Flutter cụ thể tại:

https://docs.flutter.dev/install/archive

Chọn phiên bản Flutter có Dart SDK tương thích với yêu cầu của dự án.

**Bước 3:** Giải nén Flutter SDK vào thư mục, ví dụ:

```text
C:\flutter
```

Hoặc:

```text
D:\SDK\flutter
```

Không nên đặt Flutter trong thư mục yêu cầu quyền Administrator hoặc có đường dẫn phức tạp.

**Bước 4:** Thiết lập biến môi trường PATH.

1. Nhấn tổ hợp phím Windows + S.
2. Tìm kiếm Edit the system environment variables.
3. Chọn Environment Variables.
4. Trong User variables, chọn Path.
5. Nhấn Edit.
6. Nhấn New.
7. Thêm đường dẫn đến thư mục bin của Flutter SDK.

Ví dụ:

```text
C:\flutter\bin
```

8. Nhấn OK để lưu.
9. Đóng và mở lại PowerShell hoặc VS Code.

**Bước 5:** Kiểm tra Flutter SDK.

```powershell
flutter --version
```

Kiểm tra vị trí Flutter:

```powershell
where.exe flutter
```

Kiểm tra môi trường phát triển:

```powershell
flutter doctor -v
```

---

### 8.4. Cài đặt Dart SDK

Dart SDK đã được tích hợp sẵn trong Flutter SDK. Không cần tải và cài đặt Dart SDK riêng khi phát triển ứng dụng Flutter.

Kiểm tra phiên bản Dart:

```powershell
dart --version
```

Dự án khai báo yêu cầu trong pubspec.yaml:

```yaml
environment:
  sdk: ^3.14.2
```

Nếu phiên bản Dart không tương thích, cần lựa chọn phiên bản Flutter SDK phù hợp.

Không tự ý thay đổi phiên bản SDK trong pubspec.yaml chỉ để bỏ qua lỗi dependency.

---

### 8.5. Cài đặt Visual Studio Code

**Bước 1:** Truy cập:

https://code.visualstudio.com/download

**Bước 2:** Tải và cài đặt phiên bản Windows.

**Bước 3:** Mở Visual Studio Code.

**Bước 4:** Nhấn Ctrl + Shift + X để mở Extensions.

Cài đặt các extension sau:

| Extension | Mục đích | Yêu cầu |
|---|---|---|
| Flutter | Phát triển và debug Flutter | Bắt buộc khi dùng VS Code |
| Dart | Hỗ trợ ngôn ngữ Dart | Bắt buộc khi dùng VS Code |
| Error Lens | Hiển thị lỗi trực tiếp trong code | Tùy chọn |
| GitLens | Quản lý lịch sử Git | Tùy chọn |
| Material Icon Theme | Hiển thị biểu tượng thư mục | Tùy chọn |
| YAML | Hỗ trợ chỉnh sửa pubspec.yaml | Tùy chọn |

Có thể cài đặt Flutter và Dart bằng Terminal:

```powershell
code --install-extension Dart-Code.flutter
code --install-extension Dart-Code.dart-code
```

**Bước 5:** Khởi động lại Visual Studio Code.

---

### 8.6. Cài đặt Android Studio

**Bước 1:** Truy cập:

https://developer.android.com/studio

**Bước 2:** Tải Android Studio dành cho Windows.

**Bước 3:** Chạy trình cài đặt.

**Bước 4:** Lựa chọn các thành phần Android Studio và Android Virtual Device nếu có trong trình cài đặt.

**Bước 5:** Khởi động Android Studio.

**Bước 6:** Hoàn thành Setup Wizard để tải Android SDK và các công cụ cần thiết.

Android Studio được sử dụng để:

- Quản lý Android SDK.
- Quản lý Android Emulator.
- Tạo thiết bị Android ảo.
- Cung cấp công cụ build ứng dụng Android.
- Hỗ trợ phân tích lỗi Gradle.
- Theo dõi Logcat.
- Cung cấp môi trường Java tích hợp.

Có thể sử dụng VS Code để viết mã nguồn và Android Studio để quản lý SDK, máy ảo mà không cần viết code trong Android Studio.

---

### 8.7. Cài đặt Android SDK

Mở Android Studio và truy cập:

Tools → SDK Manager

Hoặc từ màn hình Welcome:

More Actions → SDK Manager

#### A. SDK Platforms

Trong tab SDK Platforms, cài đặt phiên bản Android SDK tương thích với compileSdk được sử dụng trong dự án.

Có thể cài đặt thêm một số nền tảng để phục vụ kiểm thử:

| Android | API Level |
|---|---:|
| Android 12 | 31 |
| Android 13 | 33 |
| Android 14 | 34 |
| Android 15 | 35 |
| Android 16 | 36 |

Không bắt buộc cài đặt toàn bộ các phiên bản trên.

Kiểm tra phiên bản compileSdk, minSdk và targetSdk trong một trong các file:

```text
android/app/build.gradle
android/app/build.gradle.kts
```

Nếu sử dụng các biến như flutter.compileSdkVersion, giá trị được xác định bởi Flutter SDK đang sử dụng.

#### B. SDK Tools

Chuyển sang tab SDK Tools và cài đặt:

| Công cụ | Chức năng |
|---|---|
| Android SDK Build-Tools | Biên dịch và đóng gói APK |
| Android SDK Platform-Tools | Cung cấp ADB |
| Android SDK Command-line Tools (latest) | Quản lý SDK bằng dòng lệnh |
| Android Emulator | Chạy thiết bị Android ảo |
| Google USB Driver | Hỗ trợ một số thiết bị Android qua USB |
| NDK (Side by side) | Hỗ trợ biên dịch thư viện native khi dự án yêu cầu |
| CMake | Hỗ trợ quá trình build native khi cần |

Phiên bản NDK và CMake cần tuân theo cấu hình Gradle và các thư viện native của dự án.

Nhấn Apply → OK để tải các thành phần.

#### C. Cấu hình đường dẫn Android SDK

Đường dẫn Android SDK mặc định trên Windows thường là:

```text
C:\Users\USERNAME\AppData\Local\Android\Sdk
```

Có thể kiểm tra đường dẫn thực tế tại SDK Manager → Android SDK Location.

Nếu Flutter không tự nhận diện được Android SDK, sử dụng:

```powershell
flutter config --android-sdk "$env:LOCALAPPDATA\Android\Sdk"
```

Nếu SDK được cài đặt ở vị trí khác, thay bằng đường dẫn thực tế.

Thêm biến môi trường ANDROID_HOME nếu cần:

```text
ANDROID_HOME
C:\Users\USERNAME\AppData\Local\Android\Sdk
```

Thêm vào PATH:

```text
%ANDROID_HOME%\platform-tools
%ANDROID_HOME%\emulator
```

Kiểm tra ADB:

```powershell
adb version
```

#### D. Chấp nhận Android SDK Licenses

Thực hiện:

```powershell
flutter doctor --android-licenses
```

Đọc các điều khoản và nhập y để đồng ý với những giấy phép được yêu cầu.

Kiểm tra lại:

```powershell
flutter doctor -v
```

Android toolchain cần hoạt động bình thường trước khi build ứng dụng.

---

### 8.8. Cấu hình Java Development Kit (JDK)

Android Studio thường đi kèm môi trường Java JetBrains Runtime (JBR).

Ưu tiên sử dụng phiên bản Java tương thích được Android Studio cung cấp thay vì cài nhiều phiên bản Java khác nhau.

Kiểm tra Java mà Flutter đang sử dụng:

```powershell
flutter doctor -v
```

Kiểm tra Java trên PATH nếu đã cấu hình:

```powershell
java -version
```

Đường dẫn JBR phổ biến:

```text
C:\Program Files\Android\Android Studio\jbr
```

Nếu cần cấu hình Flutter sử dụng JBR:

```powershell
flutter config --jdk-dir "C:\Program Files\Android\Android Studio\jbr"
```

Kiểm tra Gradle Wrapper:

```powershell
cd android
.\gradlew.bat --version
cd ..
```

Gradle Wrapper đã được cung cấp trong dự án, vì vậy không cần cài Gradle riêng trong đa số trường hợp.

Không tự ý nâng cấp Java, Gradle hoặc Android Gradle Plugin khi chưa kiểm tra tính tương thích.

---

### 8.9. Bật công nghệ ảo hóa (Virtualization)

Để Android Emulator hoạt động hiệu quả, máy tính cần hỗ trợ tăng tốc ảo hóa phần cứng.

#### Bước 1: Kiểm tra Virtualization

Nhấn:

```text
Ctrl + Shift + Esc
```

Mở Task Manager → Performance → CPU.

Kiểm tra:

```text
Virtualization: Enabled
```

Nếu hiển thị Disabled, cần bật công nghệ ảo hóa.

#### Bước 2: Bật Virtualization trong BIOS/UEFI

1. Khởi động lại máy tính.
2. Truy cập BIOS/UEFI bằng phím phù hợp với thiết bị.
3. Tìm mục Intel Virtualization Technology, Intel VT-x, AMD-V hoặc SVM Mode.
4. Chuyển sang Enabled.
5. Lưu cấu hình và khởi động lại Windows.

#### Bước 3: Bật Windows Hypervisor Platform

1. Tìm kiếm Turn Windows features on or off.
2. Bật Windows Hypervisor Platform nếu hệ thống hỗ trợ.
3. Nhấn OK.
4. Khởi động lại máy tính.

Kiểm tra khả năng tăng tốc máy ảo:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe" -accel-check
```

Nếu sử dụng Android SDK ở vị trí khác, thay đổi đường dẫn tương ứng.

---

### 8.10. Tạo máy ảo Android (Android Virtual Device)

#### Bước 1: Mở Device Manager

Trong Android Studio:

```text
Tools → Device Manager
```

Hoặc:

```text
More Actions → Virtual Device Manager
```

#### Bước 2: Tạo thiết bị mới

Chọn Create Device hoặc Add a new device → Create Virtual Device.

Lựa chọn cấu hình điện thoại:

- Pixel 6.
- Pixel 7.
- Pixel 8.

Có thể sử dụng thiết bị Pixel khác tùy cấu hình máy tính.

#### Bước 3: Chọn Android System Image

Ví dụ cấu hình:

| Thuộc tính | Giá trị đề xuất |
|---|---|
| System Image | Google APIs |
| Android Version | Android 14 hoặc Android 15 |
| API Level | 34 hoặc 35 |
| ABI trên PC Intel/AMD | x86_64 |
| ABI trên máy ARM | arm64-v8a |

Nhấn Download nếu System Image chưa được cài đặt.

System Image cần đáp ứng minSdk của ứng dụng.

#### Bước 4: Cấu hình máy ảo

Trong phần Additional Settings hoặc Advanced Settings, có thể thiết lập:

| Thành phần | Giá trị đề xuất |
|---|---|
| AVD Name | Object_Detection_AVD |
| CPU Cores | 4 |
| RAM | 4096 MB |
| Internal Storage | 8 GB |
| VM Heap | Automatic |
| Graphics | Automatic hoặc Hardware |
| Boot Option | Quick Boot |
| Device Orientation | Portrait |

Nếu máy tính có RAM thấp, có thể giảm RAM máy ảo xuống 2048 MB hoặc sử dụng điện thoại Android thật.

#### Bước 5: Cấu hình Camera

Trong phần cài đặt Camera của AVD:

| Camera | Thiết lập |
|---|---|
| Front Camera | Emulated hoặc Webcam |
| Back Camera | Webcam hoặc VirtualScene |

Nếu muốn sử dụng webcam máy tính để nhận diện vật thể thực tế, chọn Webcam0 hoặc webcam tương ứng nếu tùy chọn này khả dụng.

VirtualScene được sử dụng để mô phỏng môi trường camera trong máy ảo.

Cần cấp quyền camera cho Android Emulator trong Windows nếu sử dụng webcam thật.

#### Bước 6: Khởi động máy ảo

Nhấn Finish để tạo thiết bị.

Trong Device Manager, nhấn nút Start để khởi động máy ảo.

Kiểm tra bằng PowerShell:

```powershell
flutter emulators
```

Danh sách máy ảo sẽ được hiển thị.

Có thể khởi động trực tiếp bằng:

```powershell
flutter emulators --launch Object_Detection_AVD
```

Thay Object_Detection_AVD bằng Emulator ID thực tế.

Kiểm tra thiết bị đã kết nối:

```powershell
flutter devices
```

Hoặc:

```powershell
adb devices
```

Lưu ý: Máy ảo có thể không hỗ trợ đầy đủ thư viện native TensorFlow Lite hoặc có hiệu năng camera khác thiết bị thật. Nên sử dụng điện thoại Android thật để đánh giá chính xác khả năng nhận diện vật thể.

---

### 8.11. Kết nối điện thoại Android thật

#### Bước 1: Bật Developer Options

Trên điện thoại Android:

1. Mở Settings.
2. Chọn About Phone.
3. Tìm Build Number.
4. Nhấn Build Number 7 lần.
5. Xác nhận mã PIN nếu được yêu cầu.

Tên và vị trí các mục có thể khác nhau tùy hãng điện thoại.

#### Bước 2: Bật USB Debugging

Mở:

```text
Settings → Developer Options → USB Debugging
```

Chuyển USB Debugging sang Enabled.

#### Bước 3: Kết nối điện thoại

Sử dụng cáp USB có hỗ trợ truyền dữ liệu để kết nối với máy tính.

Chọn Allow USB Debugging trên điện thoại khi được yêu cầu.

Nếu Windows không nhận thiết bị, cài USB Driver tương ứng với hãng điện thoại.

#### Bước 4: Kiểm tra kết nối

```powershell
adb devices
```

Thiết bị cần xuất hiện với trạng thái device, không phải unauthorized hoặc offline.

Tiếp tục kiểm tra:

```powershell
flutter devices
```

#### Bước 5: Chạy ứng dụng

```powershell
flutter run
```

Nếu có nhiều thiết bị kết nối:

```powershell
flutter run -d DEVICE_ID
```

Thay DEVICE_ID bằng ID lấy từ flutter devices.

---

### 8.12. Clone mã nguồn dự án

Mở PowerShell tại thư mục muốn lưu dự án.

Ví dụ:

```powershell
cd D:\HUTECH\Mobile
```

Clone Repository:

```powershell
git clone https://github.com/TrieuKy/-Mobile-Android-Object-Sanner-system.git
```

Di chuyển vào thư mục dự án:

```powershell
cd ./-Mobile-Android-Object-Sanner-system
```

Mở bằng Visual Studio Code:

```powershell
code .
```

Kiểm tra nhánh Git:

```powershell
git branch
```

Kiểm tra trạng thái:

```powershell
git status
```

---

### 8.13. Cài đặt các thư viện Flutter (Dependencies)

Các thư viện được khai báo trong file pubspec.yaml.

#### A. Flutter SDK

```yaml
flutter:
  sdk: flutter
```

Cung cấp framework chính để phát triển ứng dụng, quản lý giao diện, widget và vòng đời ứng dụng.

Được cung cấp sẵn trong Flutter SDK.

#### B. material_ui

```yaml
material_ui: ^1.13.0
```

Package giao diện được khai báo trong dự án.

Tài liệu:

https://pub.dev/packages/material_ui

#### C. cupertino_icons

```yaml
cupertino_icons: ^1.0.8
```

Cung cấp bộ biểu tượng Cupertino cho giao diện Flutter.

Tài liệu:

https://pub.dev/packages/cupertino_icons

#### D. camera

```yaml
camera: ^0.12.2
```

Thư viện hỗ trợ:

- Truy cập camera trước và camera sau.
- Khởi tạo CameraController.
- Hiển thị Camera Preview.
- Thu nhận luồng CameraImage.
- Quản lý hoạt động camera.
- Cung cấp dữ liệu khung hình cho hệ thống AI.

Tài liệu:

https://pub.dev/packages/camera

#### E. tflite_flutter

```yaml
tflite_flutter: ^0.12.1
```

Thư viện tích hợp TensorFlow Lite vào Flutter.

Chức năng:

- Đọc mô hình định dạng .tflite.
- Khởi tạo Interpreter.
- Chuẩn bị Input Tensor.
- Thực hiện AI Inference.
- Đọc Output Tensor.
- Cung cấp kết quả cho quá trình hậu xử lý nhận diện vật thể.

Tài liệu:

https://pub.dev/packages/tflite_flutter

Dự án sử dụng dependency override:

```yaml
dependency_overrides:
  tflite_flutter:
    path: third_party/tflite_flutter
```

Điều này có nghĩa là Flutter ưu tiên sử dụng phiên bản thư viện nằm trong thư mục cục bộ:

```text
third_party/tflite_flutter/
```

Thay vì chỉ sử dụng phiên bản được tải từ pub.dev.

Không xóa hoặc thay thế cấu hình này nếu chưa kiểm tra các thay đổi trong thư viện cục bộ.

#### F. image

```yaml
image: ^4.13.1
```

Thư viện hỗ trợ xử lý hình ảnh.

Các khả năng có thể sử dụng trong hệ thống nhận diện:

- Thay đổi kích thước hình ảnh.
- Chuyển đổi định dạng ảnh.
- Xử lý dữ liệu pixel.
- Chuẩn bị dữ liệu hình ảnh đầu vào.
- Chuẩn hóa khung hình theo yêu cầu mô hình AI.

Tài liệu:

https://pub.dev/packages/image

#### G. flutter_test

```yaml
flutter_test:
  sdk: flutter
```

Thư viện kiểm thử được tích hợp trong Flutter SDK.

Hỗ trợ:

- Unit Test.
- Widget Test.
- Kiểm tra trạng thái giao diện.
- Kiểm tra hành vi widget.

#### H. flutter_lints

```yaml
flutter_lints: ^6.0.0
```

Cung cấp các quy tắc phân tích và kiểm tra chất lượng mã nguồn Dart/Flutter.

Tài liệu:

https://pub.dev/packages/flutter_lints

#### Tổng hợp Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter

  material_ui: ^1.13.0
  cupertino_icons: ^1.0.8
  camera: ^0.12.2
  tflite_flutter: ^0.12.1
  image: ^4.13.1

dev_dependencies:
  flutter_test:
    sdk: flutter

  flutter_lints: ^6.0.0

dependency_overrides:
  tflite_flutter:
    path: third_party/tflite_flutter
```

---

### 8.14. Tải và kiểm tra thư viện

Tại thư mục gốc dự án, thực hiện:

```powershell
flutter pub get
```

Flutter sẽ đọc pubspec.yaml, sử dụng các thư viện đã khai báo và giải quyết các dependency phụ thuộc.

Không cần cài đặt thủ công từng thư viện khi clone Repository.

Kiểm tra cây dependency:

```powershell
flutter pub deps
```

Kiểm tra các thư viện có phiên bản mới:

```powershell
flutter pub outdated
```

Không sử dụng flutter pub upgrade một cách tùy ý vì có thể thay đổi phiên bản và gây lỗi tương thích.

Nên giữ file pubspec.lock của Repository để đảm bảo tính nhất quán giữa các môi trường phát triển.

#### Kiểm tra TensorFlow Lite cục bộ

```powershell
Test-Path .\third_party\tflite_flutter\pubspec.yaml
```

Kết quả mong đợi:

```text
True
```

Nếu kết quả là False, cần khôi phục thư viện cục bộ từ mã nguồn dự án trước khi thực hiện flutter pub get.

Nếu thư viện được quản lý dưới dạng Git Submodule, thực hiện:

```powershell
git submodule update --init --recursive
```

---

### 8.15. Cài đặt mô hình AI EfficientDet-Lite0

Dự án khai báo sử dụng các tài nguyên mô hình TensorFlow Lite sau:

```text
assets/
├── models/
│   ├── efficientdet_lite0.tflite
│   ├── efficientdet_lite0_detection.tflite
│   ├── labels.txt
│   └── labels_detection.txt
└── images/
```

#### Ý nghĩa các file

| File | Chức năng |
|---|---|
| efficientdet_lite0.tflite | Tài nguyên mô hình AI |
| efficientdet_lite0_detection.tflite | Tài nguyên mô hình Object Detection |
| labels.txt | Danh sách nhãn vật thể |
| labels_detection.txt | Danh sách nhãn tương ứng cho nhận diện |

#### Khai báo Assets

Kiểm tra file pubspec.yaml:

```yaml
flutter:
  uses-material-design: true

  assets:
    - assets/models/efficientdet_lite0.tflite
    - assets/models/labels.txt
    - assets/models/efficientdet_lite0_detection.tflite
    - assets/models/labels_detection.txt
    - assets/images/
```

Các model và label cần được đặt đúng vị trí, đúng tên file và tương thích với nhau.

Kiểm tra bằng PowerShell:

```powershell
Get-ChildItem .\assets\models\
```

Kiểm tra từng file:

```powershell
Test-Path .\assets\models\efficientdet_lite0.tflite
Test-Path .\assets\models\efficientdet_lite0_detection.tflite
Test-Path .\assets\models\labels.txt
Test-Path .\assets\models\labels_detection.txt
Test-Path .\assets\images\
```

Tất cả đường dẫn được khai báo cần tồn tại.

Nếu các file đã được cung cấp đầy đủ trong Repository thì không cần tải lại mô hình AI.

Không cần cài đặt Python, TensorFlow Python, CUDA, cuDNN hoặc PyTorch để chạy ứng dụng Flutter sử dụng mô hình TensorFlow Lite đã được huấn luyện sẵn.

---

### 8.16. Cấu hình quyền Camera trên Android

Mở file:

```text
android/app/src/main/AndroidManifest.xml
```

Kiểm tra khai báo quyền camera trong manifest:

```xml
<uses-permission android:name="android.permission.CAMERA" />
```

Khai báo tính năng camera nếu cần:

```xml
<uses-feature
    android:name="android.hardware.camera"
    android:required="true" />
```

Các khai báo này phải nằm bên trong thẻ manifest và bên ngoài thẻ application.

Khi khởi động ứng dụng lần đầu, người dùng cần cấp quyền truy cập camera.

Nếu trước đó đã từ chối quyền truy cập, có thể mở:

```text
Settings → Apps → Object Detection App → Permissions → Camera
```

Chọn Allow while using the app.

Tên hiển thị ứng dụng có thể khác tùy cấu hình Android.

---

### 8.17. Kiểm tra toàn bộ môi trường

Thực hiện lần lượt:

```powershell
git --version
flutter --version
dart --version
flutter doctor -v
adb version
flutter devices
flutter pub get
flutter analyze
```

Các thành phần quan trọng đối với dự án Android gồm:

- Flutter SDK.
- Dart SDK tương thích.
- Android toolchain.
- Android SDK Licenses.
- Android Studio.
- Thiết bị Android thật hoặc máy ảo.
- Các package dependencies.
- Thư viện TensorFlow Lite cục bộ.
- Các file model và label.

Không bắt buộc cài Microsoft Visual Studio hoặc cấu hình Chrome nếu chỉ phát triển và build ứng dụng Android.

---

### 8.18. Chạy ứng dụng ở chế độ Debug

**Bước 1:** Khởi động Android Emulator hoặc kết nối điện thoại Android.

**Bước 2:** Kiểm tra thiết bị.

```powershell
flutter devices
```

**Bước 3:** Tải dependencies.

```powershell
flutter pub get
```

**Bước 4:** Chạy ứng dụng.

```powershell
flutter run
```

Hoặc chỉ định thiết bị:

```powershell
flutter run -d DEVICE_ID
```

Có thể chạy bằng VS Code thông qua phím F5 sau khi chọn thiết bị phù hợp.

#### Các lệnh trong Flutter Run

| Phím | Chức năng |
|---|---|
| r | Hot Reload |
| R | Hot Restart |
| h | Hiển thị trợ giúp |
| q | Dừng ứng dụng |

Sau khi ứng dụng khởi động, cấp quyền camera và kiểm tra khả năng nhận diện vật thể.

---

### 8.19. Chạy ứng dụng ở chế độ Profile và Release

#### Profile Mode

```powershell
flutter run --profile
```

Sử dụng để đánh giá hiệu năng, thời gian xử lý hình ảnh và độ mượt của giao diện.

#### Release Mode

```powershell
flutter run --release
```

Sử dụng để kiểm tra ứng dụng với cấu hình tối ưu hóa dành cho triển khai thực tế.

Nên thực hiện Profile Mode và Release Mode trên điện thoại Android thật.

---

### 8.20. Build file APK

#### Build Debug APK

```powershell
flutter build apk --debug
```

File APK:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

#### Build Release APK

```powershell
flutter build apk --release
```

File APK:

```text
build/app/outputs/flutter-apk/app-release.apk
```

#### Build APK theo kiến trúc CPU

```powershell
flutter build apk --split-per-abi
```

Các APK có thể được tạo:

```text
app-armeabi-v7a-release.apk
app-arm64-v8a-release.apk
app-x86_64-release.apk
```

Kiến trúc thực tế được hỗ trợ còn phụ thuộc vào các thư viện native của dự án.

#### Build Android App Bundle

```powershell
flutter build appbundle --release
```

Đường dẫn mặc định:

```text
build/app/outputs/bundle/release/app-release.aab
```

Để phát hành chính thức, cần cấu hình ký ứng dụng Release bằng khóa phù hợp. Không upload keystore, mật khẩu hoặc thông tin ký bí mật lên GitHub.

---

### 8.21. Cài đặt APK lên điện thoại

Kết nối điện thoại qua USB và bật USB Debugging.

Kiểm tra:

```powershell
adb devices
```

Cài APK:

```powershell
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Hoặc sử dụng:

```powershell
flutter install
```

Có thể sao chép APK vào điện thoại để cài đặt thủ công nếu thiết bị cho phép cài ứng dụng từ nguồn tương ứng.

---

### 8.22. Kiểm thử ứng dụng

#### Static Analysis

```powershell
flutter analyze
```

#### Kiểm thử toàn bộ

```powershell
flutter test
```

#### Kiểm thử Widget

```powershell
flutter test test/widget_test.dart
```

#### Kiểm thử và thu thập Coverage

```powershell
flutter test --coverage
```

Kết quả Coverage:

```text
coverage/lcov.info
```

#### Theo dõi Log

```powershell
flutter logs
```

Hoặc:

```powershell
adb logcat
```

Kiểm tra chi tiết các chức năng:

- Khởi tạo camera.
- Khởi tạo AI Interpreter.
- Hiển thị Camera Preview.
- Nhận diện vật thể.
- Bounding Box.
- Confidence Score.
- Inference Time.
- Tạm dừng và tiếp tục nhận diện.
- Quản lý vòng đời camera.
- Độ ổn định của ứng dụng.

---

### 8.23. Xử lý các lỗi thường gặp (Troubleshooting)

#### Lỗi 1: Flutter is not recognized

Nguyên nhân: Chưa thêm Flutter SDK vào PATH.

Khắc phục: Thêm thư mục flutter/bin vào PATH và khởi động lại Terminal.

#### Lỗi 2: Unable to locate Android SDK

Cấu hình lại đường dẫn:

```powershell
flutter config --android-sdk "$env:LOCALAPPDATA\Android\Sdk"
```

#### Lỗi 3: Android SDK Command-line Tools missing

Mở:

```text
Android Studio → SDK Manager → SDK Tools
```

Cài đặt Android SDK Command-line Tools (latest).

#### Lỗi 4: Android license status unknown

```powershell
flutter doctor --android-licenses
```

#### Lỗi 5: No devices found

```powershell
flutter devices
adb devices
flutter emulators
```

Kiểm tra máy ảo đã khởi động hoặc điện thoại đã bật USB Debugging.

#### Lỗi 6: ADB unauthorized

Kiểm tra và xác nhận yêu cầu USB Debugging trên điện thoại.

Khởi động lại ADB nếu cần:

```powershell
adb kill-server
adb start-server
adb devices
```

#### Lỗi 7: Version solving failed

Kiểm tra phiên bản Flutter và Dart:

```powershell
flutter --version
dart --version
flutter pub get
```

Đảm bảo SDK và dependencies tương thích với pubspec.yaml.

#### Lỗi 8: Unable to load asset

Kiểm tra:

- Đường dẫn assets.
- Tên file model.
- Tên file labels.
- Khai báo trong pubspec.yaml.
- Sự tồn tại của các file tài nguyên.

Thực hiện lại:

```powershell
flutter clean
flutter pub get
flutter run
```

#### Lỗi 9: TensorFlow Lite library not found

Kiểm tra thư viện cục bộ:

```powershell
Test-Path .\third_party\tflite_flutter\pubspec.yaml
```

Kiểm tra dependency override và khả năng tương thích giữa thư viện native với ABI của thiết bị.

Thử chạy trên điện thoại Android thật nếu lỗi chỉ xuất hiện trên máy ảo.

#### Lỗi 10: Camera Permission Denied

Mở Settings → Apps → Permissions → Camera và cấp quyền cho ứng dụng.

#### Lỗi 11: Camera Preview hiển thị màn hình đen

Kiểm tra:

- Quyền truy cập camera.
- Cấu hình camera của AVD.
- Quyền truy cập webcam trên Windows.
- Camera có đang được ứng dụng khác sử dụng không.
- Trạng thái khởi tạo CameraController.

Thử khởi động lại thiết bị hoặc sử dụng điện thoại thật.

#### Lỗi 12: Gradle Build Failed

Kiểm tra:

- JDK.
- Gradle Wrapper.
- Android Gradle Plugin.
- Android SDK.
- NDK nếu được yêu cầu.
- Kết nối Internet.
- Nội dung thông báo lỗi cụ thể.

Có thể thử làm sạch build:

```powershell
flutter clean
flutter pub get
flutter build apk --debug
```

#### Lỗi 13: Android Emulator chạy chậm

- Kiểm tra Virtualization đã được bật.
- Kiểm tra Windows Hypervisor Platform.
- Giảm độ phân giải máy ảo.
- Giảm RAM nếu máy tính thiếu bộ nhớ.
- Đóng các phần mềm không cần thiết.
- Kiểm tra Graphics Acceleration.
- Ưu tiên sử dụng SSD.
- Chuyển sang điện thoại Android thật nếu cần.

---

### 8.24. Quick Start

Đối với máy tính đã cài đặt đầy đủ môi trường phát triển:

```powershell
git clone https://github.com/TrieuKy/-Mobile-Android-Object-Sanner-system.git

cd ./-Mobile-Android-Object-Sanner-system

flutter doctor -v

flutter pub get

flutter emulators

flutter devices

flutter run
```

Build APK:

```powershell
flutter build apk --release
```

Kiểm thử:

```powershell
flutter analyze
flutter test
```

---

### 8.25. Tài liệu tham khảo

- Flutter Documentation: https://docs.flutter.dev/
- Dart Documentation: https://dart.dev/
- Android Developers: https://developer.android.com/
- Android Development Setup: https://docs.flutter.dev/platform-integration/android/setup
- Android Virtual Devices: https://developer.android.com/studio/run/managing-avds
- Emulator Acceleration: https://developer.android.com/studio/run/emulator-acceleration
- Flutter Packages: https://pub.dev/
- TensorFlow Lite: https://ai.google.dev/edge/litert
- Git Documentation: https://git-scm.com/doc
- GitHub Documentation: https://docs.github.com/
