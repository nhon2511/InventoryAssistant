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
### Bằng chứng runtime từ log Owner cung cấp

| Operation | requestId | Timeout và retry | Success |
| --- | --- | --- | --- |
| `parse_intent` | `9c650938-b06a-4c22-bda5-b80d2847de04` | Attempt 1 timeout provider sau 4.002 ms. Ứng dụng retry, client nhận HTTP 200. | `ai_read_success` cùng requestId, attempts 2, durationMs 5.244, modelVersion `gemini-3.5-flash-lite`. |
| `query_stock` | `49ba5e95-bb42-46e3-8150-6b2f47a57e38` | attempts 1, client nhận HTTP 200. | `ai_read_start` và `ai_read_success` cùng requestId, durationMs 1.089, modelVersion `gemini-3.5-flash-lite`. |

**PASS** modelVersion và tương quan request trên cả hai lượt. Retry khôi phục timeout provider cho parse-intent trong ca quan sát. Thời gian runtime trong log và latency HTTP end-to-end đo ở các lớp khác nhau. Mẫu HTTP có 0 lỗi 5xx và 0 timeout ở client. Metadata Owner cung cấp không chứa token, prompt hay dữ liệu nghiệp vụ. Đây là bằng chứng logging an toàn trong hai mẫu đã đối chiếu. [AI service](../backend/src/ai-assistant/ai-assistant.service.ts)

## Xác minh fixture và bàn giao cho Owner

Đã đối chiếu cấu hình gitignored của bộ tài khoản production test được dùng ở lượt trước, gồm ADMIN, MANAGER và STAFF, cùng evidence smoke/rollout. Các file fixture nghiệp vụ tìm thấy thuộc stack Supabase Local synthetic. Hồ sơ production lịch sử không chỉ ra một cặp phiếu đã được duyệt với định danh và chủ sở hữu đối chiếu được cho cùng STAFF. Phạm vi tài khoản đã duyệt không cấp quyền chọn tùy ý một phiếu production. Ca chi tiết vẫn **BLOCKED** và quyết định cutover vẫn **NO-GO**. [Production Validation 02](PRODUCTION-VALIDATION-02.md) · [Business E2E Local](BUSINESS-E2E-01.md)

### Ba GET đối chứng qua NestJS

1. Owner chọn hai phiếu test đã tồn tại và được duyệt. Xác nhận phiếu `own` thuộc chính tài khoản STAFF đã dùng để smoke, phiếu `other` thuộc người khác. Nếu không có đủ hai phiếu phù hợp, dừng ca này.
2. Dùng access token đang còn hạn của STAFF và ADMIN hoặc MANAGER đã duyệt. Trên PowerShell 7, chạy khối dưới đây và nhập từng giá trị tại prompt được che. Cả ba request gọi `GET /api/v1/orders/{id}` trên NestJS. Khối chỉ xuất nhãn ca và HTTP status.
3. Kỳ vọng `own-staff=200`, `other-control=200`, `other-staff=404`. Nếu control khác 200, chưa thể dùng 404 của STAFF làm kết luận về scope. Chỉ gửi ba dòng status.

