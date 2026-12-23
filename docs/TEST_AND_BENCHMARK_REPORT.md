# Báo cáo Kiểm thử & Benchmark — English Vision 6 (v3.0)

**Ngày cập nhật**: 23/12/2026  
**Nhánh mã nguồn**: `feature/manh-tri`  
**Môi trường đo tự động**: Windows 11 x64, Flutter 3.50.2 / Dart 3.14.2, Python 3.14.8, Ultralytics YOLO11n (`yolo11n.pt`), FastAPI 0.168, SQLAlchemy 2.1, Alembic 1.20.

---

## 1. Benchmark hiệu năng YOLO11n (NFR01 — Mục tiêu p95 ≤ 3000 ms)

Kết quả chạy thực tế `backend/scripts/benchmark_yolo.py` (30 lượt suy luận trên CPU máy phát triển, đồng thời có tải nền):

| Ảnh kiểm thử | Vật thể YOLO11n phát hiện | Ánh xạ từ vựng lớp 6 | p50 (ms) | p95 (ms) |
| :--- | :--- | :--- | :---: | :---: |
| `assets/images/test_animal.jpg` | `dog` (0.94) | `Dog` (*Animals*) | 445.57 | 1633.97 |
| `assets/images/test_objects.jpg` | `mouse` (0.85), `keyboard` (0.57) | `Mouse`, `Keyboard` (*My School*) | 618.32 | 770.03 |
| `assets/images/test_person.jpg` | `person` (0.94) | `unmapped` (ẩn theo chính sách an toàn học sinh) | 451.67 | 674.70 |
| **Tổng hợp 30 lượt** | — | **100% khớp kỳ vọng (không bịa nhãn lạ)** | **462.21** | **1177.53** |

> **Nhận xét & Giới hạn ghi nhận (Mục 9)**:
> - Ở trạng thái ít tải nền, suy luận YOLO11n CPU đạt ~40 ms/ảnh; dưới tải nặng đồng thời đạt p95 = **1.18 giây**, thấp hơn nhiều so với ngưỡng mục tiêu **3.0 giây (NFR01)**.
> - Giới hạn cần ghi rõ: Tập COCO 80 phủ trực tiếp ~40 đồ vật quen thuộc lớp 6; các đồ dùng học tập nhỏ không có trong COCO (như *ruler, eraser, pencil*) được hỗ trợ đầy đủ qua Flashcard, Quiz, Trò chơi và Luyện nói STT.

---

## 2. Đối chiếu mô hình AI: EfficientDet Lite0 (Baseline) vs YOLO11n (v3.0)

| Tiêu chí | EfficientDet Lite0 (Dự án nguồn) | YOLO11n Server (`yolo11n-coco`) | YOLO11n On-Device (`SCAN-08`) |
| :--- | :--- | :--- | :--- |
| Input tensor | `320×320 uint8` resize méo tỷ lệ | `640×640 float32` letterbox | `640×640 float32` letterbox (`YoloTfliteParser`) |
| Output tensor | 4 tensor (`boxes/classes/scores/count`) | Ultralytics boxes + IoU NMS | 1 tensor (`[1, 84, 8400]` / `[1, 8400, 84]`) + IoU NMS riêng |
| Bộ nhãn | 90 slot (nhiều slot `???`) | COCO 80 sạch, ánh xạ PostgreSQL | COCO 80 sạch, tra từ `OfflineBundle` cache |
| Độ chính xác đa vật thể | Baseline thấp hơn trên vật nhỏ | Cao, hỗ trợ nhiều vật thể cùng khung | Cần chạy `export_yolo_tflite.py` để tạo file `.tflite` |
| Cách ly parser (`AT-08`) | `EfficientDetEngine` | `RemoteYoloEngine` | `LocalYoloEngine` (từ chối model 4-tensor) |

---

## 3. Ma trận kiểm thử tự động & tiêu chí nghiệm thu (`TC01–TC08`, `AT-01..AT-10`)

