# FINAL-RELEASE-04 — TASK-04/05: Security và Gemini finalization

## Dependency audit thực tế

npm audit backend:33 tổng (3low/26moderate/4high/0critical); omit-dev3high.
npm outdated: Prisma wanted trong range vẫn6.19.3; Mau không có compatible
update được báo. Không dùng audit fix --force, không nâng/override major.

| High npm entry | Dependency path / điều kiện | Kết luận |
|---|---|---|
|deepmerge-ts7.1.5|Prisma6.19.3→@prisma/config; merging recursive object graphs|Patch8 ngoài major; không có HTTP request path import config merger được tìm thấy.|
|@prisma/config|Ancestor của cùng deepmerge advisory|Không phải advisory gốc thứ hai; npm vẫn phân loại production qua client optional peer.|
|prisma|Ancestor CLI/config của cùng root|Đề xuất npm Prisma7.10.1 là major; chưa có proof deployed artifact loại CLI.|
|tmp0.0.33|Mau→inquirer8→external-editor3, untrusted prefix/postfix/temp symlink|Tooling interactive;0.2.6 ngoài range consumer, không ép override.|

Advisories/versions/remaining moderate và low chi tiết ở
[SECURITY-HARDENING-03](SECURITY-HARDENING-03.md). Audit mới vẫn cùng7 direct
advisories, không diễn giải33 npm entries là33 root vulnerabilities.
Không cho user HTTP input vào Prisma/build glob/temp options; CI/timeouts,
không interactive editor/deploy tooling trên input không tin cậy. Giữ Prisma
upgrade/artifact pruning thành task compatibility riêng có regression, không
tuyên bố risk đã hết chỉ từ source reachability. Cần Owner review residual risk.

## Authorization / RLS / exception leakage

- HTTP E2E40/40: thêm7 AI cases, reject thiếu/forged JWT401, role authority
  outage503, extra actor/approval/status fields400 trước mutation; ba role dùng
  đúng actor từ verified principal. Không auto retry hoặc auto approve.
- Unit258, AI32 (subset), dependency regression3, Local RLS31 và auth sessions15
  đều PASS. Exception responses không raw SDK/SQL/credential; role DB lookup
  failure không thành401/403. Client không fallback Direct API khi Nest lỗi.
- Production smoke read-only29 checks:28 pass,1 failure security mong đợi trước
  SQL004: STAFF Direct API read phiếu người khác200 có hàng. Không đánh dấu PASS
  hoặc bỏ failure bằng allowlist; tool exit1, Production Ready vẫn NO-GO.
- Liveness/readiness200, missing/invalid JWT401; cả ba trusted roles200 và21
  business GETs200. Không có production business write/RPC probe hoặc AI draft.
- Secrets scan kiểm giá trị credential hiện có trên diff và ignored patterns;
  không commit raw backup/config/native test defines/token hoặc output rows.
  Không coi đây là chứng nhận scanning toàn Git history/remote deployed artifact.

## Gemini và correlation

Structured start/failure/success có cùng operation requestId, model đã sanitize,
stage database/provider/response_validation, attempt/status/duration khi có.
Không key/token/prompt/stock rows/raw SDK errors.32 deterministic tests kiểm
timeout/AbortSignal, bounded attempts2,4s/attempt,9s generation budget, rate limit,
Retry-After budget, upstream/config/model/invalid-response, DB errors và no retry
mutation. Correlation hiện là operation server-side, không khẳng định đã có
end-to-end HTTP trace header xuyên mọi reverse proxy.

Dedicated Gemini test key hiện chưa cấu hình; không lấy production key để chạy
Local. AI draft/duyệt/complete kiểm thực trong Business135; parse-intent/query-stock
Local trả503 thiếu key có UI message an toàn. Production hai read requests200
ở phase trước chỉ là point-in-time availability, không xác nhận runtime model.

Sau Owner merge/deploy backend: lấy Live SHA mới, log ai_runtime_configuration/
ai_runtime và ai_read_success model/modelVersion; đối chiếu GEMINI_MODEL, chỉ
boolean configured cho key. Retest đọc giới hạn bằng probe có sẵn, không create
draft production. Historical50301/12/2026 thiếu upstream/category/duration và
timezone/deployment correlation, chưa đủ bằng chứng kết luận nguyên nhân.
Không tự thay Render Environment hoặc deploy để có diagnostics.
