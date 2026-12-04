# AUTONOMOUS-DEMO-QA-05 — Kiểm thử demo tự động

Ngày kiểm thử: 02/12/2026, Asia/Saigon. Tiếp tục từ FINAL-RELEASE-04,
không chạy lại restore rehearsal. Phạm vi ghi duy nhất là Supabase Local
`smartwms-business-e2e-01`; không dùng production hay dữ liệu restore.

**Kết luận:** Demo Ready trong phạm vi Local, AI MOCK và emulator đã kiểm thử.
Release Ready / Production Ready: **NO-GO**, chưa có Owner acceptance cho
phát hành, còn security/HTTPS/Gemini live và rollout production riêng.

## Kết quả thực tế

| Bộ kiểm thử | Trước QA05 | Kết quả cuối |
|---|---:|---:|
| Backend unit | 258 | 258/258 PASS |
| HTTP E2E | 40 | 40/40 PASS |
| Business PostgreSQL integration | 135 | 135/135 PASS |
| RLS/JWT | 31 | 31/31 PASS |
| Auth session refresh/logout | 15 | 15/15 PASS |
| Flutter tests, cấu hình CI | 178 | 186/186 PASS |
| Flutter analyze | PASS | PASS, không có issue |
| Flutter Web release build | PASS | PASS; compile, không phải HTTPS release E2E |
| Playwright regression cũ | 29 | 29/29 PASS, backend thường/AI unavailable |
| Web workflow mới | — | 93/93 mỗi viewport, cả 4 viewport |
| Web đối soát snapshot/date riêng | — | 15/15 mỗi viewport, cả 4 viewport |
| Android native catalog | — | 1/1 scenario, 5 assertion PASS |
| Android native business/lifecycle/signup | scenario auth trước đó | 1/1 scenario, 18 assertion PASS |
| Android OS Back trên APK thường | — | 4/4 PASS, không dùng integration binding |
| Android local timestamp | — | UI/API/PostgreSQL PASS, offset +0700 |
| APK thường, không test defines | PASS | build/install PASS, SHA pin bên dưới |
| APK scan private credential literals | — | 595 ZIP entries, 0 match |

Flutter chạy đúng flags CI: `flutter test --coverage
--dart-define=NEST_API_BASE_URL=https://api.example.test`. Không tính test bị
skip thành PASS. Lượt local không define trước đó có canonical-URL test skip;
lượt CI parity cuối đã chạy đủ186 case. Tám case mới kiểm cache2, AI resolver2,
keyboard pending1 và ngày giờ3.

HTTP thực tế trong UI: create201, edit200, delete204, review201,
confirm200, count200; missing JWT401; các regression RLS/RBAC kiểm403 và
AI unavailable503. Health Local cuối: liveness200, readiness200, products
không token401. PostgreSQL cuối: tồn âm0, reserved âm0/vượt on-hand0.

## Ma trận UI, role và platform

| Phạm vi | Web 4 viewport | Android native |
|---|---|---|
| Đăng ký, validation và role mới STAFF từ DB | PASS | PASS |
| Login/logout ADMIN, MANAGER, STAFF | PASS | PASS |
| ADMIN CRUD sản phẩm/vị trí | PASS | PASS, scenario catalog riêng |
| STAFF bị ẩn quyền tạo danh mục | PASS | PASS |
| STAFF nháp nhập nhiều LOT; MANAGER duyệt; owner hoàn tất | PASS | PASS |
| FEFO nhiều LOT, reservation sau duyệt, hoàn tất xuất | PASS | PASS |
| Chọn LOT thủ công | PASS | PASS |
| MANAGER kiểm kê, adjustment+1 và ledger | PASS | PASS |
| Dashboard/reports | PASS, đối soát tổng API/SQL riêng | PASS render; API/SQL balances từng mốc |
| AI query, nháp/form/review không đổi tồn | PASS, MOCK | PASS, MOCK |
| Empty/loading/network/401 và login lại | PASS, fault injection có ghi rõ | network offline/retry và signup validation PASS |
| Background/resume, cancel logout | không áp dụng mobile lifecycle | PASS qua ADB và UI |
| Back hệ điều hành, không crash | không áp dụng OS Android | PASS trên APK thường |

Không tuyên bố đã chạy mọi tổ hợp role×feature trên native: ví dụ CRUD danh
mục bằng MANAGER, native expired JWT và hardware scan/voice riêng còn
**NOT TESTED**. Backend/RLS tests và Flutter shared widget tests kiểm các
permission/error contracts liên quan; không thay thế bằng chứng UI native.

