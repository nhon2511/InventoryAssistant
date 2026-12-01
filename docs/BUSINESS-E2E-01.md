# BUSINESS-E2E-01 — Kết quả 01/12/2026

## Kết luận

**Môi trường test riêng đã hoạt động và kiểm thử ghi thật. Chưa xác nhận
Production Ready hoặc hoàn tất toàn bộ business coverage.** Contract hiện có
đạt88/89 API/DB assertions; auto FEFO là1 gap chưa triển khai. RLS31/31,
Playwright23/23, backend241 unit/28 HTTP E2E và Flutter170 tests đạt.

Tất cả ghi dữ liệu, reset, seed, RLS delta và user provisioning trong phiên này
chỉ trên Supabase Local `smartwms-business-e2e-01`. Không dùng production
credentials/data, không đổi Render Environment, không SQL/migration production,
không push main, không force push, không merge/deploy. Hướng dẫn tái tạo:
[TEST-ENVIRONMENT-01](TEST-ENVIRONMENT-01.md).

## TEST-ENVIRONMENT-01 — Bằng chứng môi trường

Docker29.9.3, CLI3.4.0, PostgreSQL17.12.0.002, project/container/volume/network
mới và ports riêng. Preflight không trùng resources; backup custom trước SQL,
pg_restore --list đạt. Bootstrap đúng bốn file/hash đã trình, đủ12 model tables
có RLS; Auth/JWKS200 và ES256 JWT thật, Nest readiness200/database connected.
Ba test accounts riêng ADMIN/MANAGER/STAFF resolve role DB200.

Đã kiểm stop giữ volume → start lại → reset local có backup → bootstrap/seed →
reapply RLS được duyệt → health/business regression. Các file reset riêng chỉ
được thực thi sau target identity và explicit project flag, không remote flags.
Không dùng synthetic Auth schema để thay thế platform Auth trong các kết quả này.

Workspace gốc95 modified/untracked giữ fingerprint và SHA256138 file. Tài nguyên
cũ trước khi tạo stack mới: 8 containers,8 volumes,6 networks, đều còn ID/tên sau
test/reset. dev-postgres và rehearsal cũ tự chạy khi Docker khởi động theo restart
policy; task không sửa/stop/reset chúng. Hai worktrees task tách khỏi workspace gốc.

## BUSINESS-E2E-01 — API đối chiếu PostgreSQL

Bằng chứng [API/DB JSON](validation/business-e2e-01-api.json): **89 checks,
88 PASS,1 gap FEFO**. Không đổi gap thành PASS. Các SQL assertions dùng Prisma
trên URL loopback đã qua guard và Docker identity. HTTP statuses thực tế:

| Nghiệp vụ | Kết quả chính |
|---|---|
| Auth/roles | Ba role200; thiếu/sai JWT401; role lấy từ trusted_user_roles |
| Products | Create201, update200, duplicate409; MANAGER delete403; ADMIN delete204; referenced delete409; DB khớp |
| Locations | Create201, update200, unique409, disposable delete204; DB khớp |
| Inbound | Draft201 chưa ledger; STAFF review403, MANAGER review201, owner complete200; tồn/ledger đúng |
| Outbound | Draft/review/complete201/201/200; reserved tăng rồi consumed, on_hand giảm đúng |
| Cancel | Confirmed cancel200, reserved được giải phóng |
| LOT/HSD | Hai lô/hạn riêng, sai HSD review409; không trộn identity |
| FEFO | **GAP**: workflow yêu cầu chỉ định lô; chưa tự phân bổ theo hạn |
| Tồn âm | Ship quá available422; DB không âm; constraint/transaction giữ invariant |
| Stocktake | STAFF403, MANAGER200, replay200 không nhân đôi; stale409; ledger actor/reason/delta đúng |
| Ledger | API200 khớp DB; direct update bị append-only trigger chặn |
| Reports/dashboard | API200; on_hand/reserved/product totals khớp aggregate DB tại thời điểm đọc |
| Audit | ADMIN override có đúng order/actor/reason; completed status được đối chiếu |
| Ownership | STAFF không xem detail phiếu người khác:404 |
| Concurrent requests | Hai ship7 trên stock10:200 và422, còn3; không oversell |
| Same-key concurrency | Hai receive cùng key:201/201 nhưng DB tăng đúng một lần |
| Rollback | Multi-line reservation có line sau thiếu hàng:409, không partial reservation, order vẫn PENDING |
| Idempotency | Replay confirm/count không thêm ledger; cùng key khác payload409 |
| AI draft | Create201, chưa đổi tồn; detail PENDING → review201 → complete200 → DB COMPLETED |

