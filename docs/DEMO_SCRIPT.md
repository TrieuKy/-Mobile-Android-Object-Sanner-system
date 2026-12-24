# Kịch bản Demo Đồ án — English Vision 6 (v3.0)

**Thời lượng gợi ý**: 5–7 phút  
**Chuẩn bị trước khi trình bày**:
1. Khởi động Backend FastAPI + YOLO11n: `.\backend\run_dev.ps1` (hoặc `docker compose up --build` khi dùng PostgreSQL 16).
2. Mở sẵn tab Swagger `http://localhost:8000/docs` để chứng minh hệ thống API chuẩn RESTful & OpenAPI.
3. Chuẩn bị 3–4 đồ vật thật trên bàn (chai nước `bottle`, quyển sách `book`, cốc `cup`, chuột/bàn phím `mouse`/`keyboard`, ba lô `backpack`) và điện thoại Android cài sẵn APK **English Vision 6** (cùng Wi-Fi với máy chạy Backend).

---

## Phần 1 — Giới thiệu kiến trúc & Tài khoản (1 phút)
1. Mở màn hình Đăng nhập (`AuthScreen`): nhấn **Cấu hình Server API** → bấm **Kiểm tra** hiện `Kết nối thành công tới Backend!`.
2. Đăng ký tài khoản học sinh mới (VD: `minh_6a`) — nhấn mạnh tính an toàn học sinh (không yêu cầu tên thật, email, vị trí hay ảnh khuôn mặt; mật khẩu băm Argon2id, xác thực JWT + Refresh Token).

## Phần 2 — Điểm nhấn chính: Camera Android + YOLO đa vật thể (2 phút)
1. Tại **Trang chủ**, giới thiệu thẻ **Gợi ý học hôm nay (`FR17`)**, **Mục tiêu ngày**, và **Nhiệm vụ săn đồ vật (`SCAN-05`)**.
2. Chuyển sang tab **Quét AI**:
   - **Quét trực tiếp đa vật thể (`SCAN-01`)**: Đưa camera quét đồng thời 2–3 đồ vật (chai nước + quyển sách + cốc) → YOLO11n vẽ nhiều bounding box cùng lúc (~40ms suy luận trên server).
   - **Chạm khung vật thể → Học từ (`FR04/FR05/FR06`)**: Chạm khung `Bottle` → mở `VocabularyBottomSheet` (IPA `/ˈbɒt.əl/`, nghĩa *Cái chai*, câu ví dụ lớp 6), bấm nghe phát âm TTS, bấm **Lưu & Đánh dấu**.
   - **Chứng minh an toàn dữ liệu (`AT-07`)**: Đưa camera vào vật thể ngoài chương trình (như `person` hoặc `wine glass`) → hệ thống báo rõ *"chưa có bài học tiếng Anh lớp 6"*, không bịa nghĩa sai.
   - **Học nhóm đa vật thể (`SCAN-07`)**: Bấm nút **"Tạo bộ ôn tập nhóm (N từ)"** → tự gộp nhãn trùng thành danh sách & Flashcard nhóm.
   - **Chế độ Chụp ảnh nét (`SCAN-03`) & Chọn ảnh thư viện (`SCAN-04`)**: Chụp ảnh đóng băng và chạm lần lượt từng vật thể.
   - **Chuyển mô hình (`SCAN-08` / `SCAN-09`)**: Mở menu góc phải giới thiệu 3 engine (`YOLO11 Server`, `YOLO11 TFLite On-Device`, `EfficientDet Legacy Baseline`).

## Phần 3 — Học tập toàn diện, Trò chơi & Luyện nói STT (1.5 phút)
1. Vào chủ đề **My School** → mở **Flashcard** (minh chứng học tốt khi không cần camera / chế độ ngoại tuyến).
2. Mở **Trò chơi & Luyện nói (`FR12` & `FR10`)**:
   - Thử nhanh **Nghe đoán từ** (TTS) hoặc **Nối hình & chữ** hoặc **Hoàn thành câu**.
   - Mở **Luyện nói (STT)**: nghe từ mẫu → bấm micro đọc `"Book"` → hệ thống đối chiếu văn bản nhận dạng (nhấn mạnh không bịa điểm % phát âm và không lưu âm thanh thô).
3. Làm nhanh bài **Trắc nghiệm (`FR08`)** → xem phản hồi đúng/sai + giải thích + cộng điểm (+10đ/câu đúng lần đầu, chấm điểm phía server).

## Phần 4 — Ôn tập thông minh, Tiến độ & Quản trị Giáo viên (1 phút)
1. Tab **Ôn tập (`FR11`)**: các từ làm sai/đến hạn tự xếp vào hàng đợi giãn cách.
2. Tab **Tiến độ (`FR09`, `FR14`, `FR15`)**: xem thống kê, huy hiệu, lịch sử quét, nút **Đồng bộ gói ngoại tuyến**, và nút **Xóa tài khoản & toàn bộ dữ liệu**.
3. Đăng nhập tài khoản giáo viên `admin_ev6` / `AdminEV6@2026` → mở **Bảng điều khiển Giáo viên (`FR16`)** để demo thống kê lớp học, thêm từ vựng mới và bật/tắt kiểm duyệt nhãn YOLO trực tiếp.