## Acceptance criteria và phương pháp

- Web: thao tác Playwright trên Flutter UI tại 1920×1080, 1366×768,
  768×1024 và 390×844. Đăng ký/ba role, CRUD danh mục, nhập nhiều LOT,
  duyệt/hoàn tất, xuất FEFO và LOT thủ công, reservation, kiểm kê, ledger,
  dashboard/reports, AI, empty/loading/network/session expiry.
- Android: Flutter Integration Test trên emulator, ADB screenshot, Back,
  background/resume và ngắt/khôi phục đường reverse đến backend Local.
  Không tạo kết quả UI bằng cách ghi trực tiếp qua API/database.
- Các thao tác ghi đi qua UI → NestJS → Prisma/PostgreSQL. Request response
  và SELECT PostgreSQL kiểm chứng kết quả, không chỉ dựa vào toast.
- Bộ test chặn Direct API DML/legacy Edge và origin ngoài allowlist; guard
  kiểm Docker identity, ports và targets. SDK Gemini mock chỉ được bật với
  project test đúng tên và flag tường minh; Auth/JWT/database vẫn là thật.
- Không lưu HAR, token, password, prompt thật, raw Auth response hoặc logcat
  thô. Runtime configs/logs/defines nằm trong ignored private runtime.

## Bằng chứng nghiệp vụ

Mỗi lượt dùng SKU/LOT `QA05-...` riêng, không sao chép dữ liệu thật.

| Mốc | Tồn thực có | Reservation | Số dòng ledger của sản phẩm |
|---|---:|---:|---:|
| Nháp nhập EARLY 10 / LATE 20 | 0 | 0 | 0 |
| Duyệt nhập | 0 | 0 | 0 |
| Hoàn tất nhập | 30 | 0 | 2 |
| Nháp xuất FEFO 12 | 30 | 0 | 2 |
| Duyệt xuất FEFO | 30 | 12 | 2 |
| Hoàn tất xuất EARLY 10 / LATE 2 | 18 | 0 | 4 |
| Xuất thủ công LOT LATE 1 | 17 | 0 | 5 |
| Kiểm kê LOT LATE lên 18 | 18 | 0 | 6 |
| Nháp AI và duyệt nhập 2, chưa hoàn tất | 18 | 0 | 6 |

HSD EARLY 31/01/2030, LATE 31/12/2030 được kiểm tra trên dòng phiếu
và PostgreSQL. Không dùng thứ tự UI làm bằng chứng FEFO: phải xác nhận
response split 10/2 và balances sau reservation/confirmation.

## Lỗi có bằng chứng và bản sửa

| Lỗi | Expected / actual trước sửa | Bản sửa / regression |
|---|---|---|
| QA05-01: cache tồn theo sản phẩm cũ | Sau duyệt xuất API/DB reserved=12, UI vẫn 0 | `3355452`: invalidate snapshot, overview và product family sau review/confirm/cancel/count; hai widget tests |
| QA05-02: mất dữ liệu gợi ý AI khi mở form | Giữ sản phẩm/vị trí/quantity; actual mở form trống | `4097897`: dùng resolver domain hiện có, chuyển preview qua `/ai-draft`; kiểm unique identity, multi-line/LOT/note và không ghi khi chỉ mở preview |
| QA05-03: gửi bàn phím khi AI bận làm mất nội dung | Giữ `Second query`; actual chuỗi rỗng | `d44efa1`: chỉ clear khi controller nhận tin; test tái hiện FAIL trước sửa và PASS sau sửa; nhãn nút chat có thể truy cập |
| QA05-04: banner unavailable cố định | Không báo dịch vụ hỏng khi query thành công | `6ecb920`: hướng dẫn review trung lập; lỗi unavailable thực vẫn hiển thị theo response |
| QA05-05: timestamp UTC không ghi nhãn | Giờ/ngày theo thiết bị như ledger; actual chi tiết phiếu hiện UTC | `f39c907`: toLocal trong detail/list/reports; ba widget tests, Web4 viewport và APK Android +0700 |

Sai lệch của test driver được sửa riêng: date input semantics không phản ánh
read-only controller value; menu Flutter chỉ expose phần đang thấy; dropdown
có thể đã chọn LOT; compact header không chứa tên role; toast cần thời gian
để biến mất. Không sửa FEFO/schema để chiều các giả định sai của test.

