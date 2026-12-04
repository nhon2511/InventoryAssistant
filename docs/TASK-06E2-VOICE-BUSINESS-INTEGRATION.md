# TASK-06E2 — Voice Business Integration

04/12/2026 (Asia/Saigon). Baseline `1172090`, bản sửa `01bd9d8`
trên `codex/production-validation-02`.

- `VoiceInputComposer` điền transcript vào ô nhập và chặn gọi Gửi hoặc
  điền lại trong lúc đang thu, kể cả callback đã lấy trước lần dựng UI
  mới. Sau khi dừng, người dùng có thể sửa nội dung trước khi gửi.
- `AiChatController` giữ câu để điền lại khi AI không hiểu hoặc gặp ý
  định chưa hỗ trợ, cùng đường khôi phục hiện có cho lỗi AI/mạng. Thao tác
  điền lại bảo toàn nội dung mới đang gõ.
- `NestAiRemoteDataSource` dùng `POST /api/v1/ai/parse-intent`.
  Truy vấn tồn chuyển tiếp `/ai/query-stock`. Nhập và xuất chỉ tạo đề xuất
  trong Flutter, kiểm danh mục rồi mở `OrderFormScreen` khi người dùng
  chọn. Việc tạo phiếu dùng thao tác lưu nháp riêng trên form.

| Môi trường | Trạng thái và bằng chứng |
| --- | --- |
| Flutter, transcript synthetic và HTTP mock | **PASS** 8 ca mới. Transcript trống, hủy thu và callback muộn không gửi. Nội dung đã sửa được gửi đúng một lần khi nhấn lặp và dùng Enter trong lúc chờ. |
| Form và nghiệp vụ với fixture | **PASS** Tồn hỏi đúng SKU. Form nhập/xuất nhận loại phiếu, sản phẩm, số lượng, vị trí, LOT và HSD từ đề xuất. Hủy gợi ý và mở form đều chưa ghi phiếu. Đề xuất thiếu số lượng bị chặn. |
| Khôi phục nội dung | **PASS** Điền lại đúng câu sau lỗi 503, mất kết nối khi hỏi tồn, nội dung không rõ hoặc intent chưa hỗ trợ. Hủy nhận diện lại và điền lại không tự gọi API, không ghi đè nội dung mới. |
| Kiểm tra hồi quy | **PASS** 22 test Flutter mục tiêu, gồm 8 ca mới. Analyze và build_runner đạt. 3 test Nest có mock kiểm parse provider, lỗi provider và truy vấn tồn. |
| Gemini và Supabase Local | **NOT TESTED mới** Tái sử dụng bằng chứng của TASK-06B2 cho ba loại câu tiếng Việt, lưu nháp có xác nhận và đối chiếu PostgreSQL. Lượt 06E2 dùng mock nên không tiêu quota và không ghi database. [TASK-06B2](TASK-06B2-GEMINI-LIVE-BUSINESS-INTEGRATION.md) |
| Nhận diện native và thiết bị thật | **NOT TESTED** Native STT trong task này. **DEFERRED — PHYSICAL DEVICE TEST** cho ca nối audio thật đến nghiệp vụ. [Checklist](PHYSICAL-DEVICE-TEST-CHECKLIST.md) |

Không còn blocker trong phạm vi fixture và mock. Dừng tại TASK-06E2.
