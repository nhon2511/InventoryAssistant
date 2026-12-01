# PRODUCTION-STABILIZATION-01 — 2026-12-01

## Kết luận hiện tại

**Production BLOCKED về kết nối DB/xác thực ứng dụng.** Process sống không đồng
nghĩa backend sẵn sàng. Không đổi Environment, database, branch main hoặc deploy.
Các bản sửa nằm trên codex/production-stabilization-01, chưa chạy trên Render.

## Source và bảo toàn workspace

Fetch origin/main xác nhận đúng commit deploy:
`43f14a944f5eaa25840f619e3f2185de376e5ab5`.
Tạo worktree riêng InventoryAssistant-production-stabilization-01 từ commit này.
Workspace InventoryAssistant cũ giữ nguyên thay đổi/untracked; không stash/reset/
checkout đè, không gom code local của thành viên vào branch sửa lỗi.
Đã đọc AGENTS, system-architecture, code-standards và source/test liên quan.

## Kiểm tra production chỉ đọc

Target: https://smart-wms-api.onrender.com, prefix /api/v1.

| Kiểm tra | Kết quả | Diễn giải |
|---|---|---|
| GET health/liveness | 200 ok | Process đáp ứng, không kiểm tra DB |
| GET health/readiness | 503 not_ready / disconnected | SELECT1 không thành công |
| GET health | 200 degraded / disconnected; environment production | Overview không thay readiness |
| GET products không token | 401 | Bảo vệ đúng |
| Auth login Supabase bằng 3 demo accounts | Thành công | Chỉ dùng credential local; không log token/password |
| Products/locations/stock/role/dashboard với token từng role | 401 cả3 role | Không nghiệm thu được phân quyền hoặc đọc business data qua Render |
| POST ai/parse-intent với từng token demo | 401 cả3 role | Chưa đến AI, chưa chứng minh Gemini key trên Render hoạt động |
| CORS OPTIONS từ localhost8081 | 204, wildcard origin | Không phải blocker trong lần kiểm tra browser này |

Chỉ GET/catalog/auth login và prompt AI tổng hợp, không gọi endpoint ghi hàng/phiếu,
seed, SQL write, migration hoặc test fixture trên production. Những probe401 của
task này có thể tạo thêm log401 tương ứng; không dùng chúng để kết luận traffic ngoài.

## PRISMA_SKIP_CONNECT

Toàn bộ vị trí tìm thấy (loại .env, generated/build và node_modules khỏi tìm kiếm):

- backend/src/prisma/prisma.service.ts, onModuleInit: khi NODE_ENV=test hoặc chuỗi
  PRISMA_SKIP_CONNECT chính xác `true`, bỏ qua startup $connect.
- backend/src/prisma/prisma.service.spec.ts: test skip, lifecycle, readiness thật.
- docs/audits/TASK-DB-02_BACKEND_CONFIGURATION_REPORT.md §§2/3.4: lý do offline/test.

Đây là cờ bỏ startup-connect, không phải cờ ngắt mọi query. checkHealth luôn gọi
SELECT1 và Prisma có thể tự kết nối lúc query. Vì vậy true không đủ để giải thích
readiness503; đổi false cũng không sửa sai mật khẩu/URI/network/schema.

Repo không ghi bằng chứng vì sao operator đã đặt true riêng trên Render. Suy luận
hợp lý là dùng chế độ offline để cho process khởi động; không coi đó là lịch sử
operator đã được xác minh. Cấu hình runtime thật nên false (hoặc bỏ biến), nhưng
Owner/operator cần đối chiếu DATABASE_URL đúng trước. Không đổi tự động trong task.

## JWT và401

bearerToken yêu cầu đúng Bearer + JWT ba phần. Provider JWKS kiểm chữ ký ES256/RS256,
issuer đúng project, audience authenticated, exp/nbf, subject UUID, role authenticated.
Không tin profiles.role hoặc app_metadata để cấp quyền; đọc trusted_user_roles mỗi
request. Legacy HS256 không được chấp nhận bằng JWKS; chế độ auth-server có code
nhưng AuthModule hiện chọn JWKS. Không yêu cầu JWT secret để sửa JWT bất đối xứng.

