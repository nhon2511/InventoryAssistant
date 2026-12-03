# TASK-06B1 — Gemini Live Configuration & Connectivity

03/12/2026 (Asia/Saigon), `codex/production-validation-02`, baseline
`ca276e8`. Phạm vi là cấu hình và kết nối nhà cung cấp.

## Kết quả Gemini Live Validation — PASS

Tiếp tục từ `c0d59b5` sau khi Owner xác nhận đã cấu hình key test riêng.
Probe đọc key từ file Local đã qua guard, gọi Gemini Developer API qua HTTPS
và thực thi `AiAssistantService.parseIntent` trực tiếp bằng dữ liệu synthetic.
Không khởi động Nest HTTP listener, không truy cập database. HTTP status và
latency dưới đây đo tại lớp HTTP tới Google.

| Kiểm tra | Kết quả |
|---|---|
| `models.get` trên `v1` | HTTP 200, 305 ms. Tên model khớp cấu hình và metadata có `generateContent`. |
| Generation ban đầu | `v1` HTTP 400, 118 ms. Các request chẩn đoán cũng bị 400, kể cả một lượt `v1beta`. Google xác nhận deadline 4 giây trong request thấp hơn mức tối thiểu 10 giây. |
| Generation sau sửa | `v1` HTTP 200, 1.553 ms. Service hoàn tất sau 1.570 ms, một lần thử, provider kết thúc `STOP`. |
| Structured JSON | `query_stock`, confidence đúng miền giá trị và SKU synthetic khớp. Service parse thành công, entities có giá trị chuỗi. |
| Runtime evidence | Google trả `modelVersion=gemini-3.5-flash-lite`. Giá trị khớp event `ai_read_success` và cùng requestId với event bắt đầu. |
| Log | Các event ghi metadata được cho phép. Kiểm log đã thu không thấy key, prompt hoặc SKU synthetic. Không đính kèm payload hay lỗi upstream thô. |

Commit `3293b11` bỏ tùy chọn timeout của SDK vì nó phát sinh header
`X-Server-Timeout`. Ứng dụng vẫn hủy bằng `AbortSignal` với ngân sách 4 giây
mỗi lần thử và 9 giây toàn lượt. Build, lint và 33/33 test Gemini liên quan đạt.
Tổng cộng một GET metadata và năm POST synthetic gồm lượt tái hiện, chẩn đoán
và xác minh bản sửa. Các lượt lỗi vẫn được ghi nhận. PASS áp dụng cho cấu hình
test, kết nối và phân loại JSON đã kiểm chứng. Dừng tại TASK-06B1.

## Cấu hình và khả năng truy cập

- [AiAssistantService](../backend/src/ai-assistant/ai-assistant.service.ts)
  đọc và trim `GEMINI_API_KEY` từ Nest ConfigService, chỉ khởi tạo SDK khi
  có key. `GEMINI_MODEL` qua kiểm tra định dạng, mặc định
  `gemini-3.5-flash-lite` khi trống. Thiếu key trả 503 ở AI; backend vẫn
  khởi động.
- Launcher [backend.mjs](../scripts/test-environment/backend.mjs) đọc
  `.env.test` sau guard Local. Nó truyền key rỗng một cách tường minh nếu file
  thiếu key. Launcher demo riêng dùng SDK mock. Kiểm file thực chỉ báo
  presence: target Local đúng, model là mặc định, key trống. File đã được Git
  ignore. Đây là kiểm tra ở checkpoint đầu, trước khi Owner nhập key test.
  Không đọc key từ cấu hình production.
- Gemini 3.5 Flash-Lite có trong [danh mục Google](https://ai.google.dev/gemini-api/docs).
  GET metadata qua HTTPS không gửi key trả 403. Điều này xác nhận có phản
  hồi HTTP qua TLS từ endpoint Google. Chưa xác nhận `models.get` thành công,
  quyền sử dụng model, quota, generation hay modelVersion của project test.
  Tại checkpoint đó, live validation bị chặn vì thiếu test key riêng.
  [Models API](https://ai.google.dev/api/models)
- Đã sửa hai điểm cấu hình. Service chọn Gemini Developer API và host HTTPS
  Google tường minh, tránh các biến SDK chung đổi provider hoặc endpoint
  của request với key cấu hình. Seed Local không còn ghi đè key đã nhập bằng
  một khai báo rỗng trong nhánh tạo tài khoản lần đầu.
  [SDK options](https://googleapis.github.io/js-genai/release_docs/interfaces/client.GoogleGenAIOptions.html)

## Structured response, runtime evidence và log

- `parseIntent` yêu cầu MIME JSON và kiểm enum intent, confidence hữu hạn
  từ 0 đến 1, entities là object với giá trị chuỗi. Payload sai trả 503 với
  stage `response_validation`. MIME JSON và validation ở backend đã được
  kiểm bằng fixture. Giá trị do model live sinh chưa được đánh giá.
- `ai_runtime_configuration` ghi model, boolean key đã cấu hình và giới hạn.
  `ai_read_success` ghi requestId, model và modelVersion nếu provider gửi
  chuỗi hợp lệ. Failure ghi stage/category/status/attempt/duration phù hợp.
  Kiểm thử SDK thật với fetch giả lập xác minh đúng endpoint, key trong
  header, model, MIME và modelVersion. Test log xác minh không đưa key, prompt
  hay lỗi provider thô ra log. Evidence fixture không được tính là live.
- Backend lint và build đạt. Bốn file targeted Vitest đạt 47/47, gồm runtime
  config, SDK transport, retry/timeout và logging. `node --check` và mô phỏng
  first-seed với file tạm, Auth/DB giả lập đạt. Không chạy seed thật.

## Cấu hình test key để gỡ blocker

Tạo key Gemini Developer API riêng cho test ở [Google AI Studio](https://aistudio.google.com/apikey).
Trong worktree kiểm thử, sửa trực tiếp **`test-environment/runtime/.env.test`**.
Thay dòng `GEMINI_API_KEY=` có sẵn bằng key test, chỉ giữ một dòng cho mỗi biến.
Giữ `GEMINI_MODEL=gemini-3.5-flash-lite` hoặc chọn model mà project test được
cấp quyền. Không gửi giá trị key qua chat và không copy từ file production.
Nhập key sau khi đã có file Local. Nếu backend Local đang chạy, tiến trình
cần được khởi động lại bằng launcher Local thường để nạp lại cấu hình.

Đối với lượt kiểm live thông thường, chạy một `models.get` và một
generation synthetic qua service với retry theo policy. Đối chiếu metadata
model theo project test, JSON và `ai_read_success.modelVersion`. Giữ status,
model/version và kết quả validation trong báo cáo.
[Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
