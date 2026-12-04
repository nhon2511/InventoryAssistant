# TASK-06J2 — Production Backend Smoke Test

05/12/2026 (Asia/Saigon). **GO kỹ thuật cho cutover nội bộ có kiểm soát qua NestJS.** Sau khi Owner duyệt hai phiếu synthetic, ca scope STAFF trả 200/200/404 và số liệu kho test khớp baseline. JWT hết hạn vẫn thiếu token phù hợp. P0 Direct API vẫn mở, SQL004 chưa áp dụng. [06J1](TASK-06J1-POST-MERGE-BACKEND-DEPLOYMENT-PREFLIGHT.md)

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
| Chi tiết phiếu theo chủ sở hữu | **PASS** STAFF đọc phiếu mình 200, MANAGER đọc phiếu mình 200, cùng STAFF đọc phiếu MANAGER 404. Đã xác minh owner và trạng thái của từng phiếu. |
| Route legacy `POST /api/v1/ai/create-draft` | **PASS về đăng ký route**. Source ở SHA Live đã gỡ handler. OpenAPI production trả 200, có `POST /api/v1/ai/parse-intent` và `POST /api/v1/orders/draft`, không liệt kê route legacy. **NOT TESTED** gọi POST trực tiếp để kiểm status. |

Bộ tài khoản test được lấy ở cấu hình gitignored đã được dùng trong [Production Validation 02](PRODUCTION-VALIDATION-02.md), chỉ đọc file tại chỗ. Auth target được đối chiếu với project đã duyệt trước khi dùng. Không lưu token hoặc nội dung nghiệp vụ vào output.

## Gemini và logging

Hai request qua backend Live với input synthetic, một request mỗi endpoint, không retry từ client.

| Endpoint | Bắt đầu UTC | HTTP và latency | Kiểm response |
| --- | --- | --- | --- |
| `POST /api/v1/ai/parse-intent` | `2026-12-04T17:11:26.016Z` | **PASS**, 200 / 5.610 ms | JSON hợp đồng, intent `query_stock`, có confidence và entities. |
| `POST /api/v1/ai/query-stock` | `2026-12-04T17:11:31.626Z` | **PASS**, 200 / 1.750 ms | SKU synthetic không khớp, items rỗng và câu trả lời khác rỗng. |

- **PASS trong mẫu smoke:** 28 lượt HTTP gồm health/OpenAPI, JWT, Auth, đọc nghiệp vụ và AI, không có 5xx hoặc timeout ở client. Latency parse-intent là độ trễ end-to-end, chưa đủ để kết luận số lần gọi provider.
### Bằng chứng runtime từ log Owner cung cấp

| Operation | requestId | Timeout và retry | Success |
| --- | --- | --- | --- |
| `parse_intent` | `9c650938-b06a-4c22-bda5-b80d2847de04` | Attempt 1 timeout provider sau 4.002 ms. Ứng dụng retry, client nhận HTTP 200. | `ai_read_success` cùng requestId, attempts 2, durationMs 5.244, modelVersion `gemini-3.5-flash-lite`. |
| `query_stock` | `49ba5e95-bb42-46e3-8150-6b2f47a57e38` | attempts 1, client nhận HTTP 200. | `ai_read_start` và `ai_read_success` cùng requestId, durationMs 1.089, modelVersion `gemini-3.5-flash-lite`. |

**PASS** modelVersion và tương quan request trên cả hai lượt. Retry khôi phục timeout provider cho parse-intent trong ca quan sát. Thời gian runtime trong log và latency HTTP end-to-end đo ở các lớp khác nhau. Mẫu HTTP có 0 lỗi 5xx và 0 timeout ở client. Metadata Owner cung cấp không chứa token, prompt hay dữ liệu nghiệp vụ. Đây là bằng chứng logging an toàn trong hai mẫu đã đối chiếu. [AI service](../backend/src/ai-assistant/ai-assistant.service.ts)