### 3.1. Bộ kiểm thử tự động
- **Backend Pytest (`backend/tests/test_api.py`)**: **8/8 PASSED**
  - Health & Model manifest (`GET /health`, `GET /api/v1/models`)
  - Auth lifecycle (Argon2id, 409 trùng tên, 401 sai mật khẩu, xoay vòng Refresh Token, chặn tái sử dụng token cũ, `DELETE /users/me` cascade)
  - Multi-object YOLO mapping, ngưỡng confidence (`AT-05`), lọc chủ đề (`SCAN-06`), 400 ảnh hỏng, 413 ảnh > 5 MB, ảnh không vật thể
  - Quiz grading không lộ `correct_answer`, chặn IDOR user khác (`403`), chống nộp lặp cộng điểm (idempotent)
  - Scans, Progress, Review queue, Camera Missions (`SCAN-05`) & Rewards tự động
  - Admin RBAC (`403` với student, `201/200/204` với admin) & giới hạn batch > 5 ảnh
  - Suy luận **YOLO11n thực tế** trên `test_objects.jpg`
  - Phase 2: `POST /speech/stt` (không bịa % phát âm), `sentence_fill` & `listening_choice` quiz, `GET /recommendations`, `GET /offline-bundle`, `GET /admin/stats` & `PATCH /admin/detection-labels/{id}`
- **Flutter Analyze**: **0 issues found**
- **Flutter Unit & Widget Tests**: **33/33 PASSED** (bao gồm `CoordinateMapper`, `FrameController`, `ImageUtils`, `DetectionResult`, `YoloTfliteParser` letterbox + NMS + từ chối EfficientDet 4-tensor `AT-08`, `TokenStorage` offline sync queue, và widget tests cho `AuthScreen`, `ScanScreen`, `VocabularyBottomSheet`, `SpeakingPracticeScreen`, `MatchingGameScreen`, `GroupStudyScreen`, `AdminDashboardScreen`).

### 3.2. Checklist nghiệm thu `TC01–TC08` & `AT-01..AT-10`

| Mã | Nội dung kiểm thử | Tự động | Ghi chú thực nghiệm máy thật |
| :--- | :--- | :---: | :--- |
| `TC01 / FR02` | Từ chối quyền camera không crash, mở được Flashcard / chọn ảnh | ✅ | Có UI hướng dẫn + nút mở Cài đặt + Flashcard |
| `TC02 / AT-02` | Quét ≥ 3 vật thể cùng khung, chạm chọn từng bbox | ✅ | Kiểm chứng hit-test ưu tiên khung nhỏ hơn khi chồng |
| `TC03 / AT-07` | Vật lạ / confidence thấp / nhãn chưa hỗ trợ | ✅ | Thông báo rõ *"chưa có bài học lớp 6"*, không bịa nghĩa |
| `TC04 / FR05-06` | Chi tiết từ + nghe phát âm TTS + xử lý thiếu giọng đọc | ✅ | Backend MP3 + fallback `flutter_tts` + thông báo lỗi rõ |
| `TC05 / FR08` | Chấm điểm trắc nghiệm (+10đ lần đầu, chống cộng lặp) | ✅ | Đã chứng minh bằng Pytest |
| `TC06 / FR09-15` | Lưu bền vững tiến độ & xóa tài khoản cascade | ✅ | Đã chứng minh bằng Pytest (`DELETE /users/me`) |
| `TC07 / FR10` | Luyện nói STT (đúng, từ chối micro, ồn, không giả lập % điểm) | ✅ | Đã chứng minh cả Backend & Widget test |
| `TC08 / AT-06` | Mất mạng / ngoại tuyến & đồng bộ hàng đợi | ✅ | Cache OfflineBundle + `PendingOfflineScan` queue |
| `AT-04` | Mapping bbox chuẩn tỷ lệ & xoay màn hình | ✅ | Unit test `CoordinateMapper` (`BoxFit.contain`/`cover`) |
| `AT-08` | Cách ly parser YOLO vs EfficientDet | ✅ | `YoloTfliteParser.validateYoloShapes` chặn 4-tensor |
| `AT-09` | Bảo vệ dữ liệu trẻ em (không lưu ảnh/âm thanh thô) | ✅ | Xác minh trong `learning.py` & `auth_screen.dart` |
| `AT-01 / AT-10` | Chạy ổn định trên 2 máy Android thật (10 phút quét) | ⏳ | Cần thực hiện thêm trên thiết bị Android vật lý khi demo |
