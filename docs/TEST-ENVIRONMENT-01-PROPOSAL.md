# TEST-ENVIRONMENT-01 — Đề xuất và kiểm tra trước phê duyệt

Ngày 01/12/2026, Asia/Saigon. **Chưa tạo/chạy/sửa database hoặc container.**
Đã đọc PRODUCTION-VALIDATION-02, AGENTS.md, PROJECT_ROADMAP,
system-architecture và code-standards. Đây là checkpoint chọn môi trường;
không phải báo cáo BUSINESS-E2E đã PASS.

## Giai đoạn 1 — Repository, PR và CI

- [PR #24](https://github.com/nhon2511/InventoryAssistant/pull/24) đã MERGED lúc
  20:16:54; head `2b909fad440d1357879b62f33c9f723358c8132d`, merge commit
  `f673d03b24e6393d51d0a4fca95714e81aa44be2`.
- [Flutter CI run 46654106811](https://github.com/nhon2511/InventoryAssistant/actions/runs/46654106811)
  SUCCESS: generation, kiểm generated diff, analyze và test đều SUCCESS.
  Supabase Preview SKIPPED. Workflow này không chạy backend hoặc business DB E2E.
- Fetch origin/main thành công. Trước micro-task mới, HEAD `2b909fa` là ancestor
  của origin/main `f673d03`, cây file giống hệt; không còn diff PR chưa tích hợp.
  Vì PR đã merge, mergeable UNKNOWN không phải bằng chứng có conflict.
- Xác minh đủ 7 commit cũ: a326f4a, e48e659, 44d3036, c4ca80c, 88f5e2a,
  ea5b001, 2b909fa. `git diff --check origin/main...HEAD` sạch tại checkpoint.
- Tiếp tục trên nhánh được chỉ định `codex/production-validation-02` trong
  worktree InventoryAssistant-validation-02. Không merge/deploy hoặc push main.
  PR #24 đóng rồi; các commit mới không tự trở thành một PR đang mở.
- Worktree InventoryAssistant gốc vẫn ở `a18641d`, có 95 mục modified/untracked
  khi kiểm tra. Không stash/reset/cherry-pick hoặc stage các file đó.
- Production SHA vẫn là thông tin Owner cung cấp: `852a33f...`. Việc main đã
  merge PR #24 không chứng minh Render tự deploy `f673d03`; không suy diễn SHA mới.

## Giai đoạn 2 — Docker và PostgreSQL Windows

| Kiểm tra chỉ đọc | Bằng chứng thực tế |
|---|---|
| Docker Desktop | Đã cài, file version 4.100.1.247138 |
| Docker CLI | 29.9.3, context desktop-linux |
| Docker Compose | v5.7.1 |
| Docker engine | Không kết nối được pipe dockerDesktopLinuxEngine; Server=null |
| Windows service | com.docker.service Stopped |
| WSL | docker-desktop, WSL2, Stopped |
| dev-postgres / volumes / images | Chưa kiểm kê được vì engine tắt; không kết luận container đã mất |
| PostgreSQL service/process | Không tìm thấy ở lần kiểm tra hiện tại |
| psql / pg_dump / supabase CLI | Không thấy trong PATH; PostgreSQL/18/bin lịch sử cũng không còn |
| Tài nguyên host | RAM 15,7 GiB, 16 logical CPUs; C còn 149,4 GiB, D còn 80,0 GiB |
| Cổng dự kiến | Không có listener tại 55420–55424, 3301, 8181 lúc kiểm tra |

Chưa khởi động Docker: engine khởi động có thể tự chạy container cũ theo restart
policy. Cần phê duyệt bước khởi động này trước; không tự dừng container khác nếu
chúng tự chạy. Sau khi engine lên mới đọc container ID, image, mounts, volumes,
networks, ports và restart policy, không in container Env chứa secrets. Chỉ cho
phép tạo stack mới khi đã xác nhận không trùng bất kỳ resource hiện có nào.
Dung lượng host chưa chứng minh Docker/WSL được cấp đủ RAM hoặc images tương thích.

## So sánh hai phương án

| Tiêu chí | PostgreSQL Docker độc lập | Supabase Local qua Docker |
|---|---|---|
| Prisma, SQL, transaction, locks | Phù hợp nếu cùng PG17/schema | Phù hợp nếu cùng PG17/schema |
| Auth thật, login/refresh/logout, JWT/JWKS | Thiếu Auth service; phải bổ sung | Có thành phần Auth của stack |
| auth.users, auth.uid(), auth.jwt() | PG thuần không cung cấp | Có platform schemas/functions |
| RLS qua user JWT/PostgREST | Cần tự lắp và cấu hình | Có thể kiểm qua Auth + Data API |
| Triggers/functions nghiệp vụ | Có nếu bootstrap đủ | Có nếu bootstrap đủ |
| Flutter login → API → DB | Không đủ nếu chỉ một postgres container | Phù hợp hơn cho E2E đầy đủ |
| Tài nguyên, vận hành | Nhẹ hơn | Nhiều containers hơn; cần kiểm tài nguyên |
| Giá trị kiểm thử | SQL/adapter/concurrency | Auth, RLS, API, DB và UI xuyên suốt |

**Đề xuất Supabase Local riêng**, không tái sử dụng dev-postgres hoặc project
smartwms-phase35-local. Dùng CLI quản lý stack Docker trước; không tự viết lại
Compose đầy đủ khi chưa cần. CLI hỗ trợ project_id/ports riêng theo
[Supabase local development](https://supabase.com/docs/guides/local-development/cli/getting-started)
và [cấu hình CLI](https://supabase.com/docs/guides/local-development/cli/config).
Registry hiện trả Supabase CLI 3.4.0; dự kiến pin version này trong tooling test
riêng sau phê duyệt, rồi kiểm version/config thực tế. Chưa cài hoặc tải images.

### Phát hiện tương thích phải xử lý

1. `supabase/config.toml` hiện là project rehearsal cũ, Auth/API/Studio disabled,
   port DB54322. Không bật/sửa project này để dùng cho business tests.
2. Bộ migrations gốc chứa chuỗi review/adoption và giả định shape G3.x. Không
   chạy toàn bộ chuỗi, không tiếp tục Gate 1/5, không tạo adoption markers.
3. Harness `backend/test/local-postgres/rehearse.ps1` tạo auth.users/functions
   giả, trust auth, có `--rm` và cleanup stop. Không chạy lại cho nhiệm vụ này;
   nó không chứng minh login/JWKS/RLS platform thật và không phù hợp yêu cầu giữ data.
4. SupabasePrincipalProvider đã có opt-in HTTP loopback test, nhưng AuthModule
   chưa truyền option đó. RoleProvisioningService cũng chỉ chấp nhận HTTPS.
   Cần thay đổi nhỏ kèm tests: chỉ NODE_ENV=test + flag rõ + origin local đúng;
   không bỏ signature/issuer/audience/expiry/role DB checks.
5. JWT local phải thực sự được Auth phát hành ES256/RS256 và verify qua JWKS.
   Dùng signing keys riêng gitignored; không tự ký token thay login và không
   nới production sang chấp nhận HS256. Tham khảo
   [JWT signing keys](https://supabase.com/docs/guides/auth/signing-keys) và
   [CLI signing key config](https://github.com/supabase/cli/blob/develop/apps/cli/src/shared/init/testdata/templates/config.toml).
6. AppModule hiện có fallback đọc .env/backend/.env; runner test phải chọn file
   test rõ ràng, không thừa kế credentials cloud. Flutter bootstrap đọc asset
   .env: cần build workspace test riêng với asset public local, không ghi đè .env cũ.
7. NestApiClient chặn HTTP trong release; E2E local HTTP dùng Flutter Web debug,
   giữ nguyên bảo vệ HTTPS của release. Không vô hiệu authentication để chữa lỗi.
8. Baseline repo có policy authenticated USING(true)/WITH CHECK(true) và quyền
   gọi legacy confirm_outbound_order. Đây là source lịch sử, chưa chứng minh live
   production còn các quyền đó. Test phải kiểm trực tiếp Data API/RPC bypass,
   ghi FAIL khi có thể vượt quyền; không âm thầm đổi ACL test rồi gọi là parity.
9. Chưa tìm thấy thuật toán FEFO trong phạm vi source outbound/orders đã rà;
   có LOT/HSD và đối chiếu identity. Không tự khẳng định FEFO đã được triển khai.

## Phương án cụ thể xin phê duyệt

### Phạm vi và danh tính môi trường

- Workdir mới dự kiến `test-environment/runtime/`, Supabase project_id
  `smartwms-business-e2e-01`; không link cloud project.
- Supabase API 127.0.0.1:55421, PostgreSQL 127.0.0.1:55422,
  shadow55420, Studio55423, mail test55424; Nest3301, Flutter Web8181.
- PG major17; pin image/version/digest sau khi CLI resolve, trước ghi application
  data. Nếu trùng tên/cổng/volume hoặc không đủ tài nguyên: dừng và báo, không
  thay thế container/DB cũ. Chỉ dùng resources nhận diện thuộc stack mới.
- Một database test độc lập trong container mới. Không dùng DB5432/54322 cũ;
  không clone data, Auth users, JWT keys hoặc mật khẩu production.
- .env.test backend/server-only và frontend test public config tách riêng;
  .env.test.example chỉ placeholders, cần exception gitignore riêng cho example.
  Mật khẩu DB/user/JWK/service key sinh local, không xuất chat/Git/build frontend.

### SQL ứng dụng dự kiến, backup, tác động và recovery

Sau platform bootstrap thật và preflight xác nhận public app tables còn trống,
chạy **đúng bốn file hiện có**, theo thứ tự dưới đây, chỉ trên stack mới. Không
dùng Prisma db push thay SQL vì sẽ thiếu triggers/policies/functions. Bảng hash
là SHA256 của working-copy bytes Windows tại checkpoint, cần đối chiếu trước chạy.

| Thứ tự | File SQL đã đọc | SHA256 |
|---|---|---|
| 1 | supabase/migrations/20261128100000_baseline_public_app.sql | 478276f3c5bff94320b2130dffe3a1c0dc589bfc079b0b7d9e77e416c6fb62ef |
| 2 | backend/sql/delivery/001_complete_backend_schema.sql | 3fece3e0535563a5ffcb6f05f730ef43a4c63606836d205dbbba1015129a1a4c |
| 3 | backend/sql/delivery/002_order_override_audit_review.sql | 6e92dd3769aa126154e3784b563b1e4a8132b41ce1dba9f516d12130d915e447 |
| 4 | backend/sql/delivery/003_signup_profile_review.sql | 8ba0892ac7ddb94a1178ff4e2a970b565d176b0c15f15ad27af74017d190d631 |

Tác động: tạo 6 bảng ứng dụng nền cùng triggers/policies/RPC lịch sử, sau đó thêm
5 bảng nghiệp vụ, cột approval/completion và constraints, bảng override audit và
signup trigger. Không sửa định nghĩa auth.users; signup trigger ghi profiles và
trusted_user_roles STAFF. Không backfill/promotion tài khoản production.
Các file có transaction riêng: nếu file sau lỗi thì các file trước đã COMMIT;
không gọi cả chuỗi là một transaction atomic. Không tự chạy lại hoặc reset.

Trước file đầu: lấy metadata target/container/volume/PG và snapshot platform
local mới bằng pg_dump từ container (không cần cài psql host). Lưu dump/hash/
manifest ngoài Git, kiểm pg_restore --list. Snapshot public-only không đủ phục
hồi Auth; cần backup database local liên quan và giữ volume. Không đụng volume
dev-postgres hoặc backup production. Trước mỗi lần bootstrap tiếp theo cần xác
định trạng thái/backup mới; không apply lên stack đã có dữ liệu ngoài fixture.

Recovery mặc định: dừng đúng processes/stack mới và giữ nguyên volumes/logs/dump;
không dùng docker rm, prune, compose down -v, db reset, stop --no-backup, DROP DB
hoặc restore đè. Nếu bootstrap lỗi, giữ để điều tra; muốn làm lại tạo stack tên
khác sau khi được duyệt danh tính mới. Restore vào DB mới riêng cần phê duyệt
riêng; không ảnh hưởng tài nguyên cũ. Không có thao tác khôi phục production.

Seed sau bootstrap chỉ dữ liệu synthetic: 3 users ADMIN/MANAGER/STAFF local,
profile và trusted role theo user UUID thật, sản phẩm/vị trí/lô có run prefix,
HSD theo anchor date của fixture. Tạo user qua Auth API; không chèn giả auth.users.
Seed phải nhận diện dữ liệu của mình, chạy lại có kiểm tra idempotence, không
truncate/xóa dữ liệu có sẵn. Chi tiết seed DML được review trước khi chạy.
Tài khoản postgres chỉ ở tooling/server; RLS phải được kiểm bằng JWT user thật,
không dùng kết quả query admin để kết luận RLS PASS. Runtime grants test nào cần
thêm phải có SQL review cụ thể, không tự cấp BYPASSRLS hoặc nới quyền clients.

### Cơ chế ngăn nhầm production

Đã có pure guard `scripts/test-environment/target-guard.mjs`, kiểm cả DB/direct
URL/Auth/Nest/Web, NODE_ENV=test, project_id chính xác và reject ambient libpq/
cloud-control config. **25/25 node tests PASS**, gồm cloud target, mixed DB/Auth,
userinfo trick, sai port/DB/role, URL query đổi host, thiếu password và metadata.
Thông báo lỗi cố định, không in URL/key/password. Module không mở kết nối nào.

Guard mới chưa được nối vào launcher/seed/E2E vì môi trường chưa được phê duyệt;
không coi đây là bảo vệ runtime hoàn chỉnh. Sau phê duyệt, mọi runner phải gọi
guard trước tạo client và kiểm Docker container/image/volume identity thực,
database name/version/schema, issuer/JWKS. Manifest identity nằm ngoài DB/Git,
không tạo adoption marker trong database. Playwright chặn mọi business request
ngoài local allowlist, bao gồm Supabase cloud và Render. Không cho override
allowlist bằng biến tùy ý. SQL bootstrap cần cả approval và target preflight.

## Micro-task tiếp theo và acceptance criteria

| Micro-task | Acceptance/test trước commit và push |
|---|---|
| ENV-01 discovery/proposal | PR/CI, engine status, phương án/SQL/backup/recovery có bằng chứng; không DB write |
| ENV-02 guard | 25 negative/positive tests PASS; không network hoặc secrets output; đã hoàn tất |
| ENV-03 isolated stack sau duyệt | Không trùng resources; PG17/Auth/API health; restart giữ data; chỉ stop stack mới |
| ENV-04 bootstrap/seed sau duyệt | Hash SQL đúng, backup kiểm được, đủ 12 model tables/triggers/functions; seed tái tạo, không reset |
| ENV-05 Nest/Flutter test config | Explicit test env; HTTP local chỉ opt-in test; JWT thật/DB role; .env cloud không fallback |
| ENV-06 health/start/stop tooling | Kiểm identity trước client; không đọc Env secrets; stop không xóa volume; negative targets bị chặn |
| BIZ-01..18 | API/DB/UI assertions theo bảng dưới, test thất bại giữ evidence; không auto mark PASS |
| AI-01 | Phân loại lỗi an toàn, timeout/retry bounded cho read-only; không retry create-draft |
| SEC-02 | Audit before/after, compatibility tests, RBAC/leakage và session UX regression |

Mỗi thay đổi độc lập có Conventional Commit, test và review diff trước push.
Không tạo thêm commit chỉ để tăng số lượng. Không merge/deploy tự động.

## Giai đoạn 3 — BUSINESS-E2E-01 acceptance matrix

Chỉ chạy sau khi ENV-03..06 chứng minh stack độc lập. Mỗi case lưu HTTP status,
expected/actual, DB invariant và role; không log tokens/password/PII. UUID dùng
đối chiếu nội bộ, artifact công khai chỉ aggregate/booleans đã review.

| # | Nghiệp vụ | Bằng chứng cần có |
|---|---|---|
| 1 | Product CRUD | Create/update/read khớp DB; delete fixture chưa tham chiếu; unique/referenced delete bị chặn |
| 2 | Locations | CRUD/unique barcode; đối chiếu identity, ràng buộc khi có tồn/phiếu |
| 3 | Inbound draft | Header/lines/actor/LOT/HSD đúng; chưa biến động tồn/ledger |
| 4 | Inbound approve/complete | STAFF không duyệt; MANAGER duyệt; owner hoàn tất; stock/ledger atomic |
| 5 | Outbound draft | Đúng lines/actor; draft không tự trừ tồn |
| 6 | Reservation | Approve tăng reserved đúng; cancel giải phóng; available=on_hand-reserved |
| 7 | Outbound complete | On_hand giảm, reservation consumed, ledger một lần |
| 8 | LOT/HSD/FEFO | Không lẫn lô/HSD; nhiều lô để kiểm chọn theo hạn. Thiếu FEFO ghi gap, không tự giả lập PASS |
| 9 | Non-negative | Xuất quá available bị từ chối; DB không âm/reserved không vượt on_hand |
| 10 | Stocktake | Actor/lý do/delta đúng; stale và dưới reserved bị từ chối |
| 11 | Ledger | Balance/delta khớp; không update/delete; trace order/line/actor |
| 12 | Reports/dashboard | Tổng khớp stock/reserved/low-stock tại snapshot; scope STAFF đúng |
| 13 | Audit | Approve/complete/override và role audit đúng actor, status, reason; user không tự sửa audit |
| 14 | 3 roles | 401 thiếu/sai/expired JWT, 403 vượt quyền; STAFF không đọc phiếu người khác; direct Data API/RPC bypass tests |
| 15 | Concurrent/rollback | Barrier requests tranh cùng hàng; chỉ lượng hợp lệ thành công; lỗi giữa transaction không partial write |
| 16 | Idempotency | Replay cùng key một tác động; key/payload khác conflict; concurrent replay không nhân đôi ledger |
| 17 | AI create-draft | Local DB only; draft chưa đổi stock; input/error; không auto retry mutation; replay behavior ghi đúng thực tế |
| 18 | Playwright full workflow | Login → CRUD → inbound/outbound/count → report/AI → logout; network, console, loading/error/session; đối chiếu DB |

## Giai đoạn 4 — AI-RELIABILITY-01

Chưa thể chốt nguyên nhân 503 cũ: artifact chỉ có status; parse/query hiện catch
generic rồi log chung, query-stock gộp cả DB/Gemini trong cùng catch. Không có
request correlation và log Render được cấp để phân loại timeout/429/upstream/
model configuration. Không gọi lại nhiều lần rồi suy diễn nguyên nhân lịch sử.

Sau checkpoint: thêm diagnostics server-only allowlist category/status/attempt/
duration/model, không prompt/key/body/stack nhạy cảm; kiểm runtime model bằng
local server config đã resolve và response metadata nếu SDK hỗ trợ. Runtime
Render cần log/deployment evidence từ Owner; không đổi Environment hoặc deploy.
Timeout và retry phải có overall budget, giới hạn attempts, xét Retry-After;
kiểm SDK retry để tránh nhân tầng. Chỉ retry generation read-only khi phù hợp,
không retry create-draft hoặc transaction ghi thiếu idempotency. Regression
fake timeout, 429, upstream5xx, config/model4xx và message localized.

## Giai đoạn 5 — SECURITY-HARDENING-02

Baseline lịch sử: omit-dev3 high (deepmerge-ts/@prisma/config/prisma cùng một
chuỗi), toàn backend5 high thêm tmp/undici qua mau. Cần audit mới trước thay
dependency; không coi số cũ là audit mới đã chạy. Chọn compatible updates,
không ép major/force, kiểm Prisma/schema/CLI và runtime artifact. Tách tooling
vulnerabilities khỏi reachability request path nhưng không bỏ qua cảnh báo.

Rà RLS/Data API/RPC, server RBAC, JWT, exception response/log và asset/build
secrets. Sửa session-expiry UX Flutter có typed failure/localized message và
widget/Playwright regression; không render raw exceptions. Các thay đổi runtime
AI/security chưa thực hiện tại checkpoint đề xuất môi trường này.

## Quyết định cần Owner phê duyệt và trạng thái hiện tại

Xin duyệt **Supabase Local riêng** với scope: khởi động Docker để kiểm kê, tạo
stack mới đúng danh tính/cổng trên nếu không trùng, cài tooling test pin version,
bootstrap đúng SQL đã liệt kê sau backup/preflight, chuẩn bị seed/config/scripts
và chạy ghi synthetic trên test target đã xác minh. Không tái sử dụng/stop/delete
dev-postgres; không reset/restore đè/đổi schema hoặc Env production.

Hiện ENV discovery + pure guard hoàn tất; ENV setup/seed và BUSINESS-E2E ghi dữ
liệu **chờ phê duyệt**. Inventory container thực còn bị chặn bởi engine tắt.
AI runtime log investigation còn thiếu evidence phía Render; AI/security code
và final regression là việc tiếp theo, chưa tuyên bố hoàn tất. Production Ready
vẫn chưa được xác nhận. Approval này không tự cho phép merge/deploy hoặc sửa
ACL khác với SQL đã review; nếu phát hiện cần SQL mới sẽ trình diff/impact trước.
