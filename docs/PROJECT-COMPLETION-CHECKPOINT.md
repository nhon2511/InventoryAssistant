# PROJECT-COMPLETION-06 — Checkpoint

Cập nhật: 05/12/2026 (Asia/Saigon)

## TASK-06N — Final Acceptance

- **Cleanup PASS theo approval riêng từ `5da8293`.** Chỉ đúng hai phiếu 06J2 chuyển `CANCELLED` qua Nest `review approve:false`. Tạm dừng khi verifier chỉ nhận HTTP 200, xác minh phiếu đầu đã hủy qua GET trước khi tiếp tục phiếu thứ hai. Lượt hai HTTP 201. Hai order/line/owner giữ nguyên, đối chiếu stock/reserved/ledger đạt. Không hard delete; evidence private.
- **HEAD kiểm tra** `0baaf41`. PR #25 merge đúng candidate, CI main Flutter/Backend/Business DB **PASS**, Supabase Preview **SKIPPED**. Render Live `9caf4fe` theo Owner, health/readiness và DB đạt ở 06N. SQL004 không chạy lại. P0 **CLOSED** trong phạm vi Supabase Direct REST đã kiểm ở 06M.
- **Kết luận** Development **PASS**, Internal Testing **GO kỹ thuật**, Demo Local synthetic **GO kỹ thuật có giới hạn**, Public Production **NO-GO**. Bằng chứng hiện có được tái sử dụng. Pilot vẫn đóng.
- **Worktree gốc chỉ đọc** `a18641d`, sau main 174 commit, 61 tracked sửa local và 77 untracked khi đếm từng file. Có 60 tracked và 63 untracked overlap theo đường dẫn với main. Đề xuất tích hợp riêng, giữ nguyên gốc.
- **Integration trial từ `85dcfdd`** Worktree `InventoryAssistant-integration-06N` trên `codex/final-integration-06n`, exact main `9caf4fe`. 95 file trùng/đã có, 9 tài liệu local để review, 24 conflict/add-add, 5 private, 1 generated, 3 legacy/SQL, 1 test không tương thích. Đã giữ bản sao private đủ 138 file. Hash 618 mục, HEAD,index và status project gốc khớp trước/sau. Test local với HTTPS **FAIL** do hằng legacy; suite cấu hình Nest hiện hành **PASS 4/4** với HTTPS synthetic.
- **Điểm dừng** Cleanup hoàn tất. Chờ Owner duyệt phương án đồng bộ thật và quyết định các file giữ riêng. Project gốc chưa đồng bộ, không merge main, pilot đóng. [Báo cáo và checklist](TASK-06N-FINAL-ACCEPTANCE.md)

## TASK-06L2 và TASK-06M — SQL004 production

- **HEAD kiểm tra** `f75c87e`. **TASK-06L2 PASS.** Owner phê duyệt riêng exact SHA-256 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`. Recheck backup và cutoff đạt. `pre_sql004_ok=1`, Owner xác nhận COMMIT, psql exit 0 lúc **16:45:51 GMT+7**, trước 16:49:25.
- **TASK-06M security smoke PASS** trước cutoff recovery **17:09:25**. Bảy policy mới, effective ACL, legacy RPC và quyền owner/Prisma khớp review. Direct REST STAFF own phiếu/dòng có hàng, other của MANAGER trả rỗng. ADMIN/MANAGER đọc cả hai đối chứng. **P0 đóng trong phạm vi đã kiểm production.** Health/readiness, Auth/role, profile, catalog/stock và Nest scope đạt.
- **PASS bảo toàn fixture** Hai phiếu `PENDING`, dòng synthetic và owner khớp. Stock/reservation và ledger đối chiếu 06J2 đạt.
- **TASK-06M PASS** Web Local và Android `medium_phone` đạt smoke 06K sau apply. Phiên Android cô lập đã đóng. GraphQL runtime, Android native HTTP trace và replay archive **NOT TESTED**. Không kích hoạt recovery. Giữ hai phiếu, pilot đóng và dừng tại checkpoint này. [Evidence TASK-06M](TASK-06M-SQL004-PRODUCTION-VERIFICATION.md)

## TASK-06L2 — Final preflight

### Cửa sổ Owner xác nhận 16:34:25–17:34:25 GMT+7, ngày 05/12/2026

- **FINAL PREFLIGHT PASS, chờ Owner phê duyệt thực thi riêng.** HEAD kiểm tra `0e03976`. SHA-256 SQL004 đã kiểm lại và khớp `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`. Không chạy SQL004. [Runbook và checklist](TASK-06L2-SQL004-PRODUCTION-RUNBOOK.md)
- **PASS backup mới** `public` + `auth`, bắt đầu **16:34:43.9598719**, hoàn tất khoảng **16:35:03** GMT+7, 196640 bytes. Kiểm độc lập SHA-256, TOC, full decode trong Docker `--network none` và schema/owner/ACL khớp baseline đã audit. Archive SHA-256 `81f9efd193c3b87583394af341a3c1b0455f537103d63595a2cfcfa568d30f58`. Schema SHA-256 `c823de15eabfd8136724539ef8dd6384bc774947cb5675dbe2c4ec83bdd815af`. Archive chỉ giữ private. Replay archive **NOT TESTED**.
- **PASS production target và catalog** Guard `target_ok=1`, `current_user=session_user=postgres`, PostgreSQL 17.11, transaction `read_only=on`. Hai snapshot khớp baseline pre-SQL004, gồm ACL ngoài DML, RPC legacy và GraphQL stub. GraphQL runtime **NOT TESTED**.
- **PASS Render và PreApply** Owner xác nhận Live `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, Auto-Deploy Off. Health `200/ok`, readiness `200/ready`, DB connected. PreApply đạt sau lần đầu gặp lỗi transport: đúng Auth project/role, hai phiếu `PENDING` đúng owner và một dòng synthetic theo baseline, STAFF own `200`, MANAGER own `200`, STAFF other `404`.
- **Thời hạn apply** Backup còn trong mốc 30 phút đến **17:04:43.9598719**, nên cutoff áp dụng thực tế là **16:49:25 GMT+7**. Cutoff recovery **17:09:25** nếu đã apply và smoke thiết yếu chưa đạt. Owner vận hành, giữ pilot đóng và Free Plan. Ưu tiên forward-fix sau COMMIT. Revert cần containment REST/GraphQL/Realtime và phê duyệt riêng. RTO phục hồi toàn bộ chưa được xác minh.

### Cửa sổ trước và readiness