Token STAFF mới được xác minh JWKS độc lập ở local thành công. Kết nối local bằng
cấu hình private đã có đọc PG17.11 thành công. Điều này không chứng minh Render
có cùng SUPABASE_URL hoặc DATABASE_URL.

Lỗi source xác minh được: guard bắt mọi exception và đổi thành401, kể cả Prisma
lỗi lúc resolve role. Do readiness503, DB-role outage là một nguyên nhân có căn cứ;
chưa loại trừ Render dùng sai SUPABASE_URL hoặc cấu hình mạng/JWKS. Không có quyền
đọc Environment/Render Shell/log đầy đủ nên chưa chốt exception gốc của từng401.

Bản sửa: role DB unavailable/corrupt trả503 generic, invalid/missing token vẫn401.
Không cấp quyền khi DB lỗi, không bỏ guard. Có regression tests cho missing token,
invalid token và role-authority503. Chưa deploy nên production vẫn có hành vi cũ.

## Flutter và request lặp

NestApiClient lấy token mỗi request, gửi Authorization Bearer và chặn local khi
không có session. Không có vòng retry HTTP trong client. Product/stock/order
providers chuyển Failure thành StateError; không thấy Timer polling401 trong các
luồng đã rà. Riverpod mặc định không retry Error/ProviderException
([tài liệu](https://riverpod.dev/docs/concepts2/retry)); không kết luận chỉ từ retry:null.

Regression: thiếu session =>0 HTTP; server401 =>1 HTTP, không tự retry.
Playwright Chrome headless trực tiếp, Web build từ worktree sạch trỏ Render:
trước login protected requests0; sau STAFF login role request401 đúng1; sau thêm
8giây vẫn1, giữ login form. Không tái hiện retry vô hạn. Chưa có sanitized access
logs/time/path/client correlation để nhận diện nguồn mọi request401 operator thấy.
Các test negative HTTP e2e cũng cố ý tạo log401; phải phân biệt build/test logs và
runtime access logs. Không khẳng định toàn bộ log hiện tại là do test.

## Schema và SQL đã áp dụng

Prisma Client được generate từ worktree origin/main. Catalog READ ONLY qua cấu
hình local đã xác nhận: 12 model tables không thiếu table/column; không có cột
required nào đang nullable. 6 bảng bổ sung (ledger, idempotency, role authority,
reservations, role audit, order override audit) đều có. Các SQL delivery001–003
được đối chiếu với source/model và báo cáo áp dụng trước đó. Không chạy lại SQL.
Đây là kiểm tra hiện diện/nullability, không phải full semantic diff mọi FK/index/
CHECK. Render chưa kết nối nên không chứng minh target/catalog phía Render trùng.

## Gemini

Commit deploy hard-code gemini-2.5-flash; GEMINI_MODEL trên Render bị bỏ qua.
Query stock AI còn Product/InventoryItem/Location PascalCase và cột cũ.
Bản sửa đọc GEMINI_MODEL (fallback gemini-3.5-flash-lite), dùng public snake_case,
available quantity = on_hand-reserved. Lazy client cho phép core startup khi AI
chưa cấu hình; AI calls thiếu key hoặc provider lỗi trả503, không giả unknown/0.
Unit mock kiểm model override, thiếu key, provider failure và query schema đúng.
Gemini production vẫn NOT VERIFIED do request bị401. Không đoán key đang thiếu
hay sai; cần kết nối/xác thực Render trước để gọi lại.

## Dependency audit

| Phạm vi | Trước | Sau compatible update |
|---|---|---|
| Toàn backend | 36: 2low,27moderate,6high,1critical | 35: 2low,27moderate,6high,0critical |
| omit dev | 4high | 4high |
| omit dev và optional | Không dùng làm baseline | 0 advisory trong dependency classification này |

cross-spawn dev7.0.6 →7.1.2, nằm trong supported semver range; test/build/lint đạt.
[Advisory](https://github.com/advisories/GHSA-ghv9-86vm-4v8m) mô tả Windows command
injection, patched từ7.1.0. Không suy diễn Linux Render bị khai thác theo đường này.

6high còn lại: prisma/@prisma/config/deepmerge-ts/effect và tmp/undici. Hai gói cuối
qua tooling @nestjs/mau. Prisma CLI là dev dependency nhưng optional peer của
@prisma/client nên audit omit-dev vẫn tính vào cây production. Các fix tự động được
npm đề xuất gồm Prisma7 major hoặc thay version mau; không ép nâng/override major
trong task ổn định này. Không dùng audit fix --force. Omit-optional0 chỉ là phân loại
audit, chưa chứng minh artifact Render đã loại CLI hoặc runtime tối giản chạy được.

## Kiểm thử

- Backend unit:35 files,195 tests đạt; HTTP e2e17 tests mocks đạt.
- Prisma generate6.19.3, Nest build, backend lint đạt.
- Flutter tests167 đạt; analyze không issue; build Web debug trỏ Render đạt.
- Playwright chỉ login/read, không chạy các scripts demo tạo dữ liệu trên Render.
- Các sửa đổi chưa merge/deploy. Không tuyên bố production ổn định từ local PASS.

## Environment cần Owner/operator đối chiếu

| Tên | Giá trị/hành động | Bằng chứng/giới hạn |
|---|---|---|
| PRISMA_SKIP_CONNECT | `false` | User báo hiện true; khuyến nghị runtime thật, không tự sửa |
| NODE_ENV | `production` | Health hiện phản ánh production; giữ nguyên |
| DATABASE_URL | Sao chép đúng URI Session pooler đã kiểm tra từ backend/.env qua kênh private, TLS require | Không in URI/password; chưa đọc được giá trị Render; đây là blocker chính cần kiểm tra |
| DIRECT_URL | Giữ URI hợp lệ tương ứng nếu Prisma CLI cần | Không thay DATABASE_URL cho query runtime |
| SUPABASE_URL | Đúng project origin đang cấp token demo | Không gửi project ref/host trong báo cáo; chưa so giá trị Render |
| API_PREFIX | `/api/v1` | Public endpoints đã xác nhận prefix này |
| GEMINI_MODEL | `gemini-3.5-flash-lite` | User đã thêm; chỉ có tác dụng sau khi deploy bản sửa đọc biến |
| GEMINI_API_KEY | present và valid, server-only | Không biết giá trị Render; chưa kiểm thử Gemini qua guard được |
| SUPABASE_ANON_KEY / JWT_SECRET | Không cần bổ sung chỉ để JWKS hoạt động | Anon chỉ cần nếu chủ động dùng auth-server mode; không đổi mode tự động |
| SUPABASE_SERVICE_ROLE_KEY / ROLE_PROVISIONER_ADMIN_IDS | Chỉ cần API quản trị cấp role | Không cần cho login/read inventory bình thường; không đưa vào Flutter |

Trong Render Shell, nếu có quyền, chạy `node scripts/check-database.mjs` để lấy
code lỗi đã che thông tin (P1000 auth, P1001 reachability...) và metadata chỉ đọc.
Không chạy db push/migrate/reset. Không gửi nguyên URI/log chứa credentials.
Sau khi DB hoạt động, Health Check Path `/api/v1/health/readiness` phù hợp để kiểm
tra readiness thực ([Render docs](https://render.com/docs/health-checks)); chưa đổi
Dashboard trong task. CORS hiện wildcard không chặn browser test; không nới CORS
hoặc auth để chữa401. Cần merge/redeploy riêng do Owner quyết định rồi kiểm tra lại.

Task chưa thể đóng PASS production cho đến khi readiness200, các role được resolve
và GET dữ liệu/Gemini qua Render được xác minh. Phần bị chặn nằm ở quyền truy cập
Environment/logs và việc triển khai source mới; không cần tạo service hoặc đổi DB.
