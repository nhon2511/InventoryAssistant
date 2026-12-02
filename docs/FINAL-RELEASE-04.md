# FINAL-RELEASE-04 — Báo cáo bàn giao candidate v1.0.0

Ngày02/12/2026, Asia/Saigon. Tiếp tục từ e96d032; không chạy lại restore khi
resume. Checkpoint trước tổng kết: branch codex/production-validation-02,
HEAD/origin đều fd43558,27 file thay đổi đã được kiểm và push. Chỉ còn một lỗi
chữ trong rollout runbook được sửa cùng báo cáo này.

## Kết luận readiness

| Mức | Kết quả | Phạm vi/điều kiện |
|---|---|---|
| Demo Ready | **ĐẠT có giới hạn rõ** | Local Web core workflows, DB thật, ba role, fake seed; Android AVD Auth/refresh/catalog/logout. Không khẳng định camera/OCR/voice thiết bị thật hoặc Gemini live Local. |
| Release Ready | **CHỜ OWNER ACCEPTANCE** | Candidate code/CI/docs/PR đã chuẩn bị; cần Owner review phạm vi bàn giao, residual risks và từng rollout approval. Chưa tag/publish. |
| Production Ready | **NO-GO** | Production RLS bypass còn tồn tại, SQL004 chưa apply/cutover, chưa có post-deploy Gemini runtime evidence và residual3 high production. |

Không merge/deploy, không đổi Render Environment, không SQL004 production,
không ghi dữ liệu nghiệp vụ production hoặc tạo tag/release trong phase này.

## TASK-01 — Release compatibility / PR

Review đủ20 commits694f95f..e96d032, matrix từng SHA tại
[FINAL-RELEASE-COMPATIBILITY-04](FINAL-RELEASE-COMPATIBILITY-04.md).
Đã kiểm diff/check, fetch main=f673d03 và merge-tree không conflict.
Prisma schema không đổi. Backend mới dùng existing tables/idempotency và owner
DB connection, không bắt buộc SQL004 để boot. Frontend FEFO cần backend trước;
manual LOT cũ giữ.004 chỉ đổi grants/RLS/helper/RPC, không schema/data/triggers.

