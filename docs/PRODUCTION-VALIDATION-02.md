# PRODUCTION-VALIDATION-02 — 01/12/2026

## Kết luận

**Chưa đủ bằng chứng xác nhận Production Ready.** Core read-only APIs đã hoạt
động với token mới của ba role. AI có một lần HTTP 503 thực tế; chưa có staging
được chỉ định để nghiệm thu nghiệp vụ ghi. Runtime GEMINI_MODEL chưa được đọc
độc lập từ Render. Các bản vá trong nhánh này chưa được merge/deploy.

Target: https://smart-wms-api.onrender.com/api/v1. Thời gian trong báo cáo là
Asia/Saigon; timestamps JSON là UTC. Bằng chứng nằm trong
`validation/production-validation-02-api.json` và `validation/production-validation-02-web.json`.
Audit trước/sau lưu ở `validation/production-validation-02-audit.json`.

## TASK-PROD-01 — Repository Validation

- GitHub API xác nhận [PR #23](https://github.com/nhon2511/InventoryAssistant/pull/23)
  đã merge lúc 19:45:03 ngày 01/12/2026, head `463c5c4`, merge commit
  `852a33fba2cbdf45240e46a5ba3507e9197a14cc`.
- `git fetch origin` cập nhật origin/main đến đúng merge commit trên. Không
  checkout/pull đè workspace đang có nhiều thay đổi chưa commit.
- Tạo worktree `InventoryAssistant-validation-02` từ origin/main trên nhánh
  `codex/production-validation-02`. Workspace InventoryAssistant cũ giữ nguyên.
- Owner xác nhận SHA deployment Render Live là
  `852a33fba2cbdf45240e46a5ba3507e9197a14cc` trong chat. SHA khớp origin/main.
  Đây là xác nhận của Owner; health response không có SHA, GitHub deployments
  API không trả record. Chưa có chứng cứ độc lập từ Render API/dashboard/log.
- Combined commit status API của PR head không có status entries; không dùng
  kết quả này làm bằng chứng CI đã PASS.
- Không merge PR, deploy, sửa Render Environment hoặc push main.

## TASK-PROD-02 — Authentication Validation

Đăng nhập Supabase bằng ba demo credentials có sẵn trong file gitignored,
lấy token mới; không in token/password, không sửa roles hoặc user metadata.

| Kiểm tra production | HTTP | Kết quả |
|---|---|---|
| Login ADMIN/MANAGER/STAFF | 200 từng role | Có token mới |
| GET /auth/me/role | 200 từng role | Đúng ADMIN/MANAGER/STAFF |
| Thiếu token trên role và cả 7 nhóm business GET | 401 | PASS |
| JWT malformed và JWT ba phần không hợp lệ | 401 | PASS |
| Role versus trusted_user_roles | Không áp dụng | Khớp ba role |

Đối chiếu role dùng Prisma transaction `SET TRANSACTION READ ONLY` qua cấu hình
DB local hiện có, theo subject UUID của session vừa đăng nhập. Điều này chứng
minh kết quả khớp DB được cấu hình local; không chứng minh DATABASE_URL trên
Render giống cấu hình local. Source AuthModule ở SHA đã xác nhận dùng
DatabaseBackedPrincipalProvider, đọc role từ DB mỗi request.

HTTP E2E cô lập dùng guards và database-role resolver thật, fake ports:
401 trước role DB; STAFF tạo product bị 403, service không được gọi; ADMIN và
MANAGER qua policy; đổi role DB có hiệu lực với cùng token; DB role lỗi giữ 503;
Gemini lỗi trả 503. JWT unit tests kiểm chữ ký sai, expiry, issuer, audience,
service-role và metadata không được dùng để tự cấp quyền.

Không gọi mutation endpoint production để ép 403, không gây DB outage hoặc
thay JWT signing settings. Vì vậy 403 và expiry được xác minh local, chưa có
bằng chứng live 403 hoặc token có chữ ký hợp lệ nhưng thực sự đã hết hạn.
401 trong browser là response giả lập có chủ đích, không phải chứng cứ revocation.

## TASK-PROD-03 — API Validation

| GET endpoint | ADMIN | MANAGER | STAFF | Dữ liệu quan sát |
|---|---|---|---|---|
| /health/liveness | 200 public | — | — | process sống |
| /health/readiness | 200 public | — | — | database connected |
| /health | 200 public | — | — | database connected |
| /products | 200 | 200 | 200 | 16 sản phẩm |
| /locations | 200 | 200 | 200 | 15 vị trí |
| /inventory/stock | 200 | 200 | 200 | 9 dòng tồn |
| /orders | 200 | 200 | 200 | ADMIN/MANAGER 19; STAFF 16 |
| /warehouse/ledger | 200 | 200 | 200 | 25 dòng |
| /warehouse/reports | 200 | 200 | 200 | 16 dòng |
| /warehouse/dashboard | 200 | 200 | 200 | Có snapshot |

Dashboard totalProducts/totalStockQuantity/totalReserved khớp report cho từng
role tại lúc đọc. Không khẳng định tính nhất quán snapshot khi có concurrent
writes. Khác biệt số phiếu STAFF phù hợp source lọc createdBy; số lượng riêng
lẻ chưa chứng minh toàn bộ object-level authorization.

Đây là smoke test list/read và kiểm tổng hợp, chưa bao phủ mọi detail/filter/
pagination, tải lớn hoặc toàn bộ dữ liệu lịch sử. Không tạo/sửa/xóa sản phẩm,
vị trí, phiếu, tồn kho, ledger, role hoặc schema production.

## TASK-PROD-04 — Gemini AI Validation

- Source ở merge SHA đọc GEMINI_MODEL, trim và fallback
  `gemini-3.5-flash-lite`; regression kiểm override đúng. Chưa đọc Environment
  hoặc modelVersion của request thực trên Render, nên chưa đóng PASS runtime model.
- GET model metadata trực tiếp từ Google bằng credential local: HTTP 200,
  `models/gemini-3.5-flash-lite`, có `generateContent`. Đây là availability cho
  credential local, không suy diễn cấu hình/quota credential Render.
- POST /ai/parse-intent, cả ba role: HTTP 200 cho ba câu tiếng Việt,
  phân loại đúng query_stock, report, create_order. Chỉ phân tích ý định tạo
  phiếu; không gọi create-draft hay xác nhận phiếu.
- POST /ai/query-stock với SKU có dữ liệu: HTTP 200 cả ba role; tổng quantity
  khớp available stock `quantityOnHand - quantityReserved` từ REST.
- SKU không tồn tại: lần đầu 200 cả ba role; lần mở rộng ADMIN/MANAGER 200,
  STAFF 503. Lần mở rộng lúc 20:05:19 đạt **63/64 checks**, giữ nguyên failure
  trong JSON. Không tự retry để đổi failure thành PASS.
- POST /ai/parse-intent với text rỗng: HTTP 400 cả ba role.
- Unit và HTTP regression kiểm thiếu key/provider error trả 503, không giả
  kết quả successful unknown hoặc zero stock. Chưa xác định nguyên nhân 503
  live (provider/quota/network/DB) vì chưa có log correlation phía Render.

## TASK-PROD-05 — Flutter E2E

Build Flutter Web release từ worktree sạch với NEST_API_BASE_URL trỏ HTTPS
Render, phục vụ local tại 127.0.0.1:8086. Asset .env chỉ lấy SUPABASE_URL và
SUPABASE_ANON_KEY công khai; không đóng gói backend secrets.

Playwright Chrome headless dùng context riêng cho từng role. Runner chặn mọi
business mutation ngoài hai POST AI chỉ đọc; không ghi traces, tokens, request
headers hoặc response business bodies vào artifact. Chỉ login/logout thay đổi
auth session theo nội dung kiểm thử được yêu cầu.

Các hạng mục kiểm tra: protected route trước login; login và role; dashboard/
stock, products, locations, inbound/outbound, reports; quyền hiển thị nút thêm
product; AI parse/query; loading, error, session 401, logout và protected route
sau logout. Lần cuối **51/51 checks PASS** cho cả ba role, không console error
hoặc failed API request ngoài fault injection. JSON web ghi kết quả cuối cùng
và network status đã loại secrets. Kết quả này không nghiệm thu nghiệp vụ ghi
hoặc chất lượng hướng dẫn phiên hết hạn.

Dashboard UI dùng stock/catalog/orders và tổng hợp client. ReportsScreen dùng
LoadWarehouseReportUseCase đọc Products/Locations/Stock/Orders; không gọi
/warehouse/reports hoặc /warehouse/dashboard. Hai API aggregate này đã được
kiểm riêng ở TASK-PROD-03, không tuyên bố UI trực tiếp sử dụng chúng.

Lỗi 401/503 được inject trong Playwright, không gây sự cố production. Console
errors và request cancellations do fault injection được tách khỏi diagnostic
luồng bình thường. 401 được hiển thị bằng thông báo lỗi chung, chưa có hướng
dẫn phiên hết hạn rõ ràng và chưa tự chuyển login; không thấy retry vô hạn.
Đây là hạn chế UX chưa được sửa trong nhánh này.

Nghiệp vụ ghi qua Flutter/Playwright: **BLOCKED**, chưa có staging/test target
riêng được chỉ định trong phiên này. Không chạy các demo scripts cũ có CRUD/
receive/ship/count trên production. HTTP E2E fake ports không thay thế DB E2E.

## TASK-PROD-06 — Security Hardening

| npm audit | Trước | Sau |
|---|---|---|
| Toàn backend | 35: 2 low, 27 moderate, 6 high | 34: 2 low, 27 moderate, 5 high |
| --omit=dev | 4 high | 3 high |
| Critical | 0 | 0 |

Vá Effect 3.21.0 → 3.22.1 qua override chỉ trong @prisma/config. Đây là nâng
minor cùng major, thay dependency pin của upstream có chủ đích; không nâng
Prisma major. Lockfile chỉ đổi Effect. Regression chạy PoC ReDoS trong child
process timeout 5 giây, kiểm valid input và nonmatching 5.000 ký tự.
[Advisory Effect](https://github.com/advisories/GHSA-7589-6fvf-x4pw) xác nhận
bản vá 3.22.1. Prisma generate/validate, build/lint, unit và HTTP tests đạt.

Ba high trong omit-dev còn lại: deepmerge-ts, @prisma/config và prisma; đây
là một advisory gốc và các package bị ảnh hưởng, không phải ba exploit riêng.
Prisma CLI là devDependency nhưng optional peer của @prisma/client nên còn
trong phân loại audit production. Source/dist backend không import trực tiếp
Prisma CLI, deepmerge hoặc Effect trên request path đã rà; đây là đánh giá
reachability bằng source, chưa phải bằng chứng runtime artifact Render.
[Deepmerge advisory](https://github.com/advisories/GHSA-ggr8-5vv4-36mx) yêu cầu
recursive object graphs, JSON thuần không tạo được điều kiện đó. Patch cần
deepmerge-ts 8 (major) hoặc upgrade Prisma; chưa ép override API major.

Hai high khác thuộc dev tooling @nestjs/mau: tmp 0.0.33 qua external-editor
và undici 6.20.1. tmp cần untrusted đường dẫn/prefix khi dùng tooling;
undici có các đường WebSocket/TLS/client response, gồm
[TLS bypass advisory](https://github.com/advisories/GHSA-2m5v-pch6-74hx).
Không thấy mau được import từ HTTP application. Chưa kiểm artifact Render
có loại tooling, và không suy luận Node built-in fetch đã vá từ npm audit.
Chưa khẳng định không khai thác được; cần quyết định nâng tooling/dependency
và xác minh artifact riêng. Không dùng npm audit fix --force.

Đã sửa AllExceptionsFilter: unexpected Error không trả raw message/name ra
client, dùng HTTP 500 generic; giữ nguyên thông báo HttpException chủ đích.
Có unit regression cho Error/TypeError/non-Error và HTTP regression cho lỗi
DB/SDK giả lập. Bản sửa chỉ bảo vệ response; không thay đổi chính sách log nội bộ.

## TASK-PROD-07 — Final Regression

| Kiểm tra | Kết quả |
|---|---|
| Backend unit | 38 files, 204 tests PASS |
| HTTP E2E | 2 files, 28 tests PASS, fake ports |
| Prisma generate / validate | PASS 6.19.3; validate dùng URL synthetic, không query DB |
| Backend build / lint | PASS |
| Flutter analyze | No issues found |
| Flutter tests có dart-define API | 167 PASS, không skip |
| Flutter Web release build trỏ Render | PASS |
| Playwright read-only production | 51/51 PASS; các giới hạn UX nêu trên |
| Live read-only API mở rộng | 63/64, 1 AI 503 thực tế |
| Write E2E staging/test DB | BLOCKED |

Lần đầu Flutter analyze/test thiếu asset .env trong worktree mới: đã tạo asset
chỉ chứa public Supabase config rồi chạy lại đạt. Lần test không dart-define
có 1 skip cấu hình sẵn; lần cuối truyền dart-define đã chạy đủ 167 tests.
Web build có cảnh báo wasm dry-run từ dependency image; JS release build đạt,
chưa tuyên bố hỗ trợ Wasm. Những lần browser đầu có false negatives do kiểm
request mới trong khi Riverpod dùng cache, kỳ vọng nhầm aggregate endpoint và
đo loading quá sớm; runner đã sửa cách đo, không sửa ứng dụng để che lỗi.
Một lần chạy trung gian timeout ở bước session của MANAGER và bootstrap STAFF,
lưu tại `validation/production-validation-02-web-previous.json`. Runner trước
dùng delay cố định rồi bật accessibility; bản cuối chờ Flutter semantics
placeholder/host thực sự xuất hiện sau load trước khi dùng accessible locators.
Lần cuối không còn các timeout này; không xóa evidence lần thất bại.

## Commits và cách chạy lại

Nhánh `codex/production-validation-02`, mỗi micro-task được review diff, kiểm
tra và push riêng. Các thay đổi không có migration/schema/Render config.

- `a326f4a` test(production): add read-only role and API validation runner
- `e48e659` fix(security): sanitize unexpected HTTP error responses
- `44d3036` test(auth): cover HTTP role changes and failure classifications
- `c4ca80c` fix(deps): patch Effect ReDoS in Prisma configuration dependency
- `88f5e2a` test(ai): compare production AI quantities with read-only stock responses
- `ea5b001` test(web): validate production read flows and controlled auth failures

Commit tài liệu bằng chứng được ghi trong git log của nhánh;
không tự ghi SHA commit chứa chính tài liệu này. Không tạo commit giả.

PowerShell, cấu hình credentials chỉ đọc từ thư mục local gitignored:

```powershell
$env:VALIDATION_CONFIG_ROOT='D:/HOC_2026_2027/AIPRODUCT/InventoryAssistant'
# Từ backend/: node scripts/validate-production-readonly.mjs
# Từ root sau khi build/serve Web tại 127.0.0.1:8086:
node scripts/validate-production-web.mjs
```

Runner API ghi `.env.production-validation.json` ở cwd; Web ghi
`.env.web-validation.json`. Chỉ copy artifact đã review vào docs/validation.
Không publish credential files hoặc nguyên build artifact có cấu hình private.

## Việc còn thiếu để nghiệm thu

1. Render deployment/log hoặc metadata model để xác nhận độc lập SHA và
   GEMINI_MODEL thực; điều tra AI 503 với request correlation đã loại secrets.
2. Chỉ định staging/test DB riêng và tài khoản được phép ghi; chạy luồng
   tạo/duyệt/xác nhận/hủy, nhập/xuất/kiểm kê, ledger/idempotency và UI tương ứng.
3. Cải thiện thông báo session hết hạn, kiểm refresh/revocation thật và live
   RBAC deny trong môi trường được phép ghi.
4. Xử lý/đánh giá chấp nhận rủi ro các high còn lại và xác minh artifact runtime.
5. Review/merge/deploy các bản vá chỉ sau khi được phê duyệt, rồi kiểm tra lại
   production trên SHA mới. Không dùng local PASS thay chứng cứ deployment.
