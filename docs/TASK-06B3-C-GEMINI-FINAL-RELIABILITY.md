# TASK-06B3-C — Gemini Final Reliability Validation

04/12/2026 (Asia/Saigon), branch `codex/production-validation-02`, baseline
`4ff04b6`. Kết quả **PASS cho xử lý phản hồi, tương quan log và lượt live
thành công trong phạm vi test**. Có lỗi timeout live và rủi ro legacy còn mở.

## JSON và logging

- **PASS** Mock kiểm JSON sai, rỗng, thiếu nội dung hoặc thiếu trường bắt buộc.
  Parse trả lỗi 503, không retry lỗi validation và không ghi success.
- **PASS** Khi câu trả lời truy vấn tồn kho chỉ có khoảng trắng, service trả
  fallback từ số liệu đã đọc và ghi lỗi validation cùng requestId. Trước khi
  sửa, câu trả lời trắng lọt qua và success được ghi trước validation.
- **PASS** Log success chỉ phát sau khi dữ liệu hợp lệ. Log lỗi, log bắt đầu
  và log thành công được đối chiếu theo requestId. Không phát hiện
  key, prompt hoặc nội dung fixture trong log đã kiểm.
- Commit `eb5318e`. 6/6 test theo bộ lọc, 12 ca khác được bỏ qua. Build
  backend và lint file sửa đạt.

## Gemini live sau sửa timeout/retry

Chạy service đã build với test key từ file Local đã qua guard, dữ liệu
synthetic và Prisma stub chặn DB. Có giới hạn cứng ba POST tới Gemini
Developer API. Latency cột dưới đo tại HTTP transport. Deadline là hết chờ
cục bộ trước khi nhận HTTP response.

| Request | Kết quả | Latency | HTTP status | modelVersion |
|---|---|---:|---|---|
| 1 | **FAIL**, AbortSignal deadline | 4.001 ms | Không nhận | Không nhận |
| 2 | **FAIL**, retry cũng hết deadline | 4.010 ms | Không nhận | Không nhận |
| 3 | **PASS**, kiểm xác nhận riêng | 964 ms | 200 | `gemini-3.5-flash-lite` |

Request 3 có JSON và SKU synthetic đúng hợp đồng. Service ghi 970 ms và
`modelVersion` khớp metadata provider của cùng request. Event lỗi hai
timeout có category đúng. Probe chỉ xuất status, thời gian, modelVersion
và kết quả kiểm. Không lưu key, prompt hoặc response thô vào báo cáo.

## API legacy `POST /api/v1/ai/create-draft`

- **PASS về kiểm tra phạm vi truy cập từ source**. Controller đăng ký route
  với JWT và TrustedRolesGuard, role ADMIN/MANAGER/STAFF. Owner lấy từ
  verified principal. Dùng lại test Auth HTTP trước đây về 401, role authority
  và từ chối trường actor/trạng thái do client chèn.
  [Controller](../backend/src/ai-assistant/ai-assistant.controller.ts) ·
  [Test bảo vệ](../backend/test/production-auth.e2e-spec.ts)
- **PASS về kiểm kê caller trong repo**. DI Flutter chọn NestAiRemoteDataSource
  cho preview, sau đó form gọi `/orders/draft` với requestId. Datasource
  NestJsAiDataSource cũ chứa lời gọi legacy nhưng không thấy wiring.
  Script Business E2E và HTTP tests là caller đã xác định.
  [DI](../lib/core/di/ai_assistant_providers.dart) ·
  [Datasource legacy](https://github.com/nhon2511/InventoryAssistant/blob/d4fe912e49d62bff0c3cad4e8d15ce5bf56b4f08/lib/features/ai_assistant/data/datasources/nestjs_ai_datasource.dart)
- **FAIL về idempotency theo review source**. Legacy ghi thẳng phiếu
  `PENDING`, tạo mã mới và không nhận khóa replay. Gửi lại sau khi mất
  phản hồi có thể tạo phiếu thứ hai. Không thực hiện probe ghi để tái hiện.
  [Service](../backend/src/ai-assistant/ai-assistant.service.ts)
- **BLOCKED quyết định bỏ route** vì chưa có inventory consumer ngoài repo.
  Backlog riêng: xác nhận caller đang dùng, chuyển sang `/orders/draft`
  hoặc yêu cầu khóa request ổn định và dùng luồng Orders chung nếu phải giữ.
  Tiêu chí là retry cùng actor/payload trả phiếu cũ và không thêm hàng;
  đổi payload hoặc actor phải bị từ chối.
- **NOT TESTED** runtime production, replay thực trên legacy và phục hồi
  draft sau reload/đóng app.

## Tổng hợp mức hoàn thiện

| Giai đoạn | Bằng chứng còn hiệu lực |
|---|---|
| B1 | **PASS** cấu hình key test, kết nối thật và modelVersion. [B1](TASK-06B1-GEMINI-LIVE-CONFIGURATION.md) |
| B2 | **PASS nghiệp vụ Local** với Gemini live, Nest và PostgreSQL. **FAIL** lượt bổ sung modelVersion trong B2, giữ nguyên bằng chứng lịch sử. [B2](TASK-06B2-GEMINI-LIVE-BUSINESS-INTEGRATION.md) |
| B3-A | **PASS mock/fault injection** 39/39 cho timeout, retry, backoff và budget. |
| B3-B | **PASS luồng Flutter hiện hành** 18/18 backend và 22/22 Flutter, giữ draft và replay trong cùng phiên. Legacy còn thiếu replay. |
| B3-C | **PASS** JSON/log và lượt xác nhận live. Hai timeout vẫn **FAIL** ở từng request. Không suy rộng sang mức sẵn sàng production. |

Dừng tại [checkpoint 06B3-C](PROJECT-COMPLETION-CHECKPOINT.md).
