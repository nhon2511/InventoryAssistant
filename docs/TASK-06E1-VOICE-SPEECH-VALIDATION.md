# TASK-06E1 — Voice Input & Speech Recognition Validation

04/12/2026 (Asia/Saigon). Baseline `d29dcdb` trên
`codex/production-validation-02`. Phạm vi backlog A12.

- `a078566` bổ sung query `android.speech.RecognitionService` trên
  Android 11+. Manifest đã khai báo `RECORD_AUDIO` và `INTERNET`.
  Android xin quyền qua plugin. Web dùng API của trình duyệt và quyền của
  origin. [Tài liệu speech_to_text 7.4.0](https://pub.dev/packages/speech_to_text/versions/7.4.0)
- `46a5634` quản lý một phiên đang hoạt động trong `speech_service.dart`
  và `voice_input_composer.dart`. Locale `vi-VN`, tối đa 30 giây nghe,
  ngưỡng ngừng nói 3 giây và khoảng chờ kết quả cuối sau khi dừng. Thiết
  bị có thể kết thúc phiên sớm hơn. Xử lý lỗi quyền, mạng, ngôn ngữ,
  im lặng và engine không khả dụng. Wrapper `voice_input_service.dart`
  không có caller trong app hiện tại.
- Dừng để giữ văn bản nhận được, hủy để quay lại nội dung trước phiên.
  Hủy khi app chạy nền hoặc rời màn. Sau resume phải chủ động mở micro.
  Kết quả điền vào ô có thể chỉnh sửa. Việc gửi vẫn cần thao tác riêng.

## Kết quả

| Môi trường | Trạng thái và bằng chứng |
| --- | --- |
| Flutter mock / MethodChannel | **PASS** 12 ca mục tiêu và analyze 5 file. Kiểm truyền `vi-VN`, quyền, lỗi mạng, engine/locale không sẵn sàng, timeout, lỗi im lặng, stop/final, cancel, callback muộn, route, background và không tự mở lại sau resume. Transcript synthetic có thể chỉnh và chưa được gửi. |
| `medium_phone` API 36, native microphone | **PASS** APK debug chạy composer thật với `speech_to_text`. Quan sát hộp thoại quyền Android, từ chối thường, cấp quyền, `RECORD_AUDIO` chạy thật qua AppOps, và thông báo không nghe thấy lời nói khi im lặng. Stop, cancel và Home/resume giải phóng micro, giữ ô nhập và không tự mở lại. |
| `medium_phone`, rời route khi thu | **NOT TESTED** Lượt thử thao tác route không tái hiện được điều kiện xác minh native. Có bằng chứng route lifecycle với mock. |
| Chrome headless, localhost | **PASS** Web debug dùng API SpeechRecognition có sẵn, xác minh thông báo khi micro bị từ chối và nhập tay tiếp được. Không dùng fake audio hay inject transcript trong ca trình duyệt. |
| Transcript tiếng Việt từ âm thanh thật | **BLOCKED** Chưa có nguồn âm tiếng Việt synthetic được xác minh đi qua mic emulator. **NOT TESTED** Nhận transcript dương tính trên Chrome và lỗi mạng thực. Locale, lỗi và transcript đã được kiểm qua mock. |
| Điện thoại Android | **DEFERRED — PHYSICAL DEVICE TEST**. [Checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md) |

Dùng AVD đang chạy. Kiểm smoke độc lập với API nghiệp vụ và gỡ APK thử
sau kiểm tra. Dừng tại TASK-06E1.