```powershell
function Read-PrivateValue([string]$Label) {
  ConvertFrom-SecureString (Read-Host $Label -AsSecureString) -AsPlainText
}

function Get-SmokeStatus([string]$Case, [string]$Path, [string]$Token) {
  try {
    $response = Invoke-WebRequest -Uri ("https://smart-wms-api.onrender.com/api/v1" + $Path) `
      -Method Get -Headers @{ Authorization = "Bearer $Token" } `
      -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 20 -ErrorAction Stop
    [pscustomobject]@{ case = $Case; http = [int]$response.StatusCode }
  } catch {
    [pscustomobject]@{ case = $Case; http = 'unavailable' }
  }
}

try {
  $staffJwt = Read-PrivateValue 'JWT test STAFF con han'
  $controlJwt = Read-PrivateValue 'JWT test ADMIN hoac MANAGER con han'
  $ownId = [uri]::EscapeDataString((Read-PrivateValue 'ID phieu cua STAFF da duyet'))
  $otherId = [uri]::EscapeDataString((Read-PrivateValue 'ID phieu khac chu da duyet'))
  if (!$staffJwt -or !$controlJwt -or !$ownId -or !$otherId -or $ownId -eq $otherId) {
    throw 'Missing or invalid test input'
  }
  Get-SmokeStatus 'own-staff' "/orders/$ownId" $staffJwt
  Get-SmokeStatus 'other-control' "/orders/$otherId" $controlJwt
  Get-SmokeStatus 'other-staff' "/orders/$otherId" $staffJwt
} catch {
  Write-Output 'BLOCKED: test inputs unavailable or invalid'
} finally {
  Remove-Variable staffJwt,controlJwt,ownId,otherId -ErrorAction SilentlyContinue
}
```

### Phương án dữ liệu đối chứng production — chờ Owner duyệt

Ưu tiên hai phiếu synthetic đang có nếu Owner xác nhận chủ sở hữu và phạm vi sử dụng. Bộ tài khoản production test STAFF, MANAGER và ADMIN đã đăng nhập và được Nest xác nhận đúng role trong lượt smoke trước. Source cho phép cả ba role tạo nháp và lấy `createdBy` từ verified principal. Có thể dùng STAFF test tạo phiếu `own`, MANAGER test tạo phiếu `other`, và dùng MANAGER hoặc ADMIN làm đối chứng đọc. Kiểm lại role trong cửa sổ thực hiện được duyệt. Approval trước đây bao phủ smoke đọc. [Orders controller](../backend/src/orders/orders.controller.ts)

| Mục để Owner duyệt | Phương án |
| --- | --- |
| Target và dữ liệu | Render `smart-wms-api`, Live `9caf4fe` và project Supabase production đã đối chiếu. Tối đa **hai phiếu và hai dòng**. Dùng một sản phẩm test đã có do Owner chỉ định. Mỗi phiếu INBOUND thủ công, một dòng số lượng dự kiến 1, bỏ vị trí/LOT/HSD nếu fixture cho phép. Nếu thiếu sản phẩm test phù hợp, dừng để Owner quyết định. |
| Ghi dự kiến | Sau duyệt, dùng Nest `POST /api/v1/orders/draft`. Mỗi phiếu có UUID `requestId` riêng giữ tại chỗ. Ghi chú `[TEST 06J2/06M] DO NOT APPROVE` và nhãn `own` hoặc `other`. Nếu mất phản hồi, kiểm tra trạng thái trước khi retry và chỉ dùng lại đúng actor, requestId và payload. Phạm vi ghi chỉ gồm tạo nháp, không FEFO, không approve/confirm, không ghi qua Direct API. [Draft DTO](../backend/src/orders/dto/create-order-draft.dto.ts) · [Orders service](../backend/src/orders/orders.service.ts) |
| Tác động | Source lưu `PENDING`, một dòng với `actualQuantity=0`. Nhánh INBOUND thủ công không thay đổi tồn, reservation hoặc ledger. Hai phiếu vẫn chiếm mã `INB`, xuất hiện trong danh sách và có thể ảnh hưởng báo cáo đếm phiếu. Dặn nhóm kho bỏ qua nhãn test và phân công người quản lý fixture để tránh duyệt nhầm. |
| Đối chiếu | Trong phạm vi đã duyệt, lấy baseline và kiểm sau thao tác cho tồn và lượng reserve của sản phẩm test, xác nhận owner/trạng thái/dòng/actual và đếm reservation/ledger gắn fixture. Kỳ vọng đúng hai phiếu còn `PENDING`, actual 0, không có reservation/ledger gắn fixture và không có biến động tồn do test. Nếu có hoạt động kho đồng thời, đối soát theo ID/ledger trước khi kết luận. Báo cáo chỉ ghi cờ và số đếm. |
| Ba GET | Cùng STAFF gọi `GET /api/v1/orders/{id-own}` → **200**. ADMIN/MANAGER gọi `GET /api/v1/orders/{id-other}` → **200** để chứng minh phiếu tồn tại. Chính STAFF gọi cùng `id-other` → **404**. Giữ ID, JWT và tham chiếu fixture trong cấu hình private. Control khác 200 thì chưa kết luận scope. Nếu STAFF đọc được phiếu ngoài quyền, dừng cutover và báo Owner. |
| Cleanup và recovery | Ưu tiên giữ hai phiếu `PENDING` đến hết 06M trong thời hạn Owner duyệt. Sau khi có đủ bằng chứng hoặc hết hạn lưu, nếu được duyệt cleanup, ADMIN/MANAGER từ chối đúng hai phiếu còn `PENDING` qua `POST /api/v1/orders/{id}/review` với `approve:false` và khóa idempotency riêng cho mỗi phiếu. Source chuyển sang `CANCELLED`, ghi metadata idempotency, giữ phiếu/dòng/mã và không chạm reservation/ledger. Kiểm lại trạng thái, actual, reservation/ledger và tồn, dừng nếu có sai lệch. Nếu cần hard delete, trình riêng SQL, backup, FK/audit, tác động và recovery. |

