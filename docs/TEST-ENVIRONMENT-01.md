# TEST-ENVIRONMENT-01 — Supabase Local độc lập

Ngày 01/12/2026, Asia/Saigon. Đã được Owner duyệt setup/test và duyệt riêng
delta RLS004. Chỉ sử dụng stack mới `smartwms-business-e2e-01`; không cloud link,
không production credentials/data, không dùng lại rehearsal hoặc dev-postgres.

## Kết quả thiết lập

- Docker Engine29.9.3 hoạt động; Supabase CLI3.4.0 pin ở tooling riêng.
- PostgreSQL image `public.ecr.aws/supabase/postgres:17.12.0.002`, Auth/Gateway/
  PostgREST/mail test riêng. Studio/Storage/Realtime/analytics không khởi động vì
  không cần cho scope business hiện tại; không tuyên bố đã test các thành phần đó.
- Auth/JWKS200, ES256 token thật, Nest readiness200/database connected. Ba tài
  khoản test ADMIN/MANAGER/STAFF login và resolve role DB200.
- 12 bảng model có RLS bật; triggers/functions nền và signup/append-only ledger
  chạy thật. RLS/Direct API regression31/31 sau delta được duyệt.
- Đã kiểm start, stop giữ volume, restart giữ data, và reset **chỉ DB test mới**:
  backup trước reset, bootstrap, seed và khôi phục delta RLS thành công.
- Trước bootstrap có pg_dump custom và pg_restore --list đạt; dump/hash/identity
  nằm trong runtime private. Không đưa Auth backup, mật khẩu hoặc JWK vào Git.
- 8 containers, 8 volumes, 6 networks cũ vẫn giữ ID/tên. Workspace gốc95 mục
  modified/untracked giữ nguyên fingerprint và SHA256138 file đã kiểm.

URLs client chỉ dùng127.0.0.1: API55421, DB55422, shadow55420, mail55424,
Nest3301, Web8181; Studio55423 để dành. Docker CLI hiện publish các cổng stack
trên0.0.0.0/[::] theo mặc định, không phải network sandbox chống truy cập LAN.
Guard buộc runner dùng loopback và kiểm Docker identity; không thay firewall
hoặc Docker settings toàn máy/tài nguyên cũ trong task này.

## Điều kiện máy thành viên

Docker Desktop Linux engine đang chạy, Node24+ (local task dùng26), npm, Git,
Flutter stable và Chrome nếu chạy UI. Có Internet tải images/dependencies.
Không cần PostgreSQL host hoặc cài psql Windows: tools dùng psql/pg_dump trong
đúng container mới. Máy task có15,7GiB RAM, còn80GiB ổD tại preflight; thành viên
cần tự kiểm Docker memory/disk đủ cho stack.

Từ root feature worktree sạch, không sử dụng backend/.env hoặc credentials cloud:

```powershell
npm ci
npm ci --prefix backend
npm ci --prefix test-environment/tooling
npm --prefix backend run prisma:generate
npm --prefix backend run build
node --test scripts/test-environment/target-guard.test.mjs
node scripts/test-environment/control.mjs start
node scripts/test-environment/bootstrap.mjs
node scripts/test-environment/seed.mjs
```

Bootstrap từ chối public app schema không trống, không tự reset/reapply. Guard
từ chối resources trùng ID/tên dù không có Supabase label, cổng đang dùng,
identity/container/image/volume/gateway/Auth không khớp và cloud/mixed config.
Không chạy `supabase db push`, không link project, không gọi remote DB commands.

CLI v3 dùng config.jsonc; template đã commit ở `test-environment/config.json`.
Không thay `supabase/config.toml` hoặc chuỗi migrations rehearsal cũ. Signing
JWK ES256 riêng phải có key_ops sign/verify. Lần setup đầu đã phát hiện thiếu
key_ops khiến Auth unhealthy; cấu hình hiện tại và generator đã sửa.

## SQL được áp dụng và RLS

Bootstrap đọc đúng bốn file/hash trong TEST-ENVIRONMENT-01-PROPOSAL, có đối
chiếu CRLF/LF cho checkout Windows/Linux. Không sửa source SQL lịch sử.
Không chạy toàn chuỗi G3.x/adoption hoặc Prisma db push. Mỗi file có transaction
riêng, không coi toàn bootstrap là atomic. Đã verify đủ12 bảng sau bootstrap.

