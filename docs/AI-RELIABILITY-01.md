# AI-RELIABILITY-01 — 01/12/2026

## Kết quả và giới hạn điều tra

Đã bổ sung timeout, retry giới hạn cho generation chỉ đọc, phân loại lỗi và
diagnostics server-only. Không thay đổi Render Environment, schema/database,
package dependencies hoặc credentials. Chưa merge/deploy bản sửa này.

Lỗi production 503 trong PRODUCTION-VALIDATION-02 **chưa xác định được nguyên
nhân lịch sử**. Artifact chỉ chứa HTTP status; code cũ gộp query DB và provider
trong một catch/log chung. Không có correlated Render/Gemini logs để kết luận
timeout, rate limit, upstream, model hoặc DB. Không dùng local mock PASS hay
retry thành công để đổi 63/64 thành PASS hoặc quy lỗi cho Gemini.

## Chính sách request chỉ đọc

- Chỉ `parse-intent` và phần Gemini generation của `query-stock` dùng helper.
- Tối đa 2 application attempts, timeout mỗi attempt 4.000 ms, overall generation
  budget 9.000 ms. Mỗi attempt có AbortSignal; deadline cũng chặn promise không
  settle. Abort được chuyển tới fetch của SDK thật trong regression test.
- SDK @google/genai 3.6.1 được đặt `retryOptions.attempts=1`, cả client và request,
  tránh retry nhân tầng. SDK source xác nhận attempts tính cả request đầu;
  [HTTP retry implementation](https://github.com/googleapis/js-genai/blob/main/src/_api_client.ts).
- Retry một lần với delay 250 ms cho network/timeout/429/500/502/503/504.
  Không retry config/model4xx, 501, response JSON/schema sai hoặc lỗi không biết.
- Helper xét Retry-After khi transport error cung cấp Headers; nếu thời gian
  chờ vượt budget thì trả lỗi thay vì đợi vô hạn hoặc retry sớm. SDK ApiError
  hiện chỉ cung cấp status/message, không Headers; không khẳng định đã đọc
  Retry-After thật từ mọi lỗi Gemini qua SDK hiện tại.
- Budget này dành cho generation. Query PostgreSQL trước generation không nằm
  trong 9 giây; đây chưa phải cam kết SLA 9 giây cho toàn HTTP query-stock.
- Không thêm retry cho DB query, `create-draft`, tạo phiếu hoặc bất kỳ mutation
  nào. Mutation không có idempotency vẫn gọi đúng một lần khi lỗi.

## Phân loại lỗi và bảo vệ thông tin

| Category | Dấu hiệu được dùng |
|---|---|
| configuration | Thiếu key/model config không hợp lệ; HTTP 400/401/403 |
| model | HTTP 404 |
| timeout | Deadline/AbortError/TimeoutError/HTTP408 |
| rate_limit | HTTP429 |
| upstream | HTTP5xx; chỉ tập transient định trước được retry |
| network | TypeError của transport hoặc cause.code trong allowlist network |
| invalid_response | JSON/schema intent không hợp lệ |
| database | Lỗi truy vấn stock, tách trước khi gọi generation |
| unknown | Lỗi khác; không đoán HTTP status từ message |

Đây là classification kỹ thuật, không phải chẩn đoán nguyên nhân gốc: 404 có
thể là resource/model không khả dụng theo credential; 400 có nhiều nguyên nhân.
Intent chỉ chấp nhận query_stock/create_order/report/unknown, confidence hữu hạn
trong [0,1], entities là object có giá trị chuỗi. Response sai không giả successful
unknown. Thông báo 503 được chuyển thành tiếng Việt an toàn theo category.

Logs chỉ allowlist event, requestId tự sinh, operation, model đã validate,
HTTP status số, category, attempt và durationMs. Không log prompt, stock context,
API key, user ID, response/error body hoặc raw Prisma/SDK exception. Log lỗi
create-draft trước đây có thể chứa raw Prisma detail đã được thay bằng metadata.

## Xác minh model runtime an toàn

Khi client được tạo, server ghi `ai_runtime`: tên GEMINI_MODEL sau trim/fallback,
configured boolean và timeout/retry policy. Success ghi thêm modelVersion nếu
SDK cung cấp và giá trị đáp ứng allowlist ký tự/độ dài. Không thêm endpoint public
công bố cấu hình hoặc secrets. Default vẫn `gemini-3.5-flash-lite`.

Regression xác minh configured model được gửi thật tới SDK và metadata model
version được ghi mà không lộ prompt/key. Đây là bằng chứng code/local synthetic;
GEMINI_MODEL runtime trên Render vẫn cần log của deployment đã được Owner duyệt.
Không sử dụng production credentials trong môi trường test mới.

## Acceptance và kiểm thử

- Focused Vitest cuối: **3 files, 30 tests PASS**.
- Backend build và lint PASS; diff check không có whitespace error.
- Service tests: config/model, response/schema, DB category, metadata không lộ
  thông tin, SDK options, create-draft một write attempt khi DB lỗi.
- Helper tests: transient/permanent statuses, tối đa attempts, timeout/abort,
  overall budget, Retry-After trong/vượt budget, network và model sanitization.
- SDK contract tests dùng SDK cài thực tế và injected fetch synthetic: 429 chỉ
  một physical fetch khi SDK attempts=1; 503→200 đúng 2 fetch; AbortSignal tới fetch.
  Không có request Google thật hoặc credentials thật trong các test này.

Chạy lại từ backend:

```powershell
npx vitest run src/ai-assistant/ai-assistant.service.spec.ts src/ai-assistant/ai-read-reliability.spec.ts src/ai-assistant/ai-sdk-contract.spec.ts
npm run build
npm run lint
```

Phần còn thiếu: correlated production logs và runtime model evidence; validation
quota/network thật bằng credential test riêng nếu Owner cung cấp. Không xác nhận
AI production đã ổn định hoặc Production Ready từ kết quả local này.

## Runtime local đã quan sát

Log server của stack test mới ghi `ai_runtime_configuration`:
model gemini-3.5-flash-lite, configured=false, attemptTimeoutMs4000,
totalGenerationBudgetMs9000, maxAttempts2. Không log key, prompt hoặc raw SDK body.
Đây là cấu hình runtime local thực; chưa có test Gemini key riêng nên chưa có
request Google thành công trên môi trường mới. Không dùng production key để
làm test PASS. Key test chỉ được đọc rõ ràng từ runtime/.env.test, không lấy
ambient key hoặc backend/.env cloud; start giữ giá trị test đã điền trên đúng
project local. Bổ sung regression kiểm startup metadata không lộ credential.

Micro-task nghiệp vụ độc lập đã đổi AI draft từ DRAFT sang PENDING để tương
thích luồng duyệt. API/DB integration đã tạo AI draft → MANAGER duyệt → chủ
phiếu hoàn tất, đối chiếu status COMPLETED và không tự retry mutation.
