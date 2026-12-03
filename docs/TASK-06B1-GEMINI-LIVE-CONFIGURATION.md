# TASK-06B1 — Gemini Live Configuration & Connectivity

03/12/2026 (Asia/Saigon), `codex/production-validation-02`, baseline
`ca276e8`. Phạm vi là cấu hình và kết nối nhà cung cấp.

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
  ignore. Không đọc key từ cấu hình production.
- Gemini 3.5 Flash-Lite có trong [danh mục Google](https://ai.google.dev/gemini-api/docs).
  GET metadata qua HTTPS không gửi key trả 403. Điều này xác nhận có phản
  hồi HTTP qua TLS từ endpoint Google. Chưa xác nhận `models.get` thành công,
  quyền sử dụng model, quota, generation hay modelVersion của project test.
  **Live validation BLOCKED** vì thiếu test key riêng, 0 request generation live.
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

Khi được giao chạy live, định mức kiểm tra là một `models.get` và một
generation synthetic qua service, có thể phát sinh thêm tối đa một lần
generation do policy retry hiện hành. Đối chiếu metadata model theo project
test và kiểm intent JSON cùng `ai_read_success.modelVersion`. Nếu provider
không trả version, ghi rõ phần evidence còn thiếu. Lưu status, model/version
và kết quả validation, bỏ prompt, output thô và key khỏi báo cáo.
[Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