Đã sửa bug AI draft ghi DRAFT trong khi review chỉ nhận PENDING. Regression
unit và API thật kiểm phiếu AI đi tiếp workflow bình thường, không tự retry ghi.
LOT/HSD identity đã kiểm; chưa chứng minh toàn bộ quy tắc hàng hết hạn hoặc
FEFO tự phân bổ. Có nhiều runs/fixtures synthetic, không copy dữ liệu thật.
Snapshot assertions không phải stress/load test hoặc chứng minh mọi interleaving.

## RLS và SECURITY-HARDENING-02

Lần đầu84 assertions có82 PASS: tái hiện STAFF Nest create403 nhưng Direct API
create201 trên baseline legacy. Owner đã duyệt riêng delta004 SHA256
`0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
Đã kiểm lại file/backup/target trước áp dụng; backup checksum và recovery trong
[review](TEST-ENVIRONMENT-01-RLS-REVIEW.md). Không áp dụng delta lên production.

[RLS regression JSON](validation/business-e2e-01-rls.json) **31/31 PASS**:
ba role đọc catalog200; direct create/update/delete403; profile display update204;
profile role escalation403; trusted role table403; RPC cũ403; STAFF không đọc
phiếu khác qua REST (200 với mảng rỗng), MANAGER/ADMIN đọc được. Nest JWT/DB role
vẫn200 và requests bị chặn không tăng product count.

Dependency audit mới sau compatible override undici6.20.1→6.29.1:
all33 (3low,26moderate,4high), omit-dev3high,0critical. Three production entries
là deepmerge-ts/@prisma/config/prisma cùng một advisory gốc. tmp còn ở tooling.
Không dùng force fix/major override. Có regression TLS callback, Prisma
generate/validate/build/lint đạt. Phân tích reachability và giới hạn:
[SECURITY-HARDENING-02](SECURITY-HARDENING-02.md).

## AUTH-UX-01 và Playwright toàn workflow

[Web JSON](validation/business-e2e-01-web.json) **23/23 PASS**, Chrome headless,
Flutter Web debug từ worktree riêng với Auth/API local. Đã thực hiện bằng UI:
MANAGER login → product/location create → inbound draft/approve/complete →
outbound draft/approve/complete → count7→8 → reports → AI missing-key503 →
401 mô phỏng → đăng nhập lại; STAFF và ADMIN login/quyền điều khiển/logout.
Stock/ledger/order status kiểm lại bằng SQL, không chỉ nhìn thông báo thành công.
Requests business ngoài local bị chặn; không ghi token/header/traces.

Phiên hết hạn nay giữ typed Failure/status từ repository đến AsyncValue và
hiện thông báo Việt + nút Đăng nhập lại; widget gọi signOut và router về login.
403 có thông báo riêng, lỗi lạ vẫn generic. Wrapper là Error để giữ hành vi
Riverpod không retry lỗi này tự động; không render raw exception. Có3 widget
regression về expiry/403/sanitization/retry; build_runner tạo generated files,
không sửa .g.dart bằng tay.

Không có unexpected console error, failed API request hoặc external business
request ở lần Web cuối. AI thiếu test key503 và 401 injection là lỗi chủ đích,
không che lỗi production. 401 Web không phải chứng cứ JWT thật đã hết hạn hoặc
logout token revocation. JWT expiry/signature/issuer/audience có unit regression.

Các lần Web trước timeout tại form hoặc reports được giữ trong
[previous attempts](validation/business-e2e-01-web-previous.json). Runner đã sửa
cách nhập Flutter TextField bằng keyboard/blur và dùng semantics group header
reports thay exact text không tồn tại. Không xóa failure để tạo cảm giác pass
ngay lần đầu; chưa xem23 checks là nghiệm thu mọi UI/action/viewport.

## AI-RELIABILITY-01

Đã bổ sung timeout4s/attempt, tối đa2attempts, budget generation9s, SDK1attempt
để tránh nhân retry; phân biệt configuration/model/timeout/rate_limit/upstream/
network/database và invalid response. Chỉ retry read generation phù hợp; không
retry create-draft hoặc transaction ghi. Logs chỉ category/status/model/correlation/
attempt/duration, không key/prompt/raw SDK/Prisma exception. Localized503.

Runtime local thực ghi model gemini-3.5-flash-lite, configured=false,
timeout4000/budget9000/maxAttempts2. Focused30/30 tests dùng SDK installed và
transport synthetic. Không có Gemini test key riêng nên chưa test provider
Google thật trên stack mới. Nguyên nhân503 production cũ và runtime model Render
**vẫn chưa xác định độc lập**, thiếu correlated logs; không suy đoán từ retry
hoặc local PASS. Xem [AI-RELIABILITY-01](AI-RELIABILITY-01.md).

## Backend CI và Business Database Integration CI

- [Backend CI 46663135225](https://github.com/nhon2511/InventoryAssistant/actions/runs/46663135225):
  SUCCESS trên code SHA09d96fe; generate/validate/build/lint/unit/HTTP/guard.
- [Business DB CI 46663135070](https://github.com/nhon2511/InventoryAssistant/actions/runs/46663135070):
  SUCCESS trên SHA09d96fe; runner Ubuntu mới, Docker/Supabase/PG thật, bootstrap/
  seed/delta RLS/readiness/API/DB/RLS, sanitized artifact và cleanup stack test.
- Push/PR cho phép ghi FEFO gap riêng để chạy contract hiện có. Manual dispatch
  strict_coverage=true không bỏ qua gap; không coi green này là đủ full coverage.
- Business CI chưa bao gồm Flutter/Playwright; Web23/23 là kiểm thực tế local.
  Không merge/deploy để làm workflow chạy. Lần thử dispatch khi file chưa có
  trên default branch trả404; sau khi thêm push/PR event, workflows chạy thật
  thành công trên feature branch. Không tuyên bố workflow chuẩn bị sẵn là đã chạy.

## Final Regression

| Kiểm tra | Bằng chứng cuối |
|---|---|
| Guard | 25/25 PASS, reject cloud/mixed và sai target trước client |
| Backend unit | 41 files,241/241 PASS |
| HTTP E2E | 2 files,28/28 PASS, fake ports |
| Prisma generate/validate | PASS6.19.3, DLL lock trước đó đã giải quyết bằng dừng đúng API test |
| Backend build/lint | PASS |
| Flutter analyze | No issues found |
| Flutter tests có dart-define | 170/170 PASS, không skip |
| Flutter Web debug + release build | PASS; release kiểm build HTTPS example.invalid, không deploy |
| Business API/PostgreSQL | 88 PASS +1 FEFO gap, strict chưa PASS |
| Direct API RLS/JWT | 31/31 PASS |
| Playwright local write workflow | 23/23 PASS |
| Backend/Business DB remote CI | SUCCESS, links phía trên |

Không chạy lại production write/seed/migration. Local API/Web đang có thể dùng
với stack test mới; dừng theo hướng dẫn, giữ runtime/volumes/backup.

## Commits mới từ checkpoint 04fe4cb

- 2a8e85c feat(test-env): guarded Auth và bỏ cloud env fallback trong test
- 535e6ca feat(test-env): lifecycle/bootstrap/seed local
- ade372e test(business): API/DB workflow và tái hiện RLS bypass
- 854aff4 docs(security): trình delta SQL/backup/recovery
- 9cdfb78 test(security): RLS31 checks sau duyệt
- 1001c43 fix(deps): vá Mau undici/TLS
- 5b44988 fix(ai): retry/timeout/diagnostics an toàn
- 486db92 fix(auth-ui): typed failure và đăng nhập lại
- c5d18d9 fix(ai): draft PENDING reviewable
- a42d971 ci(backend): backend và business integration workflows
- ffb9e1d fix(test-env): Auth gateway identity và name collision
- 97d71bf test(web): UI ghi thật và session recovery
- b7dd703 fix(test-env): chỉ nhận AI key test rõ ràng, không fallback cloud
- 61c6c63 feat(ai): runtime metadata model/policy server-only
- 09d96fe ci(business): artifact an toàn và FEFO gap hiển thị rõ
- 8ce8eaf docs(ai): bằng chứng và giới hạn reliability
- e08dbd4 docs(security): audit/reachability/residuals
- f3f4065 docs(test-env): hướng dẫn tái tạo/reset/recovery

Commit chứa báo cáo/evidence này xem git log nhánh codex/production-validation-02;
không ghi SHA tự tham chiếu. Các commit đã push riêng, không commit giả/force/main.

## Việc còn thiếu

1. Triển khai và nghiệm thu auto FEFO nếu đó là yêu cầu bắt buộc; hiện chỉ explicit
   LOT/HSD. Không tự thay contract hoặc gọi tính năng chưa có là PASS.
2. Gemini test credential riêng, correlated logs và runtime model evidence của
   deployment Render để kết luận provider availability/nguyên nhân503 lịch sử.
3. Xử lý3 high production và tmp ngoài phạm vi update tương thích hiện tại;
   cần micro-task nâng/loại tooling có kiểm Prisma/artifact riêng.
4. Bổ sung Playwright vào CI nếu cần toàn workflow trên CI, thêm load/stress và
   expiry/revocation JWT live. Current smoke/concurrency nhỏ không thay các test đó.
5. Review các changes và quyết định merge/deploy riêng. SQL004 chỉ được duyệt
   cho test mới, không có quyền áp dụng production từ phiên phê duyệt này.