Một lượt tablet song song nhận409 ở review, log public ghi “Concurrent order
state changed; retry with the same idempotency key”. Không retry ghi tự động;
lượt tuần tự đạt93/93. Business integration vẫn kiểm concurrency/rollback/
idempotency độc lập. Không đổi transaction isolation để làm test xanh.

CI từng fail một test ngày trên reports vì chưa scroll tới đúng ListTile, còn
local có thể nhận nhầm ngày ở header. `9e8779a` scope assertion vào row thật,
không nới expected/skip test. Bộ parity186 case đã PASS.

ADB KEYCODE_BACK trong integration binding từng đưa Activity ra background;
không gắn nhãn PASS cho lượt đó. OS Back được kiểm độc lập trên APK thường:
SHA cài thực khớp manifest, dialog đóng, app vẫn foreground, count sản phẩm
không đổi. Logcat theo đúng PID: fatal0, overflow0, unhandled0.

Emulator thiếu storage sau nhiều lần thay APK. Chỉ phiên `-read-only` do lượt
QA sở hữu được restart với no-snapshot flags; không wipe-data, dọn app khác,
đổi AVD gốc hoặc tác động Docker/database. Sau restart, APK cuối cài và Back PASS.

## Evidence và provenance

[Manifest 15 suites, kết quả allowlist và SHA ảnh](evidence/demo-qa-05/results.json).
Chín ảnh đã kiểm bằng mắt; không có màn hình credentials, token hoặc dữ liệu thật.
Không có ảnh được tạo lại để giả kết quả.

- [Desktop dashboard](evidence/demo-qa-05/web-desktop-dashboard.png).
- [Laptop reports](evidence/demo-qa-05/web-laptop-reports.png).
- [Tablet FEFO 10/2, giờ local](evidence/demo-qa-05/web-tablet-fefo.png).
- [Mobile Web ledger](evidence/demo-qa-05/web-mobile-ledger.png).
- [Native ledger](evidence/demo-qa-05/android-ledger.png),
  [AI MOCK](evidence/demo-qa-05/android-ai-mock.png),
  [native giờ local](evidence/demo-qa-05/android-local-order-time.png).
- [OS Back trước](evidence/demo-qa-05/android-back-before.png) /
  [sau](evidence/demo-qa-05/android-back-after.png).

Workflow đầy đủ chạy app source `6ecb920`; patch sau đó chỉ định dạng thời gian.
Các view đối soát và APK thường dùng `f39c907`, đã kiểm lại riêng trên cả Web
và Android. Test/report/tooling commits tiếp theo không thay cây ứng dụng.
Ảnh ở các mốc khác nhau; tổng toàn DB thay đổi theo fake fixtures, không dùng
hai ảnh khác thời điểm làm đối soát. Số lượng từng SKU tại mỗi mốc có API/SQL.

APK private: worktree mobile `build/app/outputs/flutter-apk/app-debug.apk`,
entry `lib/main.dart`, debug Local, không test defines. SHA256:
`93799a4255fa0f1223be075a9812234a85cfcc6ca47a5803d9e37277ef5ddc86`.
Không commit APK. Build guard kiểm lib/android/pubspec tree tương thích với
validation và từ chối source dirty/stale; đã kiểm refusal và build hợp lệ.

## CI và tương thích release