Baseline tái hiện bypass: STAFF Nest create403 nhưng Direct API201. Owner đã
duyệt riêng `004_direct_api_hardening.review.sql`, SHA256
`0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
Đã xác minh container/target/backup trước áp dụng; xem
[review SQL và recovery](TEST-ENVIRONMENT-01-RLS-REVIEW.md).

Chỉ trên fresh test target đã được Owner cho phép áp dụng cùng delta:

```powershell
$env:WMS_TEST_RLS_APPROVED='0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5'
node scripts/test-environment/apply-rls.mjs
```

Script tạo backup mới trước delta và từ chối reapply nếu đã có helper. Profile
chỉ sửa display fields của mình, role columns bị chặn; business writes qua
Nest, Direct API chỉ đọc theo scope; legacy confirm RPC bị khóa. Delta chỉ
local, chưa được áp dụng production và chưa chứng minh ACL live giống baseline.

## Cấu hình và tài khoản test

`test-environment/runtime/.env.test` được sinh từ **status của stack mới**,
không thừa kế .env cloud. `.env.test.example` đã commit chỉ có placeholders.
Runtime/JWK/accounts/backups/logs/identity bị gitignore; không in status chứa
secrets ra chat hoặc pipeline logs. Frontend chỉ nhận local public URL/anon key.

Seed tạo ba tài khoản `admin/manager/staff@wms-test.invalid` qua Auth Admin API
local với password ngẫu nhiên; signup trigger tạo profile/STAFF registry, seed
gán đúng trusted roles trên DB test. Password chỉ có trong runtime private.
Không chèn giả auth.users, không copy user/stock production. Chạy seed lại chỉ
verify login của ba account đã có; không tự reset/promote dữ liệu không nhận diện.
Business fixture có run prefix và có thể lặp nhiều runs, không tự cleanup records.

GEMINI_API_KEY mặc định trống. Nếu có credential test riêng, điền chỉ vào file
runtime/.env.test rồi restart backend test. Không copy key production. Start
giữ cấu hình AI test rõ ràng trên đúng project; không lấy ambient/cloud key.

Terminal backend và health:

```powershell
node scripts/test-environment/backend.mjs
# Terminal khác
node scripts/test-environment/health.mjs
```

NODE_ENV=test bỏ fallback dotenv cloud. Auth HTTP chỉ được opt-in khi đồng thời
đúng test/project/flag/exact loopback origin; JWT/JWKS/expiry/audience/issuer và
trusted role DB vẫn được kiểm. NODE_ENV=test có thể skip startup connect Prisma,
nhưng readiness thực sự chạy SELECT1 và các business queries đã chạy thật.

## Flutter Web và Playwright

Dùng worktree riêng, không ghi đè .env hoặc sửa Flutter của workspace cũ:

```powershell
git worktree add --detach ../InventoryAssistant-business-web HEAD
node scripts/test-environment/configure-web.mjs ../InventoryAssistant-business-web
Push-Location ../InventoryAssistant-business-web
flutter pub get
flutter build web --debug --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301/api/v1
Pop-Location
node scripts/test-environment/serve-web.mjs ../InventoryAssistant-business-web/build/web
# Terminal khác, tại root worktree chính
node scripts/test-environment/web-business-e2e.mjs
```

configure-web từ chối ghi đè .env khác nội dung. Debug dùng HTTP loopback, không
nới bảo vệ HTTPS của release. Script Playwright buộc Auth/API local, chặn remote
business endpoints; chỉ cho fonts/CDN read nếu Flutter cần. Windows Chrome
default path có sẵn trong script; máy khác đặt PLAYWRIGHT_CHROME_PATH tương ứng.
Không ghi traces/token/header/body Auth. Dùng keyboard events + blur khi nhập
TextField Flutter và semantics group cho header để tránh false timeouts.

## Test, reset và stop

```powershell
node scripts/test-environment/business-e2e.mjs
node scripts/test-environment/rls-e2e.mjs
node scripts/test-environment/export-evidence.mjs
```

Business strict mặc định exit1 vì auto FEFO chưa có. Để kiểm phần contract hiện
có mà vẫn ghi gap riêng, đặt WMS_ALLOW_KNOWN_CAPABILITY_GAPS=true. Cờ này không
cho phép bỏ qua HTTP/DB/RLS failure khác; không đổi FEFO thành PASS.

Dừng đúng backend/Web của mình bằng Ctrl+C trước khi reset/stop DB. Reset dành
riêng stack mới đã được Owner cho phép; không xóa container/volume cũ:

```powershell
$env:WMS_TEST_RESET='smartwms-business-e2e-01'
node scripts/test-environment/control.mjs reset
# Backend/Web có thể khởi động lại, account UUID sau reset sẽ thay đổi.
node scripts/test-environment/control.mjs stop
```

Reset tạo/kiểm backup, dùng `db reset --local --no-seed` trên explicit workdir,
bootstrap+seed và reapply delta RLS đã ghi nhận phê duyệt. Stop chỉ project test,
không --no-backup/-v/prune. Recovery lỗi: giữ runtime/volumes/backup, kiểm private
log; không tự restore đè hoặc đụng resource khác. Restore target mới cần được
xác minh/phê duyệt riêng. Không commit hoặc upload cả runtime để nhờ debug.

## CI và giới hạn

Backend CI chạy generate/validate/build/lint/unit/HTTP/guard. Business Database
Integration dựng Supabase local trên runner Ubuntu mới, bootstrap/seed/RLS,
Nest readiness, API/DB và Direct API regression, upload JSON allowlist rồi stop
đúng stack. Không dùng repository production secrets.

Push/PR kiểm contract hiện có và ghi FEFO gap; workflow_dispatch strict_coverage
true buộc gap làm job fail. Business CI không tự chạy Playwright; UI đã chạy
local thật, cần runner Flutter/Chrome riêng nếu muốn đưa UI vào CI sau này.
Không dùng CI green với known gap để kết luận Production Ready.
