# English Vision 6 (v3.0) — Kiến trúc, Đặc tả API & Hướng dẫn chạy

Ứng dụng Android học tiếng Anh lớp 6 tích hợp **Camera đa chế độ + AI nhận diện đa vật thể YOLO11** kết nối **Backend FastAPI REST API + PostgreSQL**.

---

## 1. Kiến trúc tổng thể
- **Mobile App (Flutter Android)**:
  - Quản lý trạng thái: `flutter_riverpod`
  - Gọi API: `dio` + `Bearer JWT` + tự động làm mới `refresh_token` khi `401`
  - Camera & AI: kế thừa `CameraService` + `FrameController`; triển khai giao diện `DetectionEngine` gồm:
    - `RemoteYoloEngine` (chính): gửi ảnh/frame JPEG nén đến `POST /api/v1/detections/images`
    - `LocalYoloEngine` (`SCAN-08`): chạy YOLO TFLite trên thiết bị với parser độc lập `YoloTfliteParser` (letterbox, float32, decode `[84, N]`/`[N, 84]` + IoU NMS, tách biệt hoàn toàn với EfficientDet — `AT-08`)
    - `EfficientDetEngine` (kế thừa từ dự án gốc): giữ lại làm baseline so sánh (`SCAN-09`)
  - Giao diện tương tác: `BoundingBoxOverlay` chuẩn hóa tọa độ theo tỷ lệ màn hình (`CoordinateMapper`), chạm chọn từng khung mở `VocabularyBottomSheet`, hỗ trợ tạo bộ ôn tập nhóm từ nhiều vật thể (`SCAN-07`).
  - Luyện nói STT (`FR10`) & Trò chơi mở rộng (`FR12`): `SpeakingPracticeScreen` (so khớp từ nhận dạng, không giả lập % điểm phát âm) và `GamesHubScreen` (*Nghe đoán từ*, *Nối hình & chữ*, *Hoàn thành câu*).
  - Cá nhân hóa & Quản trị (`FR17`, `FR16`): Thẻ gợi ý học hôm nay trên Trang chủ và `AdminDashboardScreen` cho tài khoản `admin_ev6` (thống kê, CRUD từ vựng, kiểm duyệt ánh xạ nhãn YOLO).
  - Phát âm TTS: ưu tiên audio `.mp3` từ `POST /api/v1/speech/tts`, tự động fallback sang `flutter_tts` trên thiết bị.
  - Ngoại tuyến & Đồng bộ (`NFR04`, `SCAN-08`): cache toàn bộ gói `OfflineBundle` (chủ đề, từ vựng, bảng nhãn YOLO) + hàng đợi `PendingOfflineScan` tự động gửi lại khi có mạng.
- **Backend (`backend/`)**:
  - `FastAPI` modular monolith (`/api/v1`) + `SQLAlchemy 2.0` + `Alembic` migrations
  - `PostgreSQL 16` (Docker Compose) — hỗ trợ SQLite cục bộ khi phát triển nhanh không cần Docker
  - Bảo mật: `Argon2id`, JWT ngắn hạn, Refresh Token xoay vòng/thu hồi được, rate limit trượt, `X-Request-ID`, xóa tài khoản cascade (`DELETE /api/v1/users/me`), **không lưu ảnh camera thô**.
  - AI: `Ultralytics YOLO11n` (`ai_models/yolo11n.pt`) + bảng đối chiếu `ai_models/manifest.json`.

---

## 2. Kết quả đo sơ bộ YOLO11n trên ảnh mẫu (CPU máy phát triển)

| Ảnh mẫu | Vật thể YOLO11n phát hiện | Độ tin cậy | Ánh xạ từ vựng lớp 6 | Độ trễ suy luận |
| :--- | :--- | :---: | :--- | :---: |
| `assets/images/test_objects.jpg` | `mouse`, `keyboard` | 85.2%, 57.1% | `Mouse` (Chuột máy tính), `Keyboard` (Bàn phím) — *My School* | ~40.3 ms |
| `assets/images/test_animal.jpg` | `dog` | 94.2% | `Dog` (Con chó) — *Animals* | ~40.2 ms |
| `assets/images/test_person.jpg` | `person` | 94.5% | `supported: false` (chặn chụp người theo chính sách an toàn học sinh) | ~40.2 ms |

> Mục tiêu hiệu năng NFR01: `p95 <= 3000 ms`. Suy luận CPU đo thực tế ~40 ms/ảnh, đủ dư địa cho truyền mạng LAN/Wi-Fi.

---

## 3. Hướng dẫn cài đặt và chạy

### Cách A — Chạy Backend + PostgreSQL bằng Docker Compose (Khuyến nghị)
```bash
docker compose up --build
```
- Swagger / OpenAPI: `http://localhost:8000/docs`
- Health check: `http://localhost:8000/health`

### Cách B — Chạy Backend cục bộ không cần Docker (Windows PowerShell)
```powershell
cd backend
.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
```
- Tự động tạo và nạp sẵn **6 chủ đề, 68 từ vựng lớp 6 (có biểu tượng minh họa trực quan, 40+ từ quét được qua COCO/YOLO), ~272 câu hỏi trắc nghiệm & trò chơi (4 dạng), 6 nhiệm vụ săn đồ vật và 5 huy hiệu**.
- Tài khoản quản trị học liệu mẫu: `admin_ev6` / `AdminEV6@2026`.

### Chạy kiểm thử tự động & Benchmark Backend
```powershell
cd backend
.\.venv\Scripts\python.exe -m pytest -v
.\.venv\Scripts\python.exe scripts\benchmark_yolo.py
```
- Xuất mô hình YOLO TFLite cho chế độ ngoại tuyến (`SCAN-08`, cần môi trường có `tensorflow`/`onnx2tf`):
```powershell
cd backend
python scripts\export_yolo_tflite.py --weights ..\ai_models\yolo11n.pt --out ..\assets\models\yolo11n_float16.tflite
```
- Xem thêm báo cáo kiểm thử chi tiết tại [TEST_AND_BENCHMARK_REPORT.md](TEST_AND_BENCHMARK_REPORT.md) và kịch bản thuyết trình tại [DEMO_SCRIPT.md](DEMO_SCRIPT.md).

### Chạy ứng dụng Flutter trên Android
1. Cài gói và kiểm thử:
   ```powershell
   flutter pub get
   flutter analyze
   flutter test
   ```
2. Chạy trên **Android Emulator**:
   - Địa chỉ mặc định trong app là `http://10.0.2.2:8000` (tự trỏ về `localhost:8000` của máy tính).
   - Chạy: `flutter run`
3. Chạy trên **điện thoại Android thật**:
   - Đảm bảo điện thoại và máy tính dùng chung Wi-Fi.
   - Xem IP LAN máy tính bằng `ipconfig` (ví dụ `192.168.1.15`).
   - Tại màn hình Đăng nhập (hoặc tab Tiến độ → Cài đặt), chạm **Cấu hình Server API**, nhập `http://192.168.1.15:8000` và bấm **Kiểm tra**.
4. Đóng gói APK thử nghiệm:
   ```powershell
   flutter build apk --debug
   # hoặc bản release:
   flutter build apk --release
   ```
