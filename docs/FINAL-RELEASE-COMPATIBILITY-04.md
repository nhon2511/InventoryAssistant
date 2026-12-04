# FINAL-RELEASE-04 — TASK-01: Review20 commits và prerequisites

Review range694f95f..e96d032, đúng20 commits. Không chỉ review title: đối chiếu
code allocator/orders/UI/AI, tests, workflow/path filters, scripts production
read-only/private backup và runbooks. Không có Prisma schema change trong range.

| SHA | Kết luận review |
|---|---|
|4c509e1|Pure FEFO allocator/timezone/available/ties/null expiry; unit deterministic.|
|c1113fe|Optional DTO; transaction materialize LOT, request fingerprint, review/confirm expiry; HTTP regression.|
|12cb062|Fail closed ambiguous LOT,409 concurrent transition; actual DB rollback/replay coverage.|
|62ff1f1|Optional Flutter switch giữ manual flow, data boundary gửi FEFO; không sửa generated files.|
|d5a9ce7|Nest CLI update trong range, real glob regression; không major override.|
|a7f5a4f|Business CI strict, bỏ exemption gap; không làm test fail thành PASS.|
|8513edf|Catalog transaction read-only/Direct GET probe, không business writes.|
|c93d6f2|Private backup helper riêng, stdin credentials, archive verification; không restore/modify source.|
|6706fa3|Flutter feature-branch CI và release compile; synthetic config.|
|e029605|Web FEFO multi-LOT confirm và DB ledger checks, diagnostics.|
|aed2141|Compatibility/rollout document; không deployment.|
|83f665f|Production RLS preparation; không apply SQL.|
|5a39abb|Operation correlation start/provider/DB/response, sanitized fields; không mutation retry.|
|3c6635b|Chỉ hai AI read probes cách5s, no retries, không ghi/print data hoặc tạo phiếu.|
|6a605c4|FEFO policy/runbook và strict test semantics.|
|38c7528|Source503 analysis,200 retests, test key placeholder trống.|
|363e6e3|Residual advisory/reachability, không claim0 high.|
|7ce44fe|Scroll semantics dropdown trong runner khi fixture tích lũy, không reset DB.|
|aedf7f4|Monthly code transaction lock tránh distinct-pool draft collision; four concurrent201.|
|e96d032|Final evidence/report, không thêm runtime behavior.|

PR diff với origin/main còn có test-environment changes phase trước; review19
commits của phase đó ở RELEASE-COMPATIBILITY-03.md. Không mô tả toàn PR là chỉ20
commits hoặc dùng CI của PR24 đã merge để chứng minh candidate hiện tại.

## Compatibility và migration prerequisites

- Backend dùng existing tables/columns/idempotency, owner connection; production
  catalog có FORCE RLS=false. Không bắt buộc SQL004 để boot backend mới.
- Frontend FEFO cần backend mới; manual contract cũ giữ. Schema004 chỉ thay
  policies/grants/helper/RPC, không thay DTO/Prisma/trigger/data.
- Fresh production catalog vẫn có sáu broad policy đúng tên; helper chưa có;
  profiles.full_name/phone_number, trusted registry, legacy RPC signature tồn tại.
- SQL004 SHA256 giữ nguyên0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5.
  Fresh backup193334 bytes và approved rehearsal đã đạt; xem RESTORE-REHEARSAL-04.
- Recheck drift/Live SHA/managed backup/owner-ACL recovery ngay trước migration.
  Baseline reserved-limit NOT VALID được giữ, không tự thêm VALIDATE vào004.
- Client cutover ngoài repo chưa thể chứng minh; native hardware E2E chưa có
  thiết bị. Không merge/deploy/apply/tag chỉ vì Local tests/CI xanh.

Thứ tự Owner approval: backend → frontend/client cutover →004 riêng → post-GET/
catalog verification và smoke. Không production write canary nếu chưa được phép.
Runtime model Gemini chờ deployment được duyệt và safe logs, không đổi env để
điều tra. PR/release notes là candidate review artifacts, chưa production-ready.
