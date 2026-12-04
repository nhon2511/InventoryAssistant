# RELEASE-HARDENING-03 — Báo cáo ngày 02/12/2026

**Chưa xác nhận Production Ready.** FEFO và regression Local đạt; production
vẫn có bypass RLS, ba high npm production và thiếu evidence cho nguyên nhân AI503.
Không merge/deploy, không migration/ghi dữ liệu nghiệp vụ production.

## TASK-01 — Release Compatibility Review

Đã review đủ19 commit `04fe4cb..694f95f`, fetch origin/main=f673d03 và kiểm merge
tree không conflict. PR24 đã merge trước phase này; không có PR mới đang mở.
Owner xác nhận Render Live=f673d03b24e6393d51d0a4fca95714e81aa44be2, không phải
branch HEAD mới. Matrix từng commit, dependencies và backward compatibility ở
[RELEASE-COMPATIBILITY-03.md](RELEASE-COMPATIBILITY-03.md).

Backend mới không cần SQL004 để chạy: Prisma schema không đổi; production DB
connection là owner, FORCE RLS=false. SQL004 chỉ thay client grants/RLS/RPC.
FEFO optional DTO giữ manual payload cũ. Frontend FEFO phải sau backend; legacy
Direct DML clients phải cutover trước SQL004 hoặc có maintenance được duyệt.

## TASK-02 — Auto FEFO

Đã hoàn thiện planner/service/UI, không SQL/schema change. Ngày kho UTC+7,
HSD hôm nay hợp lệ, expired bị loại, available trừ reservation, chia nhiều LOT,
tie LOT/ID ổn định, không HSD cuối. Manual workflow được giữ; review/confirm
không cho xuất LOT hết hạn. Draft không reserve; duyệt khóa/kiểm lại stock,
stale/concurrent conflict409. Replay fingerprint và reservation/ledger không trùng.

Bổ sung khóa cấp mã tháng để bốn draft thuộc pool khác nhau tạo song song đều
201 với mã riêng. Business E2E135/135, bao gồm đối chiếu PostgreSQL thực,
rollback/idempotency/concurrency, không còn gap FEFO88/89. UI FEFO multi-LOT
đã duyệt/hoàn tất với ledger thực. [AUTO-FEFO-03.md](AUTO-FEFO-03.md).

## TASK-03 — Production RLS Rollout Preparation