Head source/test/evidence `2ab3e39` đã có ba CI SUCCESS:
[Backend](https://github.com/nhon2511/InventoryAssistant/actions/runs/46822629152),
[Business DB](https://github.com/nhon2511/InventoryAssistant/actions/runs/46822629088),
[Flutter](https://github.com/nhon2511/InventoryAssistant/actions/runs/46822629077).
Commit báo cáo sau đó chỉ đổi tài liệu; kiểm head mới nhất tại
[PR25 checks](https://github.com/nhon2511/InventoryAssistant/pull/25/checks).
Supabase Preview là SKIPPED, không tính là PASS/deploy.

QA05 không thêm schema/migration hoặc API mới. Client tiếp tục dùng Nest cho
nghiệp vụ; UI fixes không phụ thuộc SQL004 mới. Delta004 production vẫn chưa
được thực thi. Giữ rollout/backup/recovery của FINAL-RELEASE-04, xác minh đúng
backend contract trước frontend cutover; không dùng APK Local thay bằng chứng
release HTTPS. Không merge, deploy, tag hoặc đổi Render Environment.

Workspace gốc: vẫn95 modified/untracked; 138 checksum file đối chiếu baseline
không thay đổi. Docker inventory: không mất container/volume/custom network
cũ; restore sandbox vẫn `exited`. Không chạy lại restore hoặc xóa backup/volume.

## Gemini

Các kết quả AI ở đây là **MOCK SDK, không phải Gemini live**. Query vẫn đi
qua Nest auth và đọc PostgreSQL Local; provider generation dùng fixture xác
định. Mock contract có kiểm missing flag bị từ chối, tiếng Việt, SKU/location,
query answer ghi rõ MOCK và upstream 429. Không có test key riêng được xác
nhận, không suy diễn nguyên nhân production 503 hoặc GEMINI_MODEL runtime.

## Giới hạn và các quyết định Owner

- Gemini live/model runtime production: **BLOCKED**, thiếu test key/log runtime
  đủ trường. Bằng chứng 503 trước đây không đủ quy nguyên nhân upstream.
- Camera thật, scan nhãn thật, OCR ánh sáng thực, microphone/nhận dạng giọng
  nói thực và thiết bị Android vật lý: **NOT TESTED** trong lượt emulator này.
- Web QA dùng debug build với HTTP Local; release build chỉ kiểm compilation.
  NestApiClient vẫn từ chối HTTP trong release. Chưa xác nhận cutover HTTPS
  của release client bằng kết quả debug Local.
- Reload lúc Auth đang khôi phục có thể đưa về dashboard; test quay lại
  màn hình mục tiêu sau khi session sẵn sàng. Không tuyên bố deep-link restore PASS.
- Có lỗi đọc kết nối nhất thời trên emulator sau đổi role; một lần bấm
  “Thử lại” trên UI khôi phục. Chưa xác định nguyên nhân transport gốc;
  không retry thao tác ghi hoặc thay đổi database để né lỗi.
- Audit thực tế: production 3 high; toàn backend 4 high, 26 moderate, 3 low.
  Không chạy audit fix force. Xem security review FINAL-RELEASE-04.
- SQL004 production, Direct API bypass đã ghi nhận trước đó, Owner acceptance,
  merge/deploy và production smoke vẫn thuộc quyết định triển khai riêng.

## Owner acceptance và bàn giao

[Runbook khởi động / chạy lại / demo 12–15 phút](delivery/DEMO-QA-05-RUNBOOK.md).
Không chạy bootstrap/reset để khởi động lại một môi trường đang có dữ liệu.

- [x] Agent: Local isolation, actual UI writes, role/stock/ledger checks, artifacts.
- [x] Agent: regression và code-head CI có bằng chứng; không bỏ qua failure.
- [ ] Owner nghiệm thu phạm vi Demo Local + AI MOCK và ba tài khoản private.
- [ ] Owner chấp nhận/ưu tiên các giới hạn native/hardware/transport/deep-link.
- [ ] Owner xác nhận live Gemini bằng key/log runtime riêng nếu yêu cầu live demo.
- [ ] Owner xử lý/chấp nhận security findings và xác minh HTTPS release cutover.
- [ ] Owner phê duyệt SQL004 production, backup/recovery, smoke và cửa sổ rollout.
- [ ] Owner phê duyệt merge/deploy riêng. QA05 không thay thế phê duyệt đó.

**Demo Ready: YES, có giới hạn đã nêu. Release Ready: NO-GO.
Production Ready: NO-GO.** Không có tác vụ production nào được thực thi.

## Commits QA05

Danh sách source/test/tooling và runbook đến lúc đóng gói evidence:

| Commit | Micro-task |
|---|---|
| c974af5 | Guarded deterministic Gemini fixture |
| 3355452 | Refresh inventory caches after order/count writes |
| 4097897 | Preserve resolved AI draft in review form |
| 95a2edb | Native three-role LOT/FEFO/count workflow |
| 84ab5e6 | Mock Vietnamese draft/query/error contract checks |
| d44efa1 | Preserve unsent input while AI processing; action labels |
| 6ecb920 | Correct static AI availability banner |
| 44d3f95 | Four-viewport UI CRUD/business/recovery workflow |
| 75fabba | Native catalog/AI/signup/lifecycle/network cases |
| aa8c86d | Normal APK pinning, OS Back and sanitized logcat |
| f39c907 | Device-local order timestamps |
| 9e8779a | Scope report date regression to actual visible row |
| 4458ff7 | Reject stale/dirty native app source builds |
| ecd87f3 | Four-viewport numeric snapshot/time reconciliation |
| 0052e71 | Reproducible safe demo/owner runbook |
| 2ab3e39 | Sanitized evidence exporter, manifest and screenshots |

Commit báo cáo này và HEAD cuối xem tại feature branch
`codex/production-validation-02`; không push main, force push hoặc tạo commit rỗng.