## Phiếu đối chứng production đã được Owner phê duyệt

- **Target và provenance.** Host Nest cố định `smart-wms-api.onrender.com`, Supabase Auth khớp project test/production đã duyệt và `origin/main` khớp SHA Live `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e` do Owner xác nhận. Health và OpenAPI từ lượt smoke trước cung cấp bằng chứng runtime bổ sung. Hai login STAFF/MANAGER trả 200 và role DB đều khớp. Cặp sản phẩm/vị trí được tìm theo mã duy nhất trong artifact private của lần demo đã duyệt, đối chiếu chính xác SKU/barcode, tên và thuộc tính vị trí từ source fixture với Nest Live. Cả hai GET danh mục trả 200. [Bằng chứng tạo dữ liệu demo](DEMO_API_VERIFICATION_20261201.md)
- **Phạm vi và thời gian.** Chạy từ 00:25:24 đến 00:25:44 ngày 05/12/2026 (GMT+7), trong cửa sổ 30 phút. Tạo đúng hai phiếu INBOUND `PENDING`, mỗi phiếu một dòng sản phẩm test, dùng vị trí test, expected quantity 1 và actual quantity 0. Xác minh owner từ phiên Auth tương ứng. Mỗi phiếu có một `requestId` riêng được ghi vào hồ sơ private trước khi gửi. Kiểm trước khi tạo cho thấy chưa có phiếu mang hai ID này. Gửi đúng hai POST `/api/v1/orders/draft`, cả hai trả 201, không phát sinh retry. Cơ chế retry sẵn có dùng lại đúng requestId và payload thay vì sinh ID mới. [Orders service](../backend/src/orders/orders.service.ts)

| GET qua Nest | HTTP | Kết quả |
| --- | --- | --- |
| STAFF đọc phiếu của chính STAFF | 200 | Owner, sản phẩm/vị trí test, một dòng, expected 1, actual 0 và `PENDING` đều khớp. |
| MANAGER đọc phiếu của chính MANAGER | 200 | Cùng bộ kiểm tra, owner khác với STAFF. |
| Cùng STAFF đọc phiếu MANAGER | 404 | Scope đọc chi tiết đạt với đối chứng đã xác minh tồn tại. |

| Chỉ số đối chiếu cặp sản phẩm/vị trí test | Baseline | Sau phiếu STAFF, sau phiếu MANAGER và cuối lượt |
| --- | ---: | ---: |
| Dòng tồn trong cặp dùng thử | 1 | 1 |
| Số lượng on hand | 20 | 20 |
| Số lượng reserved từ `GET /inventory/stock` | 0 | 0 |
| Số mục ledger theo sản phẩm test | 4 | 4 |
| Số mục ledger theo mỗi order ID đối chứng | 0 | 0 |

Kiểm snapshot stock theo dòng và tập ID ledger, thay vì chỉ so tổng. Không ghi nhận thay đổi trong phạm vi đo. Kiểm reservation ở đây xác nhận lượng reserved qua Nest giữ nguyên; source INBOUND thủ công cũng không tạo reservation trước duyệt. Không có kiểm đếm trực tiếp bảng `order_inventory_reservations` trong lượt này.

### Lưu giữ, 06M và cleanup