Draft PR [#25](https://github.com/nhon2511/InventoryAssistant/pull/25) đã tạo,
MERGEABLE tại lần kiểm, chưa merge. PR bao gồm toàn feature diff so main, không
chỉ20 commits; review phase trước và full regression vẫn được giữ. Release notes
[v1.0.0](releases/v1.0.0.md) là UNRELEASED. Tag target sẽ chọn exact reviewed
commit sau merge/acceptance, không đoán merge SHA hoặc tạo/force tag trước.

## TASK-02 — Client cutover readiness

Đã kiểm toàn bộ Supabase access trong lib, composition và routes dùng chung
Web/Mobile. Auth/session/refresh/logout và self-profile read hợp lệ được giữ.
Business CRUD/orders/count/AI chính đi Nest; catalog/stock không fallback Direct
API khi Nest401/403/503. Legacy read/realtime adapters và Edge implementation
cũ được phân loại theo reachability, không tuyên bố mọi Direct API đã bị xóa.

5 Flutter regressions mới; Auth Local15/15, Web cutover29/29,0 protected Direct
DML/legacy Edge calls. Android native1 integration scenario PASS cả ba role:
login, role UI, SDK refresh, catalog controls, logout. AVD hidden/read-only/
no-snapshot-save đã stop. Normal APK debug rebuild không test credential defines
đạt; test APK/defines chỉ private, không distribution. Hardware/iOS còn giới hạn.

Inventory và cutover plan ở [CLIENT-CUTOVER-04](CLIENT-CUTOVER-04.md).
Owner vẫn phải xác nhận Web hosting/cache/tab cũ, APK/device và integrations
ngoài repository trước SQL004; source code không chứng minh installed clients.

## TASK-03 — Restore rehearsal / migration readiness

Owner duyệt đúng target/backup/schema/prerequisites, rồi duyệt thêm manifest chỉ
bỏ hai CREATE SCHEMA rỗng đã có. Không tự drop/clean/reset/bỏ data/security objects.
Kết quả đã hoàn tất, không chạy lại khi resume:

| Evidence | Kết quả |
|---|---|
| Target |smartwms-release-restore-04, volume smartwms-release-restore-04-data, DB wms_restore_04 |
| Isolation/final state |network none,0 ports, backup readonly; container **exited**, volume/backup còn giữ |
| Backup |193334 bytes; SHA256 3cd4f045fdf6ef9a5a9ca48d81992f6ba883a01efaa6235c4a222005f6d9c8e8 |
| Schema extract |30af1d906ec257405e114e0440a490dc261842d9e5cc279d8628b38b261fc0a6 |
| Prerequisites SQL |4555963423be3f9d1c34d786f778d113176134b3da7c1c52e13b45c62ecf5f3d |
| Approved manifest |bf94683f3eac26d2bbd04085d667a36d4ac64228f88b5fbea54b40b719db9fc6 |
| Integrity |40 table COPY counts/multiset hashes trùng;7 triggers;0 inventory invariant violations |
| Security baseline |6 broad policies giữ nguyên,004 helper chưa có; không apply004 |

Reserved-limit CHECK NOT VALID là baseline hiện có,0 vi phạm snapshot; không tự
validate hoặc thêm SQL production. Restore --no-owner/--no-privileges không
chứng minh full owner/ACL/Supabase platform/Storage/PITR recovery. Đã ghi recovery
permission-only/forward-fix và giới hạn, không ép mở lại broad grants.
Chi tiết, các lần dừng và approval tại
[RESTORE-REHEARSAL-04](RESTORE-REHEARSAL-04.md).

Backup/private manifest/data volume không upload/commit; không in rows, hashes
người dùng hoặc Auth secrets. Giữ ACL user hiện tại+SYSTEM ở private backup;
Docker/host admins vẫn là trust boundary. Retention/secure disposal chờ Owner
quyết định riêng, chưa xóa backup/container/volume.

## TASK-04 — Security findings

Audit backend33 (3low/26moderate/4high), omit-dev3high,0critical. Prisma wanted
trong range vẫn6.19.3, Mau không có compatible update mới được báo. Ba production
entries Prisma/config/deepmerge cùng root recursive-merge advisory; tmp high ở
tooling. Source reachability chưa thấy HTTP path tới config/temp merger, nhưng
không chứng minh artifact Render đã loại tooling. Không force fix/major override.

Từng advisory, dependency path/mitigation/residual risk ở
[SECURITY-FINALIZATION-04](SECURITY-FINALIZATION-04.md) và assessment liên kết.
HTTP40 gồm AI missing/forged JWT401, role DB outage503, forged actor/status400
trước mutation; ba role dùng verified actor. RLS31 và exception leakage tests đạt.
Credentials/backup/native defines không commit; final scan và preservation được
ghi trong JSON evidence, không coi là secret audit toàn lịch sử Git.

Final known-value scan kiểm116 tracked changed files,0 credential literal match.
Chuỗi password mặc định của isolated Local DB cũng là tên role/identifier SQL;
scan substring thô báo trùng ở21 file. Đã phân loại lại bằng nguồn Local được
guard và ngữ cảnh URI/password assignment, không miễn trừ production credentials.
Shell ban đầu vẫn tạo commit báo cáo sau lỗi scan; kiểm tra ngữ cảnh đã hoàn tất
và evidence được bổ sung trước bàn giao. Không in giá trị credential để debug.

## TASK-05 — Gemini finalization

32 deterministic AI tests PASS: timeout/AbortSignal, bounded2 attempts4s/9s
generation budget, rate limit/Retry-After, upstream/model/config/response/DB errors,
không retry mutation. Shared operation requestId nối start/provider/DB/validation;
logs không prompt/token/key/stock rows. Không khẳng định HTTP distributed tracing
header xuyên mọi proxy. Business135 kiểm AI nháp→duyệt→complete trên Local.

Dedicated test key vẫn trống; không lấy production key để chạy Local. Runtime
GEMINI_MODEL/modelVersion cần safe logs của deployment được Owner duyệt; hiện
chưa deploy. Hai AI production read-only200 phase trước là point-in-time, không
chứng minh model cụ thể hoặc nguyên nhân503 lịch sử. Phần runtime verification
**BLOCKED bởi approved deployment/log evidence**, không chạy lại probe để gắn PASS.

## TASK-06 — Regression và CI

Không chạy lại các suites đã có evidence khi resume. Đã kiểm logs/results/source:

| Check | Kết quả thực tế |
|---|---|
| Backend unit |258/258 |
| HTTP E2E |40/40 |
| Business API/PostgreSQL |135/135 strict |
| RLS/JWT |31/31 |
| Auth Local login/refresh/logout |15/15 |
| Target guards / offline restore guards |25/25 và17/17 |
| Flutter analyze / tests |No issues,178/178,0 skip |
| Flutter Web release build |PASS compile gate, HTTPS placeholder; không phải deployment artifact |
| Android normal debug APK |PASS; không bao gồm native test defines |
| Android native integration |1/1 scenario, ba role, Local thật qua adb reverse |
| Playwright |29/29;0 browser errors/failed backend requests/unexpected external hosts |
| Local health |Auth/JWKS/readiness200, PostgreSQL17,12 model tables RLS |

Local Web dùng debug HTTP build; release build riêng không ghi đè server debug.
Android test đã sửa synchronization để chờ Auth state/route transition rồi đạt;
không thay auth production hoặc bỏ assertions. Camera/OCR/voice phần cứng/iOS,
Realtime/Storage và full managed-platform recovery chưa nằm trong bằng chứng PASS.

CI source5606427 và checkpoint fd43558 đã được kiểm qua GitHub; links/SHA/status
thực tế nằm trong [JSON evidence](evidence/FINAL-RELEASE-04.json). Supabase Preview
SKIPPED không được tính là deployment hay DB acceptance. Final docs commit có
thể kích hoạt thêm CI cùng code; chốt trạng thái PR trước bàn giao, không merge.

## TASK-07 — Production rollout và smoke

Baseline mới29 checks **28 pass/1 security fail**, không đổi thành PASS:
liveness/readiness200; missing/invalid JWT401; ADMIN/MANAGER/STAFF role200 và21
business GET200; STAFF Direct API ngoài owner200 vẫn trả hàng.0 business writes,
không RPC/negative-write/AI draft. Đây là lý do Production Ready NO-GO.

Kế hoạch cuối [PRODUCTION-ROLLOUT-04](PRODUCTION-ROLLOUT-04.md):
backend approval/deploy → frontend/client cutover approval → backup/drift/recovery
checks và SQL004 approval riêng → post-catalog/GET verification → read-only smoke.
SQL004 SHA256 vẫn0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5.
Sau rollout cần29/29 smoke và policy verification, Gemini runtime evidence; bất
kỳ production write canary cần approval riêng. Không tự thay Render Environment.

## TASK-08 — Bàn giao / Owner acceptance

README/backend README đã bỏ cloud-only/NO DOCKER guidance lỗi thời. Bộ
[SETUP](delivery/SETUP.md), [architecture/ERD](delivery/ARCHITECTURE-ERD.md),
[API/RBAC](delivery/API-RBAC.md), [demo/checklist](delivery/DEMO-ACCEPTANCE.md),
[release notes](releases/v1.0.0.md) đã tạo. Đã đối chiếu32 operations,12 models,
18 physical FKs và20 review SHAs, kiểm local document links.

Demo seed giả4 LOT/38 on_hand,0reserved,4 ledger; lần hai tạo0 LOT, không refill.
Không dùng production backup làm demo data. Tag v1.0.0 chưa tạo/publish; remote
tag name chưa có tại lần kiểm. Owner chọn exact reviewed release commit sau
acceptance, không force tag hoặc đoán trước merge SHA.

Owner cần review PR25, phạm vi Web/Mobile/hardware bàn giao, residual3 high,
client inventory ngoài repo, permission recovery/managed platform limitations,
và phê duyệt từng merge/deploy/SQL004/tag riêng theo checklist. Approval restore
đã dùng không phải approval production migration hoặc Render deploy.

## Bảo toàn và commit

Workspace gốc vẫn95 modified/untracked;138 file đối chiếu SHA256 không đổi.
Không stage/checkout/reset workspace gốc. Backup/data restore còn private,
container restore stop; chỉ thao tác owned new resources. Không thay Docker cũ.
JSON evidence chỉ metadata/counts/boolean đã loại thông tin nhạy cảm.

Danh sách Conventional Commits phase này trước commit tổng kết:

| SHA | Conventional Commit |
|---|---|
| a2fa7a7 | test(auth): verify shared client cutover and local refresh logout sessions |
| 6943d5e | docs(recovery): prepare checksummed offline restore rehearsal for owner review |
| e476e8f | test(web): reject protected Direct API writes during client cutover workflows |
| 46d0eaa | feat(demo): seed repeatable synthetic LOT fixtures without refilling existing stock |
| 42e00d4 | chore(recovery): guard an offline restore sandbox and reject existing targets |
| af2ce41 | ci(validation): cover offline recovery guards auth refresh and demo seed replay |
| cbb80ea | fix(recovery): verify Docker Desktop mounts and approved empty-schema continuation |
| f4a7647 | docs(release): inventory Direct API access and define Web Mobile cutover |
| 0a48b51 | docs(recovery): record approved restore integrity limits and private retention |
| e962c92 | docs(setup): document guarded Docker Nest Flutter and Android onboarding |
| ff42dea | docs(architecture): map actual database foreign keys API inventory and RBAC |
| b706194 | docs(demo): define synthetic warehouse walkthrough and readiness acceptance |
| 42e6126 | docs(release): review twenty hardening commits and migration prerequisites |
| 564822a | docs(release): prepare v1.0.0 candidate notes rollout and tag approval |
| 43c3915 | docs(readme): replace obsolete cloud-only guidance with current delivery index |
| 0f40250 | test(release): prepare read-only production smoke and expose the RLS security gate |
| 18b76f8 | test(ai): reject unauthorized drafts and bind mutations to verified actors |
| 4c9b59f | test(mobile): verify native Local auth refresh role controls and logout |
| 39dae41 | docs(mobile): record native three-role evidence and private emulator rehearsal |
| 5606427 | docs(security): finalize advisory AI authorization and read-only production gates |
| fd43558 | docs(rollout): prepare staged approvals SQL004 recovery and post-migration smoke |

| c2ec747 | docs(release): finalize v1.0.0 evidence acceptance and production handoff |

Commit audit cuối được bàn giao bằng HEAD trong phản hồi cuối.