- **HEAD kiểm tra** `166f564`, branch `codex/task-06j1-post-merge-preflight`. Bằng chứng remote `main` `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e` và project gốc `a18641d` với 95 mục local đã ghi ở lượt trước. Lượt này chỉ dùng cấu hình tài khoản test tại chỗ để xác minh fixture, không thay đổi project gốc.
- **PASS** SHA-256 SQL004 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`. Docker API có lỗi tạm lúc đầu, kiểm lại đạt Engine 29.9.3 và client PostgreSQL 17.12. Profile private có port 5432, DB `postgres`, `verify-full` và CA. Lệnh 06M có sẵn, parse PowerShell đạt; tái sử dụng mock PASS từ 06L1.
- **PASS trong cửa sổ** Render health `200/ok`, readiness `200/ready`, DB connected. Auth và role STAFF/MANAGER đúng trên project khớp profile. STAFF own `200`, MANAGER own `200`, STAFF other `404`. Owner, PENDING và đúng một dòng với số lượng 1/0 đều khớp fixture. Hai phiếu giữ đến 00:25:33 ngày 12/12/2026 GMT+7.
- **Lịch Owner xác nhận** 16:10:37–17:10:37 ngày 05/12/2026 GMT+7, thay lịch 16:30. Cutoff apply là mốc sớm hơn giữa **16:25:37** và `startedUtc+30 phút`. Cutoff recovery là **16:45:37** nếu smoke thiết yếu chưa PASS.
- **BLOCKED tại cutoff 16:25:37 GMT+7** Chưa có manifest backup mới, hai catalog snapshot hoặc xác nhận Render Live SHA/Auto-Deploy trong cửa sổ. Archive 06L1 hết mốc freshness lúc 12:02:55 GMT+7. Hai helper PowerShell chỉ đọc/backup được chuẩn bị ngoài Git, bản dùng lại nhận `-MaintenanceStart` từ Owner. [Hướng dẫn tái sử dụng profile](TASK-06L1-PRODUCTION-BACKUP-OPERATOR-GUIDE.md) · [Runbook](TASK-06L2-SQL004-PRODUCTION-RUNBOOK.md)
- **Readiness offline từ `a038e12` — PASS.** Hai helper parse được và qua mock toàn luồng, từ chối giờ tương lai/quá cutoff trước khi gọi Docker. Docker 29.9.3 và `pg_dump` 17.12 hoạt động offline. Profile private có ACL hạn chế, Session pooler 5432, TLS `verify-full`, CA mount đọc được và project khớp Auth. SHA-256 SQL004 và catalog cuối khớp, lệnh PreApply parse được và hai đối chứng còn đủ hạn cho cửa sổ mới. Chưa có `T` mới, chưa tạo backup production trong bước readiness.
- **Điểm dừng** Cutoff apply đã qua. Chờ Owner chốt cửa sổ mới và hoàn tất các kiểm tra độ mới trước khi trình phê duyệt riêng. SQL004 chưa chạy, chưa phát sinh recovery. Pilot đóng và Supabase Free Plan giữ nguyên. GraphQL runtime và replay archive mới **NOT TESTED**. RTO phục hồi toàn bộ chưa được xác minh.

## TASK-06L1 — SQL004 Production Security Preflight

- **HEAD kiểm tra** `37dd343`, main/Render Live `9caf4fe` theo Owner, Auto-Deploy Off. **PASS** SHA-256 SQL004, health/readiness và hai phiếu 06J2 từ bước trước.
- **PASS** Đối chiếu đủ 13 phần catalog production, lưu evidence lọc và checksum. Trong phạm vi snapshot, sáu policy/grants khớp baseline. SQL rollback khớp snapshot đã diễn tập trên PostgreSQL 17 synthetic; revert mở lại P0.
- **PASS theo Owner** Profile production qua Session pooler 5432 đã xác thực với TLS `verify-full` và CA hiện có. Guard cũ dừng khi pooler bỏ qua `PGOPTIONS`; `BEGIN TRANSACTION READ ONLY` của Owner trả `on` dù mặc định là `off`.
- **PASS synthetic 17.12** Guard chạy trong transaction tường minh và dừng trên drift hoặc autocommit writable. Log xác nhận `pg_dump` dùng PID riêng, tự đặt transaction `REPEATABLE READ, READ ONLY` trước `COPY`. TOC, trích schema và giải mã offline đạt. [Quy trình và manifest](TASK-06L1-PRODUCTION-BACKUP-OPERATOR-GUIDE.md)
- **PASS backup production mới** `public` + `auth`, hoàn tất 04:33:29 UTC ngày 05/12/2026. Hai SHA-256 khớp manifest. Schema-only, TOC và metadata ở phạm vi SQL004 khớp catalog, gồm bảy bảng, 58 cột, owner/ACL, sáu policy và bốn trigger. Full decode do Owner xác nhận. **NOT TESTED** replay archive mới. Gate SQL004 dùng rehearsal 04 đã duyệt và rehearsal rollback quyền synthetic trong giới hạn đã ghi.
- **PASS bằng chứng Dashboard theo Owner** `public` và `graphql_public`, 7/13 bảng expose, hai publication không chứa phiếu/dòng. Realtime public channels ON. Free Plan không có backup tự động hoặc PITR trong kế hoạch.
- **PASS catalog production bổ sung** Đọc 13 bảng, 7 routines và 7 triggers. `settings=[]` trong catalog. Không có view hoặc trigger phát phiếu/dòng trong phạm vi đã kiểm. `pg_graphql_installed=false` và entrypoint GraphQL vẫn có EXECUTE. `your_table` là backlog riêng.
- **PASS độ phủ SQL004 với ACL quan sát** `REVOKE ALL` từ hai client role bao phủ TRUNCATE, REFERENCES, TRIGGER, MAINTAIN cùng DML trên sáu bảng. Legacy RPC bị thu hồi đúng các đối tượng được cấp EXECUTE. Truy vấn metadata cuối đã **PASS synthetic 17.12** cho toàn bộ ACL và fingerprint stub GraphQL. [Truy vấn catalog cuối](../backend/sql/release/006l1_sql004_final_catalog_readonly.sql)
- **PASS final catalog theo Owner** `read_only=on`, GraphQL stub chuẩn, invoker, extension vắng. Sáu bảng và legacy RPC khớp baseline. Owner xác nhận không có webhook/integration ngoài repo.
- **GO kỹ thuật TASK-06L2** Runbook và lệnh smoke 06M đã chuẩn bị. SHA-256 file review `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5` khớp. Smoke mock đạt. Chờ Owner phê duyệt riêng, xác nhận cửa sổ 60 phút với cutoff 15/35, preflight sát cửa sổ và backup ≤30 phút tại apply. Runtime GraphQL và replay archive mới **NOT TESTED**. Không cam kết RTO full data. **Điểm dừng** TASK-06L1. [Runbook và checklist phê duyệt](TASK-06L2-SQL004-PRODUCTION-RUNBOOK.md)

## TASK-06K — Nghiệm thu cutover nội bộ

- **HEAD source** `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Build/checksum đã ghi tại commit `d04a0f1`. Health và readiness 200.
- **PASS** Web Local login/role/self-profile, restore, refresh, logout và GET sản phẩm/tồn/phiếu qua Nest. CORS 204 với origin thực. Không quan sát request Direct API phiếu/dòng hoặc legacy.
- **PASS** APK ký thử trên `medium_phone`, login/role, self-profile, cold restore, đọc sản phẩm/tồn/phiếu, logout. **NOT TESTED** refresh Android riêng, phát hành và thiết bị vật lý.
- **GO kỹ thuật** cho cutover nội bộ qua Nest. Owner quyết định pilot. Rollback giữ artifact 06K, P0 Direct API và SQL004 còn theo gate riêng. Hai phiếu còn trong hạn lưu. [Báo cáo TASK-06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## TASK-06K — Build và xác minh artifact

- **HEAD source** `9caf4fe` trên main, app và lockfile khớp worktree `ff5555b` trước khi build.
- **PASS** Build Web/APK Release, HTTPS API/Auth đúng project, checksum, v2/v3, zipalign và bốn constructor ML Kit R8. Artifact trong thư mục Git ignored.
- **Bước còn lại** Nghiệm thu Web Local, `medium_phone`, rollback và quyết định cutover. [Báo cáo và checksum](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## TASK-06J2 — Production Backend Smoke Test

- **Source kiểm tra** Live `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e` theo Owner, trùng `origin/main`. Chứng cứ smoke ghi ở branch preflight.
- **PASS** Health/readiness, JWT thiếu/sai 401, ADMIN/MANAGER/STAFF đúng role, GET nghiệp vụ 15/15, OpenAPI không còn route legacy, hai request AI synthetic HTTP 200. PASS mẫu quan sát 28 lượt HTTP với 0 lỗi 5xx và 0 timeout ở client.
- **PASS runtime Gemini theo log Owner** Hai request cùng modelVersion `gemini-3.5-flash-lite`, correlation đúng. Parse-intent retry sau một provider timeout và HTTP 200, query-stock thành công lần đầu. Cả hai log mẫu chỉ có metadata được chia sẻ.
- **PASS đối chứng production theo duyệt Owner** Hai phiếu INBOUND synthetic đúng owner, mỗi phiếu một dòng số lượng 1 và `PENDING`. STAFF own 200, MANAGER own 200, STAFF đọc phiếu MANAGER 404. Snapshot stock/reserved và ledger khớp baseline. ID lưu private ngoài Git.
- **BLOCKED** JWT hết hạn do chưa có token thật phù hợp. **NOT TESTED** POST trực tiếp route legacy và kiểm đếm trực tiếp bảng reservation; lượng reserved qua Nest khớp baseline.
- **GO kỹ thuật cho cutover nội bộ qua Nest** Hai phiếu giữ đến 06M, tối đa đến 00:25:33 ngày 12/12/2026 (GMT+7) nếu chưa gia hạn. Cleanup `CANCELLED` đã chuẩn bị và chờ duyệt riêng. SQL004 chưa áp dụng. [Báo cáo và bằng chứng](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md)

## TASK-06J1 — Post-Merge Verification & Backend Deployment Preflight

- **HEAD kiểm tra** `main` ở `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, merge đúng cây Git của `74750f1`. Báo cáo chốt trên `codex/task-06j1-post-merge-preflight`.
- **PASS** Ba workflow trên main, health/readiness HTTP 200 sau merge, Prisma schema khớp `f673d03`. SQL kiểm catalog read-only chạy đạt trên stack synthetic. **SKIPPED** Supabase Preview vì chưa liên kết Supabase Branch.
- **PASS theo Owner** Render Live `f673d03`, deploy `dep-dc7chi2vcj2c73d47cn0`, Auto-Deploy Off, Prisma và Nest khởi động thành công.
- **PASS theo Owner** Catalog production role `postgres`, read-only, đủ 12 bảng, không thiếu quyền trong ma trận, không có RLS áp lên role kiểm. Cả hai URL DB dùng cấu hình sau đổi mật khẩu.
- **GO kỹ thuật cho backend deploy trước SQL004** Owner đã chấp nhận tạm advisory `deepmerge-ts` với mitigation trong báo cáo, rà lại chậm nhất 04/01/2027 hoặc ngay khi có bản vá tương thích. Phương án build lại `f673d03` bằng Environment hiện hành đã chuẩn bị, rollback chưa thực hiện.
- **Điểm dừng** TASK-06J1, chờ Owner quyết định Manual Deploy đúng SHA main và thực hiện smoke. [Báo cáo, truy vấn chỉ đọc và hướng dẫn Manual Deploy](TASK-06J1-POST-MERGE-BACKEND-DEPLOYMENT-PREFLIGHT.md)

## TASK-06I3 — Release Gate Re-evaluation

- **HEAD source review** `b82978b55f411d838c6bb51a26b6991546b38cff`, base `f673d03`. Commit này chốt báo cáo.
- **PASS** Owner xác nhận Render Auto-Deploy Off, lệnh build/start không migrate và inventory client hiện chỉ Local/emulator. Các workflow repo chỉ build/test. Test mục tiêu gỡ route AI legacy đạt. Báo cáo liên kết CI theo SHA.
- **Quyết định** GO kỹ thuật cho merge riêng khi checks của HEAD cuối đạt và không xung đột. NO-GO hiện tại cho deploy, pilot trỏ Live, SQL004 và production release.
- **Blocker / bước tiếp theo** Owner chốt quyền Prisma và rollback sau đổi mật khẩu, xử lý hoặc quyết định về advisory còn high, và phê duyệt SQL004 riêng sau pilot tối thiểu. P0 Direct API vẫn mở.
- **Điểm dừng** TASK-06I3. [Báo cáo re-evaluation và bước Owner thực hiện](TASK-06I3-RELEASE-GATE-RE-EVALUATION.md)

## TASK-06I3 — Gỡ route AI legacy

- **HEAD bắt đầu** `d4fe912`. Owner xác nhận không có consumer ngoài repo của `/ai/create-draft`. Commit này gỡ route và datasource không còn dùng.
- **PASS** 34 Nest unit, 19 HTTP, 3 Flutter mục tiêu, Nest build, ESLint file thay đổi và kiểm cú pháp Business E2E. HTTP xác nhận route cũ trả 404 cả với STAFF hợp lệ. Business E2E chuyển fixture sang Orders, kiểm replay, tồn kho và luồng duyệt.
- **Blocker / bước tiếp theo** Chờ CI trên commit gỡ route và chốt đánh giá từng bước rollout. Route cũ vẫn thuộc bản Live `f673d03` theo source.

## TASK-06I2 — Security & Production Release Gate

- **HEAD review** `c0e7873`, base `f673d03`. Tái sử dụng bốn lượt CI PASS và restore rehearsal.
- **PASS theo source/bằng chứng hiện có** Candidate tương thích schema trước SQL004, build/start trong repo không chạy migration, checksum SQL004 khớp bản Local. Audit production còn ba mục high cùng advisory `deepmerge-ts`.
- **BLOCKED** Cấu hình Render thực tế, auto-deploy/rollback, inventory client, nghiệm thu artifact và phê duyệt SQL004. P0 Direct API vẫn mở.
- **Quyết định hiện tại** NO-GO riêng cho merge, backend deployment, frontend cutover, SQL004 và production release. Owner xác nhận các mục trong báo cáo trước khi quyết định từng bước.
- **Điểm dừng** TASK-06I2. [Điều kiện rollout và rollback](TASK-06I2-SECURITY-PRODUCTION-RELEASE-GATE.md)

## TASK-06I1 — Pull Request #25 Technical Review

- **HEAD review** `8e1c310` trên local/remote. Base `f673d03`, 137 ahead/1 behind, tree base bằng merge-base. PR Draft, MERGEABLE, CLEAN.
- **PASS** Backend CI, Business Database Integration và Flutter CI (PR/push) trên HEAD review. Đã đối chiếu SHA APK 06F2, bốn constructor R8, diff 215 file và lịch sử blob của nhánh. **SKIPPED** Supabase Preview vì chưa có Supabase Branch liên kết.
- **Blocker release** P0 STAFF đọc phiếu người khác qua Direct API production theo 06G1. P1 route AI legacy có thể tạo trùng và APK 06F1 thiếu bản sửa R8. Báo cáo nêu điều kiện áp dụng, P2 và regression cần chạy khi source thay đổi.
- **Điểm dừng** Giữ Draft tại TASK-06I1. Owner xác nhận merge có kích hoạt deploy hay không trước quyết định merge. [Báo cáo review và bằng chứng CI](TASK-06I1-PR-25-TECHNICAL-REVIEW.md)

## TASK-06F2 — Android Release Runtime Validation

- **HEAD kiểm thử** `d881710` cộng bản sửa R8 giữ constructor registrar
  ML Kit. Checkpoint trước khi sửa `c0d4a12`.
- **PASS** APK 06F1 khởi động offline. APK HTTPS Local riêng đạt Auth,
  khôi phục phiên, logout, loading/Back, đọc tồn và mở form nhập/xuất,
  AI fixture, camera preview, tra mã thủ công, OCR ảnh và Voice im lặng.
  R8 giữ đủ bốn registrar, không thấy lỗi reflection, crash hoặc ANR
  trong regression sau sửa.
- **BLOCKED** Quét QR từ virtual scene chưa cho kết quả. **NOT TESTED**
  Transcript dương tính, Gemini live và lưu/hoàn tất phiếu trong smoke
  này. **DEFERRED — PHYSICAL DEVICE TEST** theo checklist bàn giao.
- **Điểm dừng** TASK-06F2. [Artifact, SHA-256 và kết quả](TASK-06F2-ANDROID-RELEASE-RUNTIME-VALIDATION.md)

## TASK-06F2 — Xác minh APK offline và chuẩn bị APK Local

- **HEAD kiểm thử** `d881710`. APK 06F1 build từ `4b00eae`.
- **PASS** Xác minh SHA-256 và signer, cài và mở APK 06F1 offline trên
  `medium_phone`. Bàn phím, Back, background/resume và logcat đạt.
- **PASS** APK 06F2 release HTTPS Local riêng, ký thử v2/v3. Probe TLS
  đến Nest/Auth Local trả HTTP 200. Cấu hình production không được dùng
  để đăng nhập.
- **Blocker** Không có blocker tạo artifact. Kiểm thử runtime Local đang
  thực hiện. [Artifact và cấu hình](TASK-06F2-ANDROID-RELEASE-RUNTIME-VALIDATION.md)

## TASK-06F1 — Android Release Build & Artifact Validation

- **HEAD kiểm thử** `4b00eae`. Commit tài liệu chốt checkpoint.
- **PASS** Release HTTPS và R8, ba ABI có đủ Flutter engine/AOT, APK
  `com.smartwms.smart_wms` phiên bản `1.0.0+1`, chữ ký thử v2/v3 và
  7 targeted tests. Quét APK không phát hiện cấu hình mock, URL loopback
  hoặc mẫu secret đã kiểm.
- **NOT TESTED** Cài/chạy APK hiện tại và nghiệp vụ Android. Chưa ký
  production. Không có blocker trong phạm vi kiểm artifact.
- **Bàn giao** `test-environment/runtime/.env.release06f1/task-06f1-test-signed.apk`.
  Dừng tại TASK-06F1. [Báo cáo và SHA-256](TASK-06F1-ANDROID-RELEASE-ARTIFACT-VALIDATION.md)

## TASK-06E3 — Manual Voice Recognition Validation

- **HEAD kiểm thử** `79e6826`. Commit tài liệu chốt checkpoint.
- **PASS** APK debug trên `medium_phone`, STAFF Local, Auth/JWKS/readiness
  HTTP 200. Lượt nói thật có kết quả ngắn “kiểm tra” trong ô nhập và
  Android ghi nhận ứng dụng dùng micro khoảng 4,2 giây. Người dùng xác
  nhận microphone hoạt động sau lượt thử trực tiếp.
- **NOT VERIFIED** Độ đầy đủ của câu đề xuất. **NOT TESTED** Nhận diện
  ngoại tuyến. **DEFERRED — PHYSICAL DEVICE TEST** cho ca điện thoại thật.
- **Blocker** Không còn blocker cản lượt thử nói trên emulator. Chưa có
  lời nói nguyên văn để đối chiếu transcript đầy đủ.
- **Điểm dừng** TASK-06E3. [Báo cáo](TASK-06E3-MANUAL-VOICE-VALIDATION.md)

## TASK-06E2 — Voice Business Integration

- **HEAD** Baseline `1172090`, bản sửa `01bd9d8`. Commit báo cáo chốt
  checkpoint.
- **PASS** 22 test Flutter mục tiêu và 3 test Nest có mock. Chỉ gửi
  nội dung đã xem lại một lần khi đang xử lý. Hỏi tồn và form nhập/xuất
  đạt với transcript synthetic. Hủy hoặc mở form chưa tạo phiếu.
- **NOT TESTED mới** Gemini live, Supabase Local và native STT.
  Dùng bằng chứng 06B2 cho nghiệp vụ thật. Ca thiết bị vật lý
  **DEFERRED — PHYSICAL DEVICE TEST**.
- **Blocker** Không còn blocker trong phạm vi đã chạy.
- **Điểm dừng** TASK-06E2. [Báo cáo](TASK-06E2-VOICE-BUSINESS-INTEGRATION.md)

## TASK-06E2 — Handoff và khôi phục transcript

- **HEAD trước micro-task** `1172090`. Cho điền lại câu mà AI không
  hiểu hoặc không hỗ trợ. Trong lúc thu, chặn cả thao tác gửi và điền
  lại để người dùng có thể hủy hoặc sửa transcript trước.
- **PASS** 22 test Flutter mục tiêu, gồm 8 ca Voice Business mới với
  transcript synthetic và HTTP mock. Analyze và build_runner đạt.
- **Bước tiếp theo trong 06E2** Đối chiếu contract phía Nest với bằng
  chứng Gemini Local đã có và cập nhật checklist bàn giao.

## TASK-06E1 — Voice Input & Speech Recognition Validation

- **HEAD** Baseline `d29dcdb`, bản sửa `a078566` và `46a5634`.
  Commit báo cáo chốt checkpoint.
- **PASS** 12 test mục tiêu với mock, analyze và build smoke Android/Web.
  `medium_phone` đạt quyền micro, im lặng, dừng, hủy và
  background/resume. Chrome localhost đạt từ chối micro và nhập tay.
- **BLOCKED** Transcript tiếng Việt thật trên emulator chưa có nguồn âm
  định tuyến vào mic. **NOT TESTED** Route exit native, transcript dương
  tính trên Web và lỗi mạng thật. **DEFERRED — PHYSICAL DEVICE TEST**.
- **Điểm dừng** TASK-06E1. [Báo cáo Voice](TASK-06E1-VOICE-SPEECH-VALIDATION.md)

## TASK-06E1 — Trạng thái phiên Speech-to-Text

- **HEAD trước micro-task** `a078566`. Luồng đang dùng lắng nghe trạng
  thái kết thúc và lỗi, giới hạn thời gian, hủy khi rời màn/về nền và
  giữ văn bản đã nhập. Chỉ điền vào ô có thể chỉnh sửa trước khi gửi.
- **PASS tự động** 12 test mục tiêu với mock, analyze năm file liên quan.
  Build smoke APK debug và Web debug đạt.
- **Bước tiếp theo trong 06E1** Chốt bằng chứng quyền Android/Web,
  native ghi âm và trạng thái sau khi tắt, cùng checklist điện thoại thật.

## TASK-06E1 — Android nhận diện dịch vụ giọng nói

- **HEAD trước micro-task** `d29dcdb`. Manifest đã có `RECORD_AUDIO`
  và `INTERNET`. Bổ sung query `android.speech.RecognitionService` cho
  Android 11+ theo yêu cầu plugin.
- **Kiểm tra** XML manifest và dịch vụ Android đã đăng ký trên
  `medium_phone`. Chưa xác minh phiên nhận diện từ ứng dụng.
- **Bước tiếp theo trong 06E1** Kiểm trạng thái phiên, lỗi và kết quả
  có thể sửa. Sau đó kiểm trên emulator hiện có.

## TASK-06D3 — CI Regression Recovery

- **HEAD** Baseline `e275f5f`. Bản sửa fixture `fd3c80b` và Barcode
  `e558d12`. Commit báo cáo chốt checkpoint.
- **PASS local** 3 ca từng lỗi và 17 test liên quan khác. Analyze đạt.
- **PASS GitHub Actions tại `e558d12`** Flutter CI trên push và PR
  đạt ba test và build Web release. Backend CI và Business Database
  Integration đạt. Supabase Preview hiện **SKIPPED**.
- **Blocker** Không còn blocker từ ba ca trong phạm vi.
- **Điểm dừng** TASK-06D3. [Báo cáo CI](TASK-06D3-CI-REGRESSION-RECOVERY.md)

## TASK-06D3 — Kỳ vọng nhập số đếm Barcode

- **HEAD trước micro-task** `fd3c80b`. Sửa test lỗi từ `49d43bb` để kiểm
  đúng dòng trống đầu tiên, sản phẩm khớp, số lượng 2 và vị trí chưa chọn.
- **PASS local** 17 test điều hướng scanner/điền số đếm, gồm ca lỗi.
  Analyze file test đạt.
- **Bước tiếp theo trong 06D3** Xác minh các workflow trên GitHub SHA
  chứa đủ hai bản sửa và ghi kết quả.

## TASK-06D3 — Fixture lưu nháp bị từ chối

- **HEAD trước micro-task** `e275f5f`. Hai test lưu nháp bắt đầu lỗi từ
  `aee55ae` vì fixture thiếu mã HTTP và đi vào nhánh chờ xác minh.
  Fixture từ chối dứt khoát nay trả 400. Test kiểm thêm thao tác nhấn lặp
  trong lúc lưu và nút được bật lại sau phản hồi.
- **PASS local** Hai test lưu nháp, ca replay sau mất phản hồi và analyze.
- **Bước tiếp theo trong 06D3** Chốt test Barcode và theo dõi CI từ GitHub.

## TASK-06D2 — OCR Business Integration

- **HEAD** Baseline `27d253e`. Thay đổi `6dcae14`, `0269de8`,
  `6bb7167`, `1531a15` và `60e402c`. Commit báo cáo chốt checkpoint.
- **PASS** 18 Flutter tests mục tiêu, 2 Nest tests và 24 kiểm tra Local.
  Handoff LOT/HSD vào đúng dòng. Chỉ xác nhận lưu mới tạo một phiếu
  synthetic `PENDING`. Tồn thực, reservations và ledger giữ nguyên.
- **FAIL** Flutter CI setup 3.47.1 đạt. Job tổng còn ba test lỗi tại
  baseline ngoài phạm vi OCR. **NOT TESTED** Handoff ảnh qua runtime
  Android/Web. **DEFERRED — PHYSICAL DEVICE TEST** theo checklist.
- **Điểm dừng** TASK-06D2. [Báo cáo OCR](TASK-06D2-OCR-BUSINESS-INTEGRATION.md)

## TASK-06D2 — Nhãn và giá trị ở hai dòng

- **HEAD trước micro-task** `1531a15`. Giữ nhận diện khi OCR xuống
  dòng giữa nhãn và giá trị LOT/HSD.
- **PASS** 18 Flutter tests mục tiêu và analyze parser.
  Đối chiếu riêng ở Local đạt 24 kiểm tra với payload Flutter đã capture.
- **Bước tiếp theo trong 06D2** Chốt báo cáo và checklist bàn giao.

## TASK-06D2 — Xem lại và điền đúng dòng phiếu

- **HEAD trước micro-task** `6bb7167`. HSD sai chặn áp dụng tới khi sửa
  hoặc bỏ trường. Nhận diện lại yêu cầu xác nhận nếu đã sửa kết quả.
  Phiếu nhập chỉ nhận LOT/HSD đã duyệt của đúng dòng.
- **PASS** 6 widget tests OCR và 1 widget test handoff tới payload Nest
  mock, analyze bốn file đạt. Hủy/áp dụng chưa gửi request lưu.
- **Bước tiếp theo trong 06D2** Kiểm payload nháp và số liệu PostgreSQL Local.

## TASK-06D2 — HSD ở biên NestJS

- **HEAD trước micro-task** `0269de8`. DTO tạo nháp từ chối ngày ISO
  không tồn tại, ví dụ 31/02. Validator cũ chấp nhận ngày này.
- **PASS** 2 test DTO, lint file liên quan và build NestJS.
- **Bước tiếp theo trong 06D2** Chốt test handoff và đối chiếu Local.

## TASK-06D2 — Trích xuất LOT và HSD

- **HEAD trước micro-task** `6dcae14`. Trích HSD theo nhãn rõ ràng,
  nhận nhãn Số lô và kiểm ngày lịch chặt để tránh dùng nhầm NSX.
- **PASS** 10 test parser và analyze hai file liên quan.
- **Bước tiếp theo trong 06D2** Kiểm sửa tay, đọc lại, hủy và dữ liệu
  chuyển sang đúng dòng phiếu nhập.

## TASK-06D2 — Flutter tối thiểu và CI

- **HEAD trước micro-task** `27d253e`. Khai báo Flutter >=3.47.0 ở pubspec,
  cập nhật README/setup và pin CI ở 3.47.1.
- **Kiểm tra** Flutter 3.47.1/Dart 3.13.1 và archive Linux x64 chính thức.
  Xác minh cài dependencies bằng lockfile.
- **Bước tiếp theo trong 06D2** Kiểm trích xuất, xem lại và chuyển LOT/HSD
  vào dòng phiếu nhập. Điều phối Nest/DB dùng Supabase Local.

## TASK-06D1 — Native OCR Recognition Validation

- **HEAD** Baseline `d02fedc`. Ràng buộc mới `8776de7`, bản sửa OCR
  `baaaea8`. Commit báo cáo chốt checkpoint.
- **PASS** Native OCR từ thư viện trên `medium_phone`: tiếng Việt có dấu,
  số và dấu phân cách, ảnh trắng/mờ/không chữ/hỏng, hủy picker, thử lại
  và dọn preview khi thoát màn. 4 widget tests mock, analyze và build
  debug Android/Web đạt.
- **FAIL** Một lượt Android Photo Picker lỗi và một lượt hiển thị emulator
  không cập nhật để xác nhận qua UI. Sau khi mở lại, các ca OCR từ thư viện
  và thoát màn vẫn được xác minh.
- **NOT TESTED** OCR từ camera Android, OCR runtime trên Web.
  **DEFERRED — PHYSICAL DEVICE TEST** theo checklist bàn giao.
- **Điểm dừng** TASK-06D1. [Báo cáo OCR](TASK-06D1-NATIVE-OCR-RECOGNITION-VALIDATION.md)

## TASK-06D1 — Kết nối OCR ảnh trên Android

- **HEAD trước micro-task** `8776de7`. Màn OCR dùng Android Photo Picker
  và recognizer Latin đã có. Đóng recognizer cả khi thành công và khi lỗi.
  Hủy picker hoặc ảnh không có chữ giữ kết quả trước; giải phóng preview
  khi thay ảnh, bỏ ảnh hoặc rời màn.
- **PASS mock** 4 Flutter widget tests và analyze sáu file liên quan.
- **Bước tiếp theo trong 06D1** Xác minh chọn ảnh và xử lý thật trên
  `medium_phone`. Native camera và thiết bị vật lý chưa kiểm.

## PROJECT-COMPLETION-06 — Ràng buộc kiểm thử từ TASK-06D1

- **HEAD trước cập nhật** `d02fedc`. Ưu tiên automated, integration,
  Flutter Web và `medium_phone` đang chạy. Giới hạn xử lý hạ tầng AVD.
- **DEFERRED — PHYSICAL DEVICE TEST** Các ca cần điện thoại thật được ghi
  trong [checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md).
  Thiếu thiết bị vật lý không chặn các task phát triển độc lập.
- **Kiểm tra** Đối chiếu liên kết và ràng buộc tài liệu. Giữ nguyên kết quả
  kiểm thử của các task trước.
- **Bước tiếp theo trong 06D1** Kiểm nhận diện OCR và picker trên emulator.

## TASK-06C2 — Barcode/QR Business Integration

- **HEAD** Baseline `10b7abf`. Bản sửa `4362135`, `cbc26c8`,
  `3dae881` và `49d43bb`. Commit báo cáo chốt checkpoint.
- **PASS** 11 kiểm tra Nest/Auth/PostgreSQL trên Supabase Local, 23 test
  Products và 23 test Flutter mục tiêu. Native `medium_phone` giải mã QR
  và Code 128 từ ảnh synthetic, ảnh trắng không phát hiện mã. Đóng
  scanner chưa có mã trả về màn gọi.
- **FAIL/BLOCKED** APK camera video trên AVD sao chép bị System UI ANR.
  Chưa có kết quả quét nhãn qua camera native. **NOT TESTED** camera
  Web và Android vật lý.
- **Điểm dừng** TASK-06C2. Xác minh quét nhãn qua camera là QA còn lại.
  [Báo cáo kiểm thử](TASK-06C2-BARCODE-QR-BUSINESS-INTEGRATION.md)

## TASK-06C2 — Điền mã vào phiếu nhập/xuất

- **HEAD trước micro-task** `3dae881`. Batch điền sản phẩm và số lượng vào
  dòng trống hoặc dòng khớp duy nhất. Khi có nhiều dòng cùng sản phẩm,
  yêu cầu nhập theo dòng để giữ đúng LOT.
- **PASS fixture** 3 widget test cho phiếu nhập/xuất, mã lạ, quay lại không
  áp dụng và hai dòng cùng sản phẩm. Analyze file liên quan đạt.
- **Bước tiếp theo trong 06C2** Hoàn thành kiểm tra nhãn native và chốt báo cáo.

## TASK-06C2 — Flutter tra cứu, lỗi mạng và nút quay lại

- **HEAD trước micro-task** `cbc26c8`. Tra cứu giữ mã để thử lại khi lỗi
  kết nối, phân biệt mã không có và xóa kết quả cũ khi sửa mã. Mở chi tiết
  sản phẩm bằng push để quay lại được kết quả tra cứu.
- **PASS fixture/mock** 1 widget test về đầu vào trống, request đang chạy,
  lỗi mạng, retry, mã không có, sản phẩm đúng và ngăn xếp điều hướng.
  Analyze file liên quan đạt.
- **Bước tiếp theo trong 06C2** Kiểm điền dòng phiếu và bằng chứng native.

## TASK-06C2 — Chặn frame lặp và trả kết quả một lần

- **HEAD trước micro-task** `4362135`. Batch đếm lại cùng mã sau khi mã
  vắng ít nhất 1,2 giây. Frame xen kẽ không làm mất trạng thái của mã trước.
  Chặn nhấn áp dụng lặp và bỏ kết quả đến sau khi hộp thoại đã đóng.
- **PASS tự động** 13 test mục tiêu cho debounce, parser và đối soát
  phiếu. Analyze bốn file bộ quét đạt.
- **Bước tiếp theo trong 06C2** Kiểm nhãn native và luồng Flutter
  tra cứu/điền vào phiếu.

## TASK-06C2 — Tra cứu Barcode/QR chính xác

- **HEAD trước task** `10b7abf`. Flutter dùng endpoint tra đúng trường
  barcode. Đường dẫn chi tiết UUID và đường dẫn barcode cũ giữ tương thích.
- **PASS** 23 test Products, build Nest, 6 test Flutter catalog và analyze.
  11 kiểm tra trên Supabase Local gồm JWT STAFF, đọc PostgreSQL, tra mã
  đúng, mã lạ, UUID nội bộ, đầu vào sai và request thiếu JWT.
- **Bước tiếp theo trong 06C2** Kiểm đếm lặp, điều hướng, xử lý lỗi Flutter
  và đọc nhãn synthetic trên emulator. Phần này chưa có bằng chứng native.

## TASK-06C1 — Camera & Permission Validation

- **HEAD** Baseline `0a64ef5`, bản sửa `314085c` trên
  `codex/production-validation-02`. Commit báo cáo chốt checkpoint.
- **PASS** Flutter 4/4 test mục tiêu với controller giả và analyze.
  Android emulator `medium_phone` API 36 đạt cấp quyền, từ chối thường
  và `USER_FIXED`, phục hồi qua Settings, preview, đóng camera khi rời
  màn hình hoặc về Home và tự mở lại khi resume.
- **BLOCKED** Flutter test chạy trên Chrome dừng ở bước tải.
  **NOT TESTED** Camera Web HTTPS, Android vật lý và mất thiết bị native.
- **Điểm dừng** TASK-06C1. Phần camera chưa đo cần Web HTTPS và Android
  vật lý theo A07. Chưa bắt đầu TASK-06C2.
  [Báo cáo kiểm thử](TASK-06C1-CAMERA-PERMISSION-VALIDATION.md)

## TASK-06C1 — Trạng thái camera và vòng đời Flutter

- **HEAD trước task** `0a64ef5`. Commit này sửa hai luồng camera đang dùng
  ở hộp thoại và màn hình batch. Batch đọc trạng thái thực từ plugin.
  Hai luồng dừng camera khi app chạy nền hoặc màn hình đóng. Batch cũng
  dừng trước khi mở một màn camera khác.
- **PASS tự động** 3/3 test dùng controller giả cho lỗi quyền, background,
  resume và đóng trong lúc đang khởi tạo. Analyze bốn file liên quan đạt.
- **Bước tiếp theo trong 06C1** Ghi kết quả Web và kiểm thử native trên
  bản sao `medium_phone`. Thiết bị thật chưa kiểm thử.

## TASK-06B3-C — Gemini Final Reliability Validation

- **Branch** `codex/production-validation-02`. Baseline `4ff04b6`.
  Bản sửa `eb5318e`. Commit ghi báo cáo là checkpoint cuối.
- **PASS** 6/6 test mục tiêu, build và lint. Trong 3 request live,
  request cuối HTTP 200 ở 964 ms, JSON hợp lệ, modelVersion
  `gemini-3.5-flash-lite` và requestId khớp log.
- **FAIL** Hai request đầu chạm deadline và không nhận HTTP status.
  API legacy còn có thể tạo phiếu trùng khi gửi lại.
- **BLOCKED** Quyết định bỏ route legacy chờ inventory consumer ngoài repo.
  **NOT TESTED** production, replay thực trên legacy và phục hồi sau reload.
- **Điểm dừng** Kết thúc 06B3-C. Chưa bắt đầu TASK-06C.
  [Báo cáo và backlog](TASK-06B3-C-GEMINI-FINAL-RELIABILITY.md)

## TASK-06B3-C — Validation phản hồi và log Gemini

- **HEAD trước task** `4ff04b6`. Chỉ ghi `ai_read_success` sau khi đã
  xác thực nội dung. Query-stock dùng dữ liệu PostgreSQL đã đọc làm fallback
  nếu câu trả lời Gemini trống, ghi lỗi tương quan thay vì log thành công.
- **Kiểm tra** 6/6 assertions mục tiêu với mock, 12 ca cũ được bỏ qua.
  Build, lint file sửa đạt. Kiểm JSON lỗi/rỗng/thiếu trường, câu trả lời
  trắng, request correlation và log không có dữ liệu nhạy cảm.
- **Bước tiếp theo trong 06B3-C** Ghi kết quả probe live và backlog legacy.

## TASK-06B3-B — AI Idempotency & Draft Recovery

- **Branch** `codex/production-validation-02`. Baseline `1f60c09`,
  bản sửa replay `aee55ae`. Commit này chốt checkpoint.
- **PASS luồng Flutter hiện tại** `/orders/draft` kiểm requestId, owner
  và payload. Khi mất phản hồi, form giữ nguyên dữ liệu và gửi lại đúng
  requestId. Test xác minh nhấn lặp chỉ gửi một lần và replay không thêm phiếu.
- **Khôi phục AI** Có thể điền lại câu gặp lỗi vào ô trống. Đóng sheet vẫn
  mở lại gợi ý được, còn nút Hủy là bỏ chủ động. Chặn thao tác mở form lặp
  trong khi đang resolve catalog.
- **Kiểm tra** 18/18 backend Orders, 22/22 Flutter mục tiêu và analyze
  các file liên quan đạt. Dùng mock và fixture, không gọi Gemini live.
- **Giới hạn** Form và requestId chờ xác minh được giữ trong phiên màn hình.
  Chưa có phục hồi sau reload/đóng app. API legacy `/ai/create-draft` còn
  thiếu replay và Flutter hiện tại không gọi route này để lưu phiếu.
- **Điểm dừng** TASK-06B3-B. Chưa bắt đầu 06B3-C.

## TASK-06B3-B — Replay phiên lưu nháp

- **HEAD trước task** `1f60c09`, đã push `aee55ae`. Route lưu chính `/orders/draft` đã
  replay theo requestId, owner và payload. Bổ sung kiểm lỗi unique khi
  một request đồng thời đã tạo phiếu.
- **Kết quả** Khi kết quả lưu chưa rõ, form giữ payload và requestId
  gốc, ngăn sửa trong lúc chờ xác minh. Cảnh báo hiển thị cạnh nút thử
  lại. Lỗi validation chắc chắn vẫn cho sửa.
- **Kiểm tra** 18/18 backend Orders mock, 1/1 widget mô phỏng nhấn lặp,
  lưu thành công nhưng mất phản hồi và retry ra đúng phiếu cũ.
- **Bước tiếp theo trong 06B3-B** Kiểm khôi phục đầu vào khi AI thất bại.

## TASK-06B3-A — Gemini Timeout & Retry PASS

- **HEAD trước micro-task** `0b4388a`, branch
  `codex/production-validation-02`. Commit này ghi checkpoint hoàn tất.
- **Kết quả** SDK làm mất header `Retry-After` khi chuyển lỗi HTTP.
  Transport giữ riêng status và header này cho lỗi tạm thời. Retry chờ
  theo header nếu còn đủ ngân sách, dùng 250 ms với header thiếu hoặc sai.
  Giữ tối đa 2 lần thử, 4 giây mỗi lần và 9 giây tổng.
- **Kiểm tra** 39/39 test mục tiêu qua mock/fault injection và lint các
  file sửa đạt. Bao phủ 429/500/503, mất kết nối, AbortSignal, backoff và
  hết ngân sách. Không gọi Gemini live hoặc chạy full regression.
- **Blocker** Không có trong phạm vi kiểm mock. Không có thay đổi production.
- **Điểm dừng** TASK-06B3-A. Chưa bắt đầu 06B3-B.

## TASK-06B3-A — Timeout và ngân sách chờ

- **HEAD trước task** `2b3a94b`, đã push `0b4388a`. Đo ngân sách bằng đồng hồ đơn điệu.
  Timeout thắng nếu transport trả kết quả đúng lúc nhận tín hiệu hủy.
- **Kiểm tra** 18/18 test mock. Backoff tính vào ngân sách, mỗi lần thử
  bị giới hạn theo thời gian còn lại cả khi đồng hồ hệ thống thay đổi.
- **Bước tiếp theo trong 06B3-A** Kiểm `Retry-After` qua SDK bằng fetch giả lập.

## TASK-06B2 — Gemini Live Business Integration

- **Branch** `codex/production-validation-02`. Baseline `84fc29f`;
  HEAD bản sửa `71b1933`. SHA checkpoint tra theo commit tạo báo cáo.
- **PASS nghiệp vụ** Gemini tiếng Việt và query-stock Local khớp PostgreSQL.
  Hai nháp nhập/xuất đúng SKU, số lượng, LOT/HSD và vị trí. STAFF bị 403 khi
  duyệt, MANAGER/ADMIN duyệt đúng quyền. Tồn thực và ledger không đổi sau
  phân loại, lưu nháp hoặc duyệt. Hủy xuất giải phóng reservation.
- **FAIL bổ sung** Các lần gọi Google gặp 503/timeout được ghi lại.
  Chưa thu được success log có modelVersion trong B2. Không nâng mức gọi
  thêm và giữ kết quả B1 ở phạm vi B1.
- **Kiểm tra** Backend 14/14, build/lint đạt. Flutter 13/13 và analyze đạt.
  Lượt live phiếu 42/42 assertion nghiệp vụ.
  [Báo cáo TASK-06B2](TASK-06B2-GEMINI-LIVE-BUSINESS-INTEGRATION.md)
- **Điểm dừng** TASK-06B2. Chưa bắt đầu reliability chuyên sâu.

## TASK-06B2 — Giữ LOT/HSD từ Gemini tới form nháp

- **HEAD trước micro-task** `85820ea`, đã push `71b1933`. Gemini yêu cầu LOT/HSD khi được nêu,
  form giữ mã vị trí, sản phẩm, số lượng, LOT/HSD và chỉ lưu khi người dùng
  xác nhận. Form xuất không tự chọn LOT khác nếu gợi ý không khớp tồn.
- **Kiểm tra** 13/13 test Flutter mục tiêu, analyze, backend build và lint
  đạt. Test form dùng fixture, kết quả provider live được ghi riêng.
- **Bước tiếp theo trong TASK-06B2** Tổng hợp kết quả đối chiếu PostgreSQL
  và phân quyền từ lượt live.

## TASK-06B2 — Chặn thiếu sản phẩm hoặc số lượng sai ở API nháp

- **HEAD trước task** `84fc29f`, đã push `85820ea`. API nháp tương thích từng có thể tìm sản
  phẩm đầu tiên khi chỉ nhận vị trí, hoặc cắt cụt số lượng thập phân.
- **Kết quả** Trả yêu cầu bổ sung trước khi đọc DB trong hai trường hợp.
- **Kiểm tra** Backend build, lint và 14/14 tests service đạt.
- **Bước tiếp theo trong TASK-06B2** Xác nhận dữ liệu Gemini đi qua form
  xem trước, lưu nháp và duyệt trên Local.

## TASK-06B1 — Gemini Live Validation PASS

- **Branch** `codex/production-validation-02`. Tiếp tục từ `c0d59b5`.
  HEAD bản sửa `3293b11`. SHA checkpoint tra theo commit cập nhật báo cáo.
- **Kết quả** Key test và model đã xác minh. Metadata `v1` HTTP 200,
  305 ms. Generation sau sửa HTTP 200, 1.553 ms, service 1.570 ms.
  JSON hợp lệ và provider trả `modelVersion=gemini-3.5-flash-lite` khớp log.
- **Kiểm tra** Log không chứa key, prompt hay SKU synthetic. Build, lint
  và 33/33 test mục tiêu đạt sau bản sửa deadline. Không truy cập database.
  [Báo cáo TASK-06B1](TASK-06B1-GEMINI-LIVE-CONFIGURATION.md)
- **Blocker** Đã gỡ blocker live validation cho phạm vi provider test và
  phân loại synthetic. Các luồng AI nghiệp vụ nằm ngoài phạm vi đã kiểm.
- **Điểm dừng** TASK-06B1 PASS. Chưa bắt đầu TASK-06B2.

## TASK-06B1 — Sửa deadline gửi tới Gemini

- **HEAD trước micro-task** `c0d59b5`. Live metadata HTTP 200, generation
  HTTP 400 do SDK gửi deadline 4 giây, thấp hơn mức Google chấp nhận.
- **Kết quả** Bỏ SDK timeout khỏi cấu hình gửi Google. Giữ `AbortSignal`
  với giới hạn 4 giây mỗi lần thử và 9 giây tổng ở ứng dụng.
- **Kiểm tra** Build, lint và 33/33 test Gemini mục tiêu đạt. Regression
  xác nhận không gửi `X-Server-Timeout` và SDK nhận được tín hiệu hủy.
  Generation live sau sửa HTTP 200, JSON hợp lệ, modelVersion khớp log.
- **Bước tiếp theo trong TASK-06B1** Ghi bằng chứng live và đóng checkpoint.

## TASK-06B1 — Gemini Live Configuration & Connectivity (trước khi có test key)

- **Branch** `codex/production-validation-02`. Baseline `ca276e8`.
  HEAD trước báo cáo `ced55d2`. SHA checkpoint tra theo commit tạo báo cáo.
- **Kết quả** Kiểm cấu hình model/key, runtime metadata, structured JSON và
  log. Đã cố định đích SDK và giữ test key khi seed Local.
  [Báo cáo và cấu hình](TASK-06B1-GEMINI-LIVE-CONFIGURATION.md)
- **Kiểm tra** Lint, build, 47/47 targeted tests và mô phỏng first-seed đạt.
  Google HTTPS metadata không key trả 403. Không có generation live.
- **Blocker** **BLOCKED** cho model metadata có xác thực, generation và
  modelVersion live. `test-environment/runtime/.env.test` đang thiếu key test.
- **Bước tiếp theo** Owner điền key test riêng trong file Local theo báo cáo.
  Dừng ở checkpoint B1.

## TASK-06B1 — Giữ cấu hình Gemini khi seed Local

- **HEAD trước micro-task** `3c9d6e8`, đã push `ced55d2`. Seed lần đầu chỉ nối provisioner ID,
  giữ nguyên `GEMINI_API_KEY` và `GEMINI_MODEL` đã có trong file.
- **Kiểm tra** `node --check` và mô phỏng first-seed đạt với file tạm cùng
  Auth/DB giả lập. Giữ đúng key/model synthetic và thêm đúng provisioner ID.
- **Blocker** File Local thực vẫn thiếu test key riêng.
- **Bước tiếp theo trong TASK-06B1** Ghi hướng dẫn cấu hình và kết quả probe.

## TASK-06B1 — Cố định đích Gemini SDK

- **HEAD trước task** `ca276e8`, đã push `3c9d6e8`. File Local có model mặc định và key trống.
- **Kết quả** Service chọn Gemini Developer API và host HTTPS Google để các
  biến SDK chung không đổi đích đang dùng với `GEMINI_API_KEY`.
- **Kiểm tra** Backend build, lint và 47/47 tests mục tiêu đạt. Test SDK thật
  với fetch giả lập kiểm host, model, key trong header, JSON, modelVersion và
  log không có key/prompt.
- **Blocker** Live validation thiếu test key riêng.
- **Bước tiếp theo trong TASK-06B1** Giữ test key khi seed và ghi hướng dẫn.

## TASK-06G2 — Security Dependencies Hardening

- **Branch** `codex/production-validation-02`. Baseline `4120a1a`, HEAD
  trước báo cáo `f662231`. SHA checkpoint tra theo commit tạo báo cáo.
- **Kết quả** Audit full 33 → 7 entries, moderate 26 → 0. Còn 4 high và 3 low.
  Audit `--omit=dev` 3 → 3 high thuộc cùng advisory deepmerge-ts.
  [Báo cáo TASK-06G2](TASK-06G2-SECURITY-DEPENDENCIES-HARDENING.md)
- **Kiểm tra** Build, lint, Vitest coverage 34/34, HTTP E2E fixture 17/17,
  Vitest env/CORS 17/17. OSV trả 0 kết quả cho sáu tọa độ ML Kit rà soát.
- **Blocker** Prisma 6 chưa có bản vá tương thích. Cần kiểm artifact nếu chọn
  tách CLI để giảm phơi nhiễm. Bản vá tmp nằm ngoài range consumer Mau.
- **Bước tiếp theo** Dừng ở checkpoint G2. Đánh giá tương thích Prisma hoặc
  thay tooling Mau chỉ khi được giao riêng.

## TASK-06G2 — Cập nhật graph lint

- **HEAD trước micro-task** `0468956`, đã push `f662231`. ESLint 10.16.0 và typescript-eslint
  8.74.0 dùng minimatch 11.0.9, theo constraint upstream đã cập nhật.
- **Kiểm tra** `npm run lint`, `npm run build` và 17/17 Vitest về env/CORS
  đạt. Cây minimatch đã đối chiếu bằng `npm ls`.
- **Kết quả audit** Full 16 → 7 entries, gồm 4 high và 3 low.
  Audit `--omit=dev` giữ 3 high.
- **Bước tiếp theo trong TASK-06G2** Ghi advisory, rủi ro còn lại và kết quả
  kiểm Android dependencies.

## TASK-06G2 — Loại graph Jest không dùng

- **HEAD trước task** `4120a1a`, đã push `0468956`. Jest, ts-jest và types Jest không được
  script, cấu hình hoặc test hiện hành sử dụng. Test runner là Vitest.
- **Kiểm tra** Build đạt, 34/34 targeted Vitest với coverage, 17/17 HTTP E2E
  fixture. Không thêm phiên bản package vào lockfile.
- **Kết quả audit** Full 33 → 16 entries. Còn 4 high, 9 moderate, 3 low.
- **Bước tiếp theo trong TASK-06G2** Kiểm bản vá tương thích graph lint.

## TASK-06H2 — Android Release R8/ML Kit Fix

- **Branch** `codex/production-validation-02`. Baseline `252f989` và HEAD
  trước báo cáo `2ae8910`. SHA checkpoint tra bằng
  `git log -1 --format=%H -- docs/TASK-06H2-ANDROID-RELEASE-R8-ML-KIT.md`.
- **Kết quả** Blocker R8 đã đóng. Báo cáo ghi nguyên nhân, phiên bản
  dependencies, kết quả kiểm và SHA-256 hai APK cục bộ.
  [Báo cáo TASK-06H2](TASK-06H2-ANDROID-RELEASE-R8-ML-KIT.md)
- **Kiểm tra** Build release và APK manifest/HTTPS đạt, OCR regression 23/23,
  test signature v2/v3 và smoke `medium_phone` offline đạt.
- **Giới hạn** Chưa kiểm nhận diện ảnh native qua UI và chưa có signer
  production được phê duyệt. APK đã có gồm unsigned và test-signed.
- **Bước tiếp theo** Dừng tại checkpoint H2. Nghiệm thu bản production chỉ
  tiếp tục trong task được giao riêng.

## TASK-06H2 — Sửa blocker build R8

- **HEAD trước task** `252f989`. Commit đã push `2ae8910`.
- **Kết quả** Tái hiện tám lớp ML Kit thiếu. Thêm bốn runtime dependencies
  16.0.1, giữ R8 và phiên bản plugin.
- **Kiểm tra** OCR/parser/navigation 23/23. Release runtime classpath đủ
  năm module ML Kit. Build APK release arm64/x64 với Nest HTTPS đạt.
  APK unsigned đã kiểm manifest, permissions và cấu hình API/Auth HTTPS.
  Bản test-signed xác minh v2/v3, cài và mở màn đăng nhập offline trên
  `medium_phone`, foreground và 0 lỗi nghiêm trọng trong log tiến trình.
  AVD phiên read-only đã dừng.
- **Blocker** R8 đã xử lý. OCR ảnh Android không có luồng UI trong candidate
  để kiểm trên máy. Chưa có APK production-signed.
- **Bước tiếp theo trong TASK-06H2** Ghi provenance artifact và kết quả
  kiểm vào báo cáo.

## TASK-06H1 — Production Client & HTTPS Readiness

- **Branch** `codex/production-validation-02`. Baseline `9d311ea` và HEAD
  trước commit báo cáo `ab82f9a`. SHA checkpoint tra bằng
  `git log -1 --format=%H -- docs/TASK-06H1-PRODUCTION-CLIENT-HTTPS-READINESS.md`.
- **Kết quả** Rà cấu hình Web/Android, Auth và client Direct API. Ghi phương
  án cutover/rollback tương thích SQL004 và thông tin Owner còn cần cung cấp.
  [Báo cáo TASK-06H1](TASK-06H1-PRODUCTION-CLIENT-HTTPS-READINESS.md)
- **Kiểm tra** Flutter 14/14, analyze đạt, Web JS release build và kiểm
  artifact đạt. Gradle signingReport 2/2. Render HTTPS liveness 200 và
  preflight 204 wildcard. Supabase Auth settings 200. Đối chiếu Auth/refresh/
  logout bằng test và bằng chứng Local trước đó.
- **Blocker** Android release dừng ở R8 ML Kit, không có APK để xác nhận
  artifact. Chưa biết Web origin/bundle production, APK đang sử dụng, consumer
  ngoài repo và Auth project khớp Render hay chưa. Cutover chưa được nghiệm thu.
- **Bước tiếp theo** Khi được giao, đối chiếu inventory thực với Owner và
  xác định bản rollback. Dừng tại TASK-06H1.

## TASK-06H1 — Signing Android release

- **HEAD trước micro-task** `72d0c2c`. Commit đã push `ab82f9a`.
- **Kết quả** Release chọn key cấu hình riêng hoặc unsigned. Không còn ký
  tự động bằng debug key.
- **Kiểm tra** Gradle signingReport 2/2, chọn `null` khi thiếu cấu hình và
  `release` với khóa thử dùng một lần. Lượt build đầu vướng plugin registrant
  cũ khi dùng `--no-pub`. Build chuẩn tạo lại registrant rồi dừng ở R8 do
  thiếu lớp ML Kit. Chưa có APK release để xác minh chữ ký hoặc nội dung.
- **Blocker** Phụ thuộc OCR/R8 và khóa phân phối thực. Phần OCR nằm ngoài
  phạm vi H1.
- **Bước tiếp theo trong TASK-06H1** Ghi phương án cutover/rollback.

## TASK-06H1 — Endpoint HTTPS Web/Android

- **HEAD trước task** `9d311ea6bba20eb49dcfa224262ce7b7b98f1889`.
  Commit đã push `72d0c2c`.
- **Kết quả** Dùng chung chính sách endpoint Auth/Nest, kiểm tra cả hai trước
  khôi phục phiên ngoài debug. Local HTTP còn dùng được ở debug.
- **Kiểm tra** Flutter 14/14 targeted, analyze 4 file đạt. Web JS release
  build đạt, có URL Render HTTPS và Auth managed HTTPS, không thấy các URL
  Local/CI đã kiểm trong cấu hình artifact. Có cảnh báo Wasm từ package image.
- **Blocker** CORS thực tế wildcard, origin Web và artifact đang phân phối cần
  Owner đối chiếu. Bản build kiểm chứng cục bộ chưa được deploy.
- **Bước tiếp theo trong TASK-06H1** Xác minh signing Android và ghi phương án
  cutover/rollback.

## TASK-06G1 — Direct API Security Readiness

- **Branch** `codex/production-validation-02`. Baseline `8d315fb`. HEAD trước
  commit báo cáo `2d586f1`. SHA checkpoint tra bằng
  `git log -1 --format=%H -- docs/TASK-06G1-DIRECT-API-SECURITY-READINESS.md`.
- **Kết quả** Đã đối chiếu bằng chứng P0, hash SQL004, RLS/JWT và client
  Direct API. Đã ghi điều kiện cho từng bước rollout, tác động của cô lập tạm
  thời và sáu micro-task để đóng P0. [TASK-06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md)
- **Kiểm tra** Local ownership 8/8, guard 25/25 ở micro-task bên dưới.
  Kiểm hash SQL004, link tài liệu và diff cho commit báo cáo. Dùng lại kết
  quả backup/restore rehearsal đã có.
- **Blocker** P0 production mở. Cần kiểm kê client đang chạy, xác nhận SHA
  thực, cutover, backup mới và Owner approval trước SQL004. Đóng P0 khi có
  catalog và bằng chứng đọc sau áp dụng cho cả phiếu và dòng phiếu.
- **Bước tiếp theo** Khi được giao, xác nhận inventory client thực và artifact
  rollback tương thích. Dừng ở checkpoint TASK-06G1.

## TASK-06G1 — Kiểm tra Local phạm vi phiếu và dòng phiếu

- **HEAD trước task** `8d315fb2ca37cb6dfce688bc3a5a60fc450da487`.
  Commit đã push `2d586f1` — `test(security): verify local order and line ownership`.
- **Kết quả** Ca MANAGER dùng phiếu của STAFF. Bổ sung kiểm tra dòng phiếu
  cho ba vai trò và kiểm phiếu/dòng của chính STAFF. Thiếu fixture thì dừng.
- **Kiểm tra** `node --check` đạt, guard Local 25/25, `--orders-only` 8/8
  với JWT thật và Supabase Local dữ liệu giả. Do cổng host 55421 từ chối kết
  nối, lượt đạt dùng relay loopback tạm thời tới gateway đã qua guard. Relay
  đóng sau test. Không chạy lại suite ghi và không ghi dữ liệu nghiệp vụ.
- **Blocker** P0 production vẫn mở. Kết quả này xác nhận chính sách trên Local.
- **Bước tiếp theo trong TASK-06G1** Ghi điều kiện rollout và các bước còn thiếu.

## PC06-01 / TASK-06A — Functional Completion Audit

- **Task** Kiểm kê Flutter, NestJS và database, đối chiếu QA05 và release.
- **Branch** `codex/production-validation-02`.
- **HEAD đã kiểm kê** `0e136f133a1d68e60ea0f4a00058777081c0fed1` (khớp remote
  trước task). SHA ghi nhận checkpoint là commit chứa mục này, tra bằng
  `git log -1 --format=%H -- docs/TASK-06A-FUNCTIONAL-COMPLETION-AUDIT.md`.
- **Kết quả** 1 P0, 8 P1, 5 P2 và 2 Out of Scope. Báo cáo ghi source,
  bằng chứng và thứ tự xử lý cho từng nhóm. [Audit TASK-06A](TASK-06A-FUNCTIONAL-COMPLETION-AUDIT.md)
- **Kiểm tra** Diff, đường dẫn và bảng phân loại. Test ứng dụng N/A vì chỉ
  thay tài liệu. Dùng lại kết quả QA05 và release theo phạm vi đã ghi.
- **Blocker** Audit hoàn tất. Production còn blocker cô lập phiếu qua Direct
  API (A01). Release còn chờ quyết định Owner, bằng chứng HTTPS và Gemini live,
  xác minh dependency và phạm vi nghiệm thu Android. Target staging/test cho
  kiểm thử ghi release chưa được chỉ định.
- **Bước tiếp theo** Nếu được giao, PC06-02 rà A01/A02 và trình quyết định
  về xử lý trước release. Dừng ở checkpoint này.

## Lịch sử — PC06-DOCS

- **Task:** PC06-DOCS — đối chiếu hướng dẫn, HEAD và báo cáo hiện hành; tạo
  completion backlog và checkpoint.
- **Branch:** `codex/production-validation-02`.
- **HEAD trước task:** `c32b8f2404698bffd775137b4da24d372acbf53a` (khớp origin).
- **HEAD hoàn tất micro-task:** `21c0e3c38ec98e78dcf25f1dc36d51442debca5b`;
  commit docs đã push lên `origin/codex/production-validation-02`.
- **Files:** `docs/PROJECT-COMPLETION-06.md`,
  `docs/PROJECT-COMPLETION-CHECKPOINT.md`.
- **Verification:** kiểm tra markdown/diff và git status; không chạy bộ test
  ứng dụng vì task chỉ thay tài liệu.
- **Kết quả:** ghi backlog từ báo cáo QA05/release gần nhất, không lặp công
  việc đã có bằng chứng; giữ rõ trạng thái NO-GO và approval boundaries.
- **Blocker:** Owner acceptance chưa có; chưa được chỉ định staging/test target
  cho UI write E2E; các bước HTTPS/Gemini/SQL004/deployment phụ thuộc quyết
  định hoặc phê duyệt riêng. Không thực hiện các hành động này trong task docs.
- **Commit/push:** `21c0e3c` — `docs(project): add completion plan and checkpoint`;
  push thành công, working tree sạch.