- Hai phiếu giữ `PENDING` đến TASK-06M, muộn nhất **00:25:33 ngày 12/12/2026 (GMT+7)** nếu Owner chưa gia hạn, tính bảy ngày từ lúc tạo phiếu đầu. Hồ sơ runtime private ngoài worktree tại thư mục `InventoryAssistant-private/TASK-06J2` dưới LocalAppData ghi ID phiếu, dòng, tham chiếu test và trạng thái. File không chứa JWT/password và ACL kiểm tra không có quyền cấp rộng. Git chỉ lưu kết quả tổng hợp.
- TASK-06M có thể dùng lại cặp này nếu owner, hai dòng và trạng thái còn đúng, trong thời hạn lưu. Sau khi SQL004 được duyệt và thực thi riêng, dùng cặp phiếu và dòng để đối chiếu scope Direct API với STAFF và role có quyền trên cùng project.
- Cleanup **đã chuẩn bị, chưa được duyệt hoặc thực hiện**. Sau 06M hoặc khi đến hạn, xin Owner quyết định. Nếu được duyệt, MANAGER hoặc ADMIN từ chối đúng hai phiếu còn `PENDING` qua Nest `POST /api/v1/orders/{id}/review` với `approve:false` và hai khóa idempotency riêng. Đối chiếu lại hai phiếu `CANCELLED`, actual 0, stock/reserved và ledger khớp. Giữ bản ghi phiếu/dòng và không hard delete. Nếu trạng thái đã đổi, dừng và báo Owner.

### JWT hết hạn và route POST legacy

- **JWT hết hạn:** dùng một token do Auth thực sự cấp cho tài khoản test đã duyệt. Chờ qua `exp`, giữ token gốc và không lấy token mới qua refresh. Điều kiện mạnh nhất là token đó từng dùng thành công khi còn hạn. Dùng PowerShell 7 với hai hàm dưới đây để kiểm `exp` tại máy rồi gọi đúng một `GET /api/v1/products`. Chỉ gửi trạng thái hết hạn đã kiểm và HTTP 401. Unit spec của JWT verifier đã bao phủ chữ ký hợp lệ với expiry quá hạn trong test. [JWT verifier spec](../backend/src/auth/supabase-principal.provider.spec.ts)

```powershell
function Read-PrivateValue([string]$Label) {
  ConvertFrom-SecureString (Read-Host $Label -AsSecureString) -AsPlainText
}

function Get-SmokeStatus([string]$Case, [string]$Path, [string]$Token) {
  try {
    $response = Invoke-WebRequest -Uri ("https://smart-wms-api.onrender.com/api/v1" + $Path) -Method Get -Headers @{ Authorization = "Bearer $Token" } -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 20 -ErrorAction Stop
    [pscustomobject]@{ case = $Case; http = [int]$response.StatusCode }
  } catch {
    [pscustomobject]@{ case = $Case; http = 'unavailable' }
  }
}

try {
  $expiredJwt = Read-PrivateValue 'JWT that cua tai khoan test da het han'
  $parts = $expiredJwt.Split('.')
  if ($parts.Length -ne 3) { throw 'Invalid JWT structure' }
  $payload = $parts[1].Replace('-', '+').Replace('_', '/')
  $payload += '=' * ((4 - $payload.Length % 4) % 4)
  $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
  if (!$claims.exp -or [long]$claims.exp -ge [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) {
    throw 'JWT expiry not confirmed'
  }
  Get-SmokeStatus 'expired-jwt' '/products' $expiredJwt
} catch {
  Write-Output 'BLOCKED: expiry not confirmed'
} finally {
  Remove-Variable expiredJwt,parts,payload,claims -ErrorAction SilentlyContinue
}
```

- **POST legacy:** giữ **PASS về đăng ký route** nhờ Git và OpenAPI Live, **NOT TESTED** cho POST trực tiếp production. HTTP 404 đã được cover bằng STAFF trong E2E cô lập. Nếu cần thêm bằng chứng runtime, tìm startup log Nest xác nhận các route AI hiện hành được map và không có `POST /api/v1/ai/create-draft`. Dùng bằng chứng đó và bài test cô lập, tránh thử POST vào endpoint từng tạo phiếu. [HTTP E2E](../backend/test/production-auth.e2e-spec.ts)

**Quyết định cutover:** GO kỹ thuật cho nhóm nội bộ sử dụng client đã xác minh API/Auth qua NestJS. Chờ Owner quyết định thời điểm và phạm vi pilot. JWT hết hạn vẫn BLOCKED do chưa có token thật phù hợp. P0 Direct API và quyết định release production tiếp tục theo gate SQL004 riêng. Dừng tại TASK-06J2. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