Đã tính lại SQL004 SHA256 đúng
`0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
Read-only catalog xác nhận sáu authenticated ALL=true policies và grants;
legacy RPC có EXECUTE cho anon/authenticated. STAFF token được Nest xác nhận
STAFF200 nhưng Direct API GET phiếu người khác trả200 và có hàng: bypass đọc
đã được chứng minh, không chạy production write/RPC probe.

Backup private public/auth193040 bytes đã dump/list/schema-extract; hash và
ACL/recovery/preflight/smoke được ghi ở
[PRODUCTION-RLS-004-ROLLOUT.md](PRODUCTION-RLS-004-ROLLOUT.md).
Chưa restore rehearsal vào DB vì không được copy dữ liệu thật sang test;
cần recovery target/approval riêng, managed backup/PITR, RTO/RPO và client
cutover trước migration. Không tự rollback về broad grants gây mở lại bypass.
**SQL004 vẫn chỉ áp dụng trên Local, chưa áp dụng production.**

## TASK-04 — Gemini Reliability

Owner cung cấp log query-stock503 lúc01/12/2026 13:05:17, timezone chưa xác nhận.
Source Live SHA f673d03 dùng catch chung cho DB/map/prompt/provider/response,
không đủ bằng chứng quy upstream/model. Thiếu key ở source này có message khác
ngoài try; vẫn chưa gắn incident timestamp với đúng deployment SHA.

Đã bổ sung structured operation start/requestId/stage/duration cho DB/provider/
response validation, không key/token/prompt/stock data.32 deterministic AI tests
PASS; no retry draft mutation, bounded read generation2×4s trong budget9s.

Retest production duy nhất hai request read-only, cách5s, không retry:

| Endpoint | UTC 02/12/2026 | HTTP | Duration | Kết quả |
|---|---|---|---|---|
| parse-intent |02:15:04.545Z|200|1084ms| Hiểu câu tiếng Việt, query_stock |
| query-stock |02:15:10.636Z|200|1739ms| SKU giả không tồn tại, items rỗng, answer có nội dung |

Không lưu response text/dữ liệu kho. Hai200 không xác nhận runtime model cụ thể,
không đổi kết quả63/64 lịch sử. Model config Owner báo trước đó là
gemini-3.5-flash-lite; runtime model/modelVersion, historical category/status/
attempt/duration vẫn cần Render logs. Test key riêng chưa xác nhận. Cách lấy
evidence và cấu hình test ở [GEMINI-RELIABILITY-03.md](GEMINI-RELIABILITY-03.md).

## TASK-05 — Security Hardening

Audit backend mới có6 high đầu phase do advisory minimatch mới. Nâng compatible
Nest CLI12.0.12→12.0.15, minimatch11.0.5→11.0.9; regression compile32000 segments
trong bounded child process đạt. Không dùng audit fix --force.

Audit cuối: toàn backend33 (3low/26moderate/4high), omit-dev3high. Ba production
entries Prisma/config/deepmerge cùng một root advisory; patch cần major khác,
không ép override. tmp tooling high cũng còn. Phân tích từng advisory còn lại,
reachability, mitigation và giới hạn artifact production ở
[SECURITY-HARDENING-03.md](SECURITY-HARDENING-03.md).
HTTP exception leakage/RBAC, Local RLS/JWT, typed expired-session UI đã regression.

## TASK-06 — Final Regression

Chỉ ghi trên smartwms-business-e2e-01, backend3301, Auth55421, DB55422, Web8181.

| Kiểm tra thực tế | Kết quả |
|---|---|
| Backend unit |258/258 PASS |
| HTTP E2E |33/33 PASS |
| Business API/PostgreSQL integration |135/135 PASS, strict; không bỏ qua capability gap |
| RLS/JWT / Direct API ba role |31/31 PASS |
| Target guards cloud/mixed/identity |25/25 PASS |
| Gemini deterministic |32/32 PASS (subset unit) |
| Flutter analyze |No issues found |
| Flutter tests với NEST_API_BASE_URL define |173/173 PASS,0 skip |
| Flutter Web release build |PASS; compilation với HTTPS placeholder, không phải artifact deploy |
| Playwright Chrome/Flutter kết nối Local |28/28 PASS; UI manual+FEFO, ledger, session/logout/RBAC |
| Browser diagnostics |0 console/page errors,0 failed backend requests,0 unexpected external hosts |
| Local health |Auth200, JWKS200, readiness200, PostgreSQL17,12 bảng RLS |

Playwright dùng debug Web cho loopback HTTP vì NestApiClient release yêu cầu
HTTPS. Release build là compile gate riêng; không khẳng định đã chạy release
artifact qua HTTP hoặc dùng cloud credentials trên test. Một lần rerun gặp
dropdown Flutter semantics chỉ expose entries đang nhìn thấy khi fixtures tích
lũy; đã sửa runner scroll menu và rerun đạt28/28, không reset DB để làm test đạt.

CI trên code cuối aedf7f4 đều completed/SUCCESS:

- [Backend CI](https://github.com/nhon2511/InventoryAssistant/actions/runs/46794313549): SUCCESS, SHA aedf7f4.
- [Business Database Integration](https://github.com/nhon2511/InventoryAssistant/actions/runs/46794313281): SUCCESS, SHA aedf7f4.
- [Flutter CI](https://github.com/nhon2511/InventoryAssistant/actions/runs/46794313330): SUCCESS, SHA aedf7f4.

Không dùng CI cũ của PR24 thay cho CI code mới. JSON allowlist kết quả thực tế:
[evidence/RELEASE-HARDENING-03.json](evidence/RELEASE-HARDENING-03.json).

## Bảo toàn workspace và tài nguyên

Workspace gốc vẫn95 modified/untracked entries;138 files đối chiếu SHA256 đều
không đổi. Chỉ stage verified files trong worktree validation. Private backup,
account/config/token, .env và raw metadata/logs không commit.

Old containers/volumes và custom networks giữ identity theo inventory baseline.
Default Docker bridge có ID khác baseline01/12, Created02/12 08:34:32 (+07);
không suy diễn rằng default network ID bất biến qua vòng đời Engine. Không có
lệnh rm/prune/restore/reset tài nguyên cũ trong phase này; write targets chỉ
stack mới được guard. Production backup dùng helper mới tự xóa, không dùng
container/database rehearsal cũ. Không có dữ liệu thật được copy vào test.

## Thứ tự rollout và phần còn bị chặn

1. Owner review/approve backend; rollout backend tương thích trước.
2. Owner approve frontend; cutover business DML qua Nest, xử lý legacy clients.
3. Refresh backup/drift checks, restore rehearsal trên recovery target được duyệt,
   rồi trình approval riêng cho SQL004 production; áp dụng chỉ sau approval.
4. Post-migration read-only verification, production write canary chỉ khi có
   approval dữ liệu/cách cleanup riêng; giám sát logs/RLS/RBAC/health.

Còn chặn: migration approval/cutover/recovery rehearsal; ba high production
chưa vá; Gemini runtime model và nguyên nhân503 lịch sử thiếu correlated logs,
dedicated Gemini test key chưa xác nhận. Không tự đổi Render Environment,
không merge/deploy, không xác nhận Production Ready.

## Danh sách commit phase này

19 commit sau694f95f dưới đây đã push; commit báo cáo cuối phase được ghi bằng
HEAD trong phản hồi bàn giao. Không có empty/fake commit.

| SHA | Conventional Commit |
|---|---|
| 4c509e1 | feat(inventory): define deterministic FEFO allocation and expiry policy |
| c1113fe | feat(orders): resolve FEFO drafts atomically and revalidate outbound expiry |
| 12cb062 | test(orders): verify atomic FEFO allocation against isolated PostgreSQL |
| 62ff1f1 | feat(orders-ui): offer automatic FEFO allocation alongside manual LOT selection |
| d5a9ce7 | fix(deps): update Nest CLI and regress long wildcard compilation |
| a7f5a4f | ci(business): require all database business cases without capability exemptions |
| 8513edf | chore(security): inspect production RLS and Direct API exposure read-only |
| c93d6f2 | chore(release): create private read-only production backup with archive verification |
| 6706fa3 | ci(flutter): validate feature branches and build release web artifacts |
| e029605 | test(web): complete automatic multi-LOT FEFO workflow against local database |
| aed2141 | docs(release): review nineteen commits and define compatible rollout ordering |
| 83f665f | docs(security): prepare production RLS rollout backup and recovery without execution |
| 5a39abb | fix(ai): correlate database provider and response failures with safe operation logs |
| 3c6635b | test(ai): add bounded read-only production probe without business data output |
| 6a605c4 | docs(fefo): define allocation policy acceptance evidence and strict local runbook |
| 38c7528 | docs(ai): trace production 503 source and record limited live read probes |
| 363e6e3 | docs(security): assess all remaining advisories and production reachability |
| 7ce44fe | test(web): scroll virtualized dropdowns across accumulated local fixtures |
| aedf7f4 | fix(orders): serialize monthly codes across concurrent FEFO stock pools |
