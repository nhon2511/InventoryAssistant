# TASK-06C1 — Camera & Permission Validation

Ngày 04/12/2026 (Asia/Saigon). Baseline `0a64ef5`, bản sửa `314085c`
trên `codex/production-validation-02`. Phạm vi camera của backlog A07.

## Rà soát và sửa lỗi

- `android/app/src/main/AndroidManifest.xml` khai báo
  `android.permission.CAMERA`. Android xin quyền runtime qua
  `mobile_scanner` 6.0.11 khi mở camera. Plugin trả cùng mã
  `permissionDenied` cho cả hai mức từ chối. Giao diện cho thử lại và
  mở cài đặt ứng dụng khi cần cấp lại quyền.
- Trên Web, plugin xin quyền qua `getUserMedia` trên HTTPS hoặc localhost.
  Giao diện hướng dẫn vào cài đặt quyền của trang khi trình duyệt chặn
  camera. Luồng nhập tay vẫn có thể sử dụng khi camera không mở được.
- `lib/features/inbound/presentation/widgets/batch_scan_screen.dart`
  từng coi camera đã bật khi `start()` trả về dù plugin báo lỗi qua state.
  `lib/core/widgets/scanner_camera_session.dart` đọc `isRunning`, cho thử
  lại khi khởi tạo thất bại và tuần tự hóa việc mở, dừng, giải phóng camera.
- Batch và `lib/features/inbound/presentation/widgets/camera_scan_dialog.dart`
  dùng controller tự cấp nên nhận lifecycle qua session chung. Camera
  dừng khi chạy nền, mở lại nếu phiên vẫn được yêu cầu, và được giải phóng
  khi đóng màn hình. Batch dừng camera trước khi chuyển sang luồng quét khác.
  Route `/pick-verify/:orderId` chỉ được rà source vì chưa thấy caller truyền
  danh sách lấy hàng cho luồng này.

## Kết quả kiểm thử

| Môi trường | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Flutter tự động | **PASS** | 4/4 ca với controller giả trong `test/core/widgets/scanner_camera_session_test.dart`. Kiểm từ chối quyền, lỗi camera không khả dụng và thử lại, background/resume, đóng khi đang khởi tạo. Analyze các file liên quan đạt. |
| Android emulator `medium_phone`, API 36 | **PASS** | APK debug chạy hai widget thật trong app smoke test không kết nối backend. Quan sát hộp thoại quyền Android, từ chối lần đầu và lần hai, cờ `USER_FIXED`, thử lại khi hệ thống không hỏi nữa, cấp quyền trong Settings rồi mở lại, và cấp trực tiếp qua hộp thoại quyền. |
| Android emulator, preview và lifecycle | **PASS** | Preview batch hiển thị cảnh của camera ảo Android. `dumpsys media.camera` xác nhận ứng dụng giữ camera khi mở, giải phóng khi về Home, mở lại khi resume, giải phóng khi bấm Tắt camera, rời màn batch và đóng hộp thoại. |
| Flutter test trên Chrome | **BLOCKED** | Runner dừng ở bước tải file test, không có kết quả assertion. |
| Camera trên Web HTTPS và Android vật lý | **NOT TESTED** | Web đã rà implementation. Chưa quan sát hộp thoại quyền, preview hoặc lifecycle camera trong trình duyệt và trên máy Android thật. |
| Camera mất thiết bị ngoài thực tế | **NOT TESTED** | Có kết quả từ controller giả cho trạng thái không khả dụng. Android emulator đã xác minh phục hồi khi cấp lại quyền. |

Lần thử đầu trên bản sao AVD bị Android System UI ANR. Kiểm thử native đạt
trên `medium_phone` đang chạy với APK smoke test được cài tạm. Camera
ảo đi qua Android Camera Service. Không dùng nhãn Barcode/QR, dữ liệu kho
hay tài nguyên production.

## Điểm dừng

Dừng ở TASK-06C1. Phần còn lại của camera là QA Web HTTPS và Android
vật lý theo A07. Chưa bắt đầu TASK-06C2.
