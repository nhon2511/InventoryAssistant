# RELEASE-HARDENING-03 — TASK-04: Gemini evidence và phần bị chặn

Ngày 02/12/2026. Owner cung cấp deployment Live SHA
f673d03b24e6393d51d0a4fca95714e81aa44be2 và một log lỗi thực tế. Không có quyền
đọc trực tiếp Render logs/config qua connector/credential hiện có; không thay
Render Environment và không dùng production Gemini key trong Local.

## Log production và đối chiếu source

Owner cung cấp: 01/12/2026 13:05:17, timezone chưa xác nhận;
AllExceptionsFilter POST /api/v1/ai/query-stock HTTP503, message
`AI temporarily unavailable.`. Không có requestId, status upstream, category,
attempt hoặc duration. SHA Live hiện tại không tự chứng minh SHA tại thời điểm
lỗi; cần timestamp deployment và timezone để liên kết incident chính xác.

Tại source f673d03, queryStock lấy genai trước try, rồi catch chung cho:
Prisma SELECT; map/cast kết quả; dựng data context/prompt; đọc model config;
generateContent; đọc text và tạo response. Những lỗi trong try đều thành cùng
503 trên. Vì vậy không phân biệt DB, upstream429/5xx, network, model access hay
lỗi xử lý dữ liệu từ một dòng log này. Thiếu key có nhánh riêng ngoài try trả
`AI is not configured.` trong đúng phiên bản source này; message được cung cấp
không khớp nhánh thiếu key đơn thuần. Không suy rộng điều đó sang deployment
khác hoặc khẳng định đã biết nguyên nhân gốc.

Branch đã có bounded retry/structured logs ở phase trước. Micro-task bổ sung
trong phase này dùng chung một operation requestId từ start, qua provider tới
response validation; DB failure có stage=database, attempt=0, durationMs, không
gọi Gemini. Provider failure giữ category/status/attempt/duration; start log có
model đã sanitize. Hai regression mới kiểm correlation DB/response và không
lọt key/prompt/raw DB/provider data. Chưa deploy các logs này lên Render.

## Đã kiểm thực tế

- 32/32 deterministic AI tests PASS, mock upstream và contract SDK thật được
  intercept mạng. Bao gồm timeout/non-settling promise,429/Retry-After, transient
  upstream/network, invalid JSON, config/model4xx, DB failure và bounded budget.
- Runtime Local ghi model gemini-3.5-flash-lite, configured=false; vì test key
  trống nên HTTP parse-intent trả503 đúng cấu hình thiếu key. Playwright xác
  minh503 được xử lý, không coi đây là request Google thành công.
- API/DB business runner tạo AI draft PENDING, MANAGER duyệt, STAFF hoàn tất,
  kiểm PostgreSQL COMPLETED và inventory effects theo workflow bình thường.
- Mutation create-draft không retry; test giả lỗi DB xác minh chỉ gọi một lần,
  không log raw exception. Read generation tối đa2 attempts, mỗi attempt4s,
  overall9s; SDK attempts1, AbortSignal truyền tới fetch. Query DB trước đó
  không nằm trong generation budget, không khẳng định SLA toàn endpoint9s.

## Retest production giới hạn, không ghi dữ liệu nghiệp vụ

Chỉ một request mỗi endpoint, cách nhau5s, không automatic retry. Login/role
STAFF được xác minh trước. Probe script không gọi draft/mutation; query theo
SKU UUID giả không tồn tại, không ghi/lưu/log dữ liệu kho hoặc response text.

| Endpoint | Bắt đầu UTC ngày02/12/2026 | HTTP | Duration | Bằng chứng |
|---|---|---|---|---|
| parse-intent | 02:15:04.545Z | 200 |1084ms| intent=query_stock cho câu tiếng Việt |
| query-stock | 02:15:10.636Z | 200 |1739ms| items rỗng, answer không rỗng |

Đây là availability ở hai thời điểm, không phải load/SLA test hoặc xác nhận
historical503 đã hết. GEMINI_MODEL=gemini-3.5-flash-lite là giá trị cấu hình
trước đó Owner cung cấp; endpoint không trả runtime model/modelVersion. Chưa
xác minh model cụ thể bằng runtime logs. Không lặp probe thêm để cố đạt PASS.

## Thông tin cần lấy từ Render (không gửi secrets)

1. Mở service smart-wms-api → Events/deployment đang Live. Lấy commit SHA đầy đủ
   và giờ deploy UTC; SHA trong branch/giá trị env chưa chứng minh binary đang chạy.
2. Mở Environment, chỉ ghi lại GEMINI_MODEL và boolean GEMINI_API_KEY đã set.
   Không copy key, URL database, token hoặc ảnh toàn bộ trang Environment.
3. Logs trong cửa sổ lỗi503 (±2 phút UTC): endpoint parse-intent/query-stock,
   requestId/correlation nếu có, status, duration. Với code đã có diagnostics,
   lọc ai_runtime_configuration, ai_runtime, ai_read_failure, ai_read_success.
   Chỉ chia sẻ event/model/modelVersion/configured/operation/category/status/
   attempt/attempts/durationMs/requestId đã che identifier nhạy cảm.
4. Đối chiếu live SHA với code có diagnostics. Nếu binary cũ không emit các
   event này, việc không thấy event không chứng minh Gemini không chạy. Giữ
   historical error sanitized; không tự deploy chỉ để có log.

| Bằng chứng | Cách diễn giải có giới hạn |
|---|---|
| category timeout / AbortError, gần deadline | Timeout của client; chưa chứng minh model downtime. |
| upstream429 | Rate/quota limit; kiểm quota project test riêng, Retry-After nếu có. |
| upstream500/502/503/504 | Transient upstream; hai attempts tối đa, không quy lỗi Auth. |
| 400/401/403 | Request/key/config/access; không retry vô hạn. |
| 404 | Model/resource không khả dụng cho credential/API version; không tự suy ra model bị ngừng toàn cầu. |
| category database | DB query-stock thất bại trước Gemini; không sửa bằng model/retry provider. |
| runtime model + response modelVersion | Model được code resolve và provider trả thực; mạnh hơn env value đơn lẻ. |

## Gemini test key riêng

Tạo key của project test có quota/budget riêng trong credential manager.
Chỉ đặt GEMINI_API_KEY trong ignored test-environment/runtime/.env.test của
validation worktree; .env.test.example chứa key trống. Không đặt vào Flutter,
source, CI artifact/chat; không dùng cloud production credentials.
Backend launcher lấy explicit test key hoặc rỗng, không fallback ambient/cloud.
Restart đúng local backend đã sở hữu để nhận cấu hình, kiểm log chỉ model và
configured boolean. Gọi parse-intent/query-stock với dữ liệu giả local bằng
ba role; kiểm tiếng Việt,200/503/category, modelVersion và quota. Không retry
AI draft mutation; chủ phiếu vẫn duyệt/hoàn tất theo Nest workflow.

## Kết luận

Nguyên nhân lỗi503 production lịch sử và GEMINI_MODEL runtime production vẫn
**BLOCKED bởi thiếu correlated logs/config runtime evidence**. Live SHA hiện
tại đã được Owner cung cấp; không còn coi đây là thông tin chưa có. Dedicated
test key chưa được xác nhận. Hai endpoint production200 chứng minh request
read-only hiện hoạt động, không chứng minh riêng gemini-3.5-flash-lite hoặc
đổi kết quả63/64 lịch sử thành64/64.
