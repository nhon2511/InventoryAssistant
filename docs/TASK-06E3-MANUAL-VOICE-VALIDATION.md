# TASK-06E3 — Manual Voice Recognition Validation

04/12/2026 (Asia/Saigon). APK debug từ `79e6826` trên
`codex/production-validation-02`. Dùng `medium_phone` API 36 và micro
Windows. Người dùng trực tiếp nói và cung cấp ảnh kết quả.
Sau lượt thử, người dùng xác nhận microphone hoạt động trên emulator.

| Kiểm tra | Kết quả |
| --- | --- |
| APK và Local | **PASS**. Build, cài và đăng nhập STAFF thử nghiệm đạt. APK dùng Auth Local và NestJS qua ADB reverse. Auth, JWKS và readiness trả HTTP 200 trên `smartwms-business-e2e-01`. |
| Micro và transcript tiếng Việt thật | **PASS** cho kết quả ngắn. Ảnh người dùng cung cấp cho thấy Host Microphone Access đang bật và ô nhập Trợ lý AI có `kiểm tra`, gồm dấu tiếng Việt. Android AppOps ghi nhận ứng dụng dùng `RECORD_AUDIO` khoảng 4,2 giây. Ảnh cho thấy nội dung còn trong ô nhập, chưa xuất hiện trong cuộc trò chuyện. |
| Độ đầy đủ của câu | **NOT VERIFIED**. Câu đề xuất là “Kiểm tra tồn kho cà phê”. Ảnh chỉ xác nhận đoạn “kiểm tra” và lời nói nguyên văn chưa được xác nhận. Chưa đủ bằng chứng kết luận app cắt câu hoặc cả câu nhận diện đạt. |
| Khả năng nhận diện ngoại tuyến | **NOT TESTED**. Android nhận được dịch vụ Google Speech và báo hỗ trợ `vi-VN` trên thiết bị, nhưng probe chưa thấy mô hình cài sẵn và không xác định được chế độ dùng ở lượt người dùng thử. |
| Điện thoại Android | **DEFERRED — PHYSICAL DEVICE TEST**. [Checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md) yêu cầu đối chiếu câu nói nguyên văn và văn bản sau khi lượt thu kết thúc. |

Một lỗi Android system không phản hồi khi chuẩn bị đã hết sau khi khởi động
lại cùng AVD. Bằng chứng hiện có chưa xác định lỗi source code. Task chỉ
kiểm thủ công, không gửi nội dung thử nghiệm qua AI và không lưu ảnh desktop
vào repo. Dừng tại TASK-06E3.
