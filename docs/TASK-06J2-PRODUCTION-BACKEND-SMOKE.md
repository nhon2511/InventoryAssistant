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

### Log Gemini của lần smoke hiện có

1. Mở **Render Dashboard → smart-wms-api → Logs**, chọn **Custom** ở bộ lọc thời gian. Chọn `2026-12-04 17:11:25–17:11:40 UTC`, tức **00:11:25–00:11:40 ngày 05/12/2026 (GMT+7)**. Nếu cần, mở rộng nhẹ vùng thời gian và đối chiếu dòng Live với deploy `9caf4fe`. [Render log filters](https://render.com/docs/logging#log-filters)
2. Tìm `ai_read_start` cho `parse_intent` và `query_stock`, rồi lọc theo từng `requestId` để tìm `ai_read_success` và `ai_read_failure` nếu có. Trả về từng `operation`, `requestId`, `model`, `modelVersion`, `attempts`, `durationMs` và `attempt`/`category`/`status` của sự kiện lỗi nếu có. Xác nhận các dòng cùng requestId chỉ chứa metadata được phép. Không gửi log thô.
3. Dùng `attempts` trên dòng success để xác nhận số lần thử do ứng dụng ghi nhận. Chỉ chốt `modelVersion` nếu provider đã trả trường đó và log success có ghi nhận. Nếu hết thời hạn lưu log hoặc trường này không có, giữ trạng thái **BLOCKED** cho bằng chứng tương ứng.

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

Follow-up này rà hồ sơ và chuẩn bị handoff, không gọi lại production hoặc Gemini. Dừng tại TASK-06J2 khi chờ kết quả Owner. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
