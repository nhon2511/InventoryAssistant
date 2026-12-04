# TASK-06D1 — Native OCR Recognition Validation

Ngày 04/12/2026 (Asia/Saigon). Baseline `d02fedc` trên
`codex/production-validation-02`. Ràng buộc kiểm thử cập nhật ở
`8776de7`, kết nối OCR ảnh Android ở `baaaea8`.

TASK-06H2 đã đưa các thư viện ML Kit cần thiết vào Android release.
Màn OCR vẫn đi qua stub trên Android. Bản sửa tại
`lib/core/services/image_ocr_platform_io.dart` dùng picker thư viện của
Android và bộ nhận diện Latin có sẵn trong ML Kit 16.0.1. Model Latin hỗ
trợ tiếng Việt và tiếng Anh. [Ngôn ngữ ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/languages)

`ocr_scan_screen.dart` giữ kết quả cũ khi hủy, ảnh rỗng hoặc lỗi và hiển
thị tiến trình nhận diện. Recognizer được đóng trong `finally`. Bản cache
ảnh bị loại bỏ được dọn ngay. Preview đang dùng được giải phóng khi thay
ảnh hoặc rời màn. Thêm `image_picker` 1.2.4, lockfile yêu cầu Flutter
3.47.0 trở lên. Kiểm với Flutter 3.47.1.

## Kết quả

| Môi trường | Trạng thái và bằng chứng |
| --- | --- |
| Flutter tự động | **PASS** 4 widget tests mock cho kết quả, lỗi, loading, picker bị hủy, ảnh không có chữ và giải phóng preview khi kết quả về sau khi đóng màn. Analyze sáu file liên quan đạt. |
| Android emulator `medium_phone` API 36, OCR từ thư viện | **PASS** APK debug dùng màn OCR thật, Android Photo Picker và ML Kit native. Ảnh rõ trả chính xác `Nhãn kiểm thử tiếng Việt`, `Lô: Đỏ-123 / A.07`, `HSD: 25/12/2027` và `LOT: AB-123`. |
| Android emulator, ảnh khó và lỗi | **PASS** Ảnh trắng, ảnh làm mờ Gaussian nặng và ảnh chỉ có hình trả thông báo không tìm thấy chữ. PNG hỏng trả thông báo lỗi nhận diện. Chọn lại ảnh rõ thành công. |
| Android emulator, trạng thái và tài nguyên | **PASS** Xác nhận có loading khi ML Kit xử lý và hủy Photo Picker giữ kết quả cũ. Kiểm cache bằng `run-as` xác nhận bản sao mới được xóa khi đóng màn bình thường. Ảnh trắng, mờ, không chữ và hỏng không để lại bản cache mới. |
| Android Photo Picker và hiển thị lặp trên emulator | **FAIL** Một lượt mở lại picker gặp lỗi `TopResumedActivityChangeItem` trong tiến trình hệ thống Photo Picker. Một lượt chọn lặp có log OCR thành công nhưng màn hình không cập nhật kịp để xác nhận bằng UI. Phiên khởi động lại cho phép hoàn tất kiểm tra ảnh và thoát màn. Cache cũ từ phiên bị gián đoạn được dọn khi gỡ APK test. |
| Flutter Web | **PASS** Build debug entry OCR. **NOT TESTED** Runtime Tesseract trong trình duyệt. |
| OCR từ camera Android | **NOT TESTED** Phạm vi Android hiện tại là thư viện ảnh. |
| OCR trên Android vật lý | **DEFERRED — PHYSICAL DEVICE TEST**. [Checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md) |

Dùng `medium_phone` đang chạy, ảnh synthetic và màn smoke riêng.
Các kết quả nhận diện không đi vào nghiệp vụ kho. Dừng tại TASK-06D1.