**Tái sử dụng cho TASK-06M:** giữ hai phiếu/dòng và role test trên cùng project, xác nhận owner/trạng thái trước cửa sổ và kiểm lại sau SQL004. Bằng chứng 06M cần đối chứng qua Direct API đã siết cho cả phiếu và dòng, cùng Nest. STAFF đọc được phiếu/dòng của mình và không thấy phiếu/dòng ngoài scope; ADMIN/MANAGER đọc được đối chứng theo role. Quyền kiểm sau SQL004 thuộc phê duyệt riêng. Nếu lịch 06M vượt thời hạn giữ, Owner quyết định gia hạn hoặc kết thúc fixture. [06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md) · [Runbook SQL004](PRODUCTION-RLS-004-ROLLOUT.md)

**Nội dung chờ Owner duyệt:** chọn cặp hiện có hoặc cho phép tạo đúng hai nháp, chỉ định sản phẩm test và hai role test, operator/cửa sổ, đối chiếu chỉ đọc và backup/recovery phù hợp. Chốt giữ đến 06M hay cleanup sớm, thời hạn và người thực thi. Phạm vi ghi đề xuất chỉ qua Nest; không có SQL ghi. Việc từ chối hai phiếu để cleanup cần được duyệt rõ hoặc duyệt riêng sau 06M. Giữ JWT, mật khẩu và ID ngoài chat.

### JWT hết hạn và route POST legacy

- **JWT hết hạn:** dùng một token do Auth thực sự cấp cho tài khoản test đã duyệt. Chờ qua `exp`, giữ token gốc và không lấy token mới qua refresh. Điều kiện mạnh nhất là token đó từng dùng thành công khi còn hạn. Sau khi nạp hai hàm PowerShell ở trên, dùng khối dưới đây để kiểm `exp` tại máy rồi gọi đúng một `GET /api/v1/products`. Chỉ gửi trạng thái hết hạn đã kiểm và HTTP 401. Unit spec của JWT verifier đã bao phủ chữ ký hợp lệ với expiry quá hạn trong test. [JWT verifier spec](../backend/src/auth/supabase-principal.provider.spec.ts)

```powershell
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

Follow-up này ghi nhận log Owner và trình phương án dữ liệu đối chứng. Dừng tại TASK-06J2 khi chờ Owner duyệt fixture. Client cutover vẫn NO-GO đến khi ca scope STAFF qua Nest có đủ đối chứng. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
