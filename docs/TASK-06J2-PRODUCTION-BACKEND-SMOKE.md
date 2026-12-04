# TASK-06J2 — Production Backend Smoke Test

05/12/2026 (Asia/Saigon). **NO-GO cho client cutover tại checkpoint này.** Backend đạt smoke theo role và các GET nghiệp vụ. Chưa có đối chứng đã duyệt để xác minh NestJS trả 200 cho phiếu chính STAFF và 404 cho phiếu ngoài quyền. P0 Direct API vẫn mở, SQL004 chưa áp dụng theo Owner. [06J1](TASK-06J1-POST-MERGE-BACKEND-DEPLOYMENT-PREFLIGHT.md)

## SHA và deployment

- **PASS theo Owner và Git.** `smart-wms-api` Live ở `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, Manual Deploy via Dashboard lúc `2026-12-05 00:06:53 GMT+7`, mất 1m17s, Deploy succeeded / Live. SHA khớp `origin/main`, cây Git `048d4f7340278626c00504c10569e2c1bad6a7c3`. Bằng chứng Live SHA do Owner quan sát trong Dashboard. [Merge commit](https://github.com/nhon2511/InventoryAssistant/commit/9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e)
- **PASS đối chứng HTTP.** Owner ghi health 200/ok và readiness 200/ready, DB connected lúc `2026-12-04T17:09:19.950Z`. Smoke công khai bắt đầu khoảng `17:10:35Z` trả cùng trạng thái. Health 737 ms, readiness 944 ms.

## JWT và nghiệp vụ qua Nest

| Kiểm tra | Kết quả |
| --- | --- |
| JWT thiếu và JWT sai | **PASS** `GET /api/v1/products` trả 401 cho cả hai ca, lần lượt 291 ms và 288 ms. |
| JWT hết hạn | **BLOCKED** Chưa có JWT thật đã hết hạn của tài khoản test đã duyệt để kiểm riêng nhánh expiry. |
| ADMIN, MANAGER, STAFF | **PASS** Ba lần đăng nhập Auth bằng bộ tài khoản test đã dùng trong validation trước. `GET /api/v1/auth/me/role` đều trả 200 và đúng role DB tương ứng. |
| GET nghiệp vụ | **PASS 15/15**. Mỗi role đều nhận HTTP 200 cho `/products`, `/locations`, `/inventory/stock`, `/orders`, `/warehouse/dashboard` dưới `/api/v1`. Kiểm trạng thái truy cập và bỏ response body nghiệp vụ. |
| Chi tiết phiếu theo chủ sở hữu | **BLOCKED** Chưa có cặp phiếu synthetic đã duyệt cho STAFF và đối chứng ngoài scope. Kết quả 200 của danh sách không chứng minh chi tiết đúng scope. |
| Route legacy `POST /api/v1/ai/create-draft` | **PASS về đăng ký route**. Source ở SHA Live đã gỡ handler. OpenAPI production trả 200, có `POST /api/v1/ai/parse-intent` và `POST /api/v1/orders/draft`, không liệt kê route legacy. **NOT TESTED** gọi POST trực tiếp để kiểm status. |

Bộ tài khoản test được lấy ở cấu hình gitignored đã được dùng trong [Production Validation 02](PRODUCTION-VALIDATION-02.md), chỉ đọc file tại chỗ. Auth target được đối chiếu với project đã duyệt trước khi dùng. Không lưu token hoặc nội dung nghiệp vụ vào output.

## Gemini và logging

Hai request qua backend Live với input synthetic, một request mỗi endpoint, không retry từ client.

| Endpoint | Bắt đầu UTC | HTTP và latency | Kiểm response |
| --- | --- | --- | --- |
| `POST /api/v1/ai/parse-intent` | `2026-12-04T17:11:26.016Z` | **PASS**, 200 / 5.610 ms | JSON hợp đồng, intent `query_stock`, có confidence và entities. |
| `POST /api/v1/ai/query-stock` | `2026-12-04T17:11:31.626Z` | **PASS**, 200 / 1.750 ms | SKU synthetic không khớp, items rỗng và câu trả lời khác rỗng. |

- **PASS trong mẫu smoke:** 28 lượt HTTP gồm health/OpenAPI, JWT, Auth, đọc nghiệp vụ và AI, không có 5xx hoặc timeout ở client. Latency parse-intent là độ trễ end-to-end, chưa đủ để kết luận số lần gọi provider.
- **BLOCKED bằng chứng runtime** `modelVersion`, số lần gọi provider, và đối chiếu logging thực tế chưa có log Render tương ứng. Source dùng log metadata với `requestId`, operation, model/modelVersion khi có, attempts và duration. Output smoke chỉ chứa status, latency và cờ hợp đồng, không xuất token, prompt hoặc payload nghiệp vụ. [AI service](../backend/src/ai-assistant/ai-assistant.service.ts)

## Bằng chứng cần bổ sung trước cutover

1. **Scope STAFF qua Nest.** Owner dùng hai phiếu kiểm thử đã được duyệt với cùng JWT STAFF đang hợp lệ. Xác nhận GET `/api/v1/orders/{id}` của STAFF trả **200** với phiếu của chính tài khoản. Với phiếu khác chủ, xác nhận **200** qua ADMIN/MANAGER để chứng minh phiếu tồn tại, rồi xác nhận **404** qua STAFF. Chỉ gửi nhãn `own`/`other`, role và HTTP status. Nếu muốn giao Codex chạy, đặt tham chiếu fixture trong cấu hình private đã duyệt và cung cấp đường dẫn. Giữ ID và JWT tại chỗ.
2. **Expiry.** Từ một session test đã được phép, chờ JWT thật hết hạn và kiểm `GET /api/v1/products` trả 401. Chỉ gửi cờ đã hết hạn và HTTP status. Ca này tách riêng với JWT giả.
3. **Gemini.** Nếu có log Render ở cửa sổ UTC nêu trên, gửi metadata đã lọc từ `ai_read_success`/`ai_read_failure` của hai operation. Chỉ cần `requestId`, operation, model, modelVersion, attempts, durationMs hoặc category/status. Runtime modelVersion chỉ ghi PASS khi có trường provider trả về trong log phù hợp.

Không có request ghi nghiệp vụ, Direct API orders, SQL004, migration hay rollback trong smoke. Dừng tại TASK-06J2. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
