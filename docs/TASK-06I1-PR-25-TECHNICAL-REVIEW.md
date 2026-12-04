# TASK-06I1 — Technical review PR #25

Ngày 04/12/2026. **Giữ Draft để Owner quyết định.** GitHub có thể hợp nhất candidate về mặt kỹ thuật. P0 phân quyền đã biết vẫn chặn release production. Nếu merge vào `main` có thể kích hoạt deploy, Owner cần xác minh và tách hai bước trước merge. Trạng thái auto-deploy bên ngoài repo chưa được kiểm chứng.

## Git và phạm vi

| Kiểm tra | Bằng chứng |
| --- | --- |
| Worktree review | `InventoryAssistant-validation-02` sạch khi bắt đầu. Sau fetch, HEAD local, remote và head PR đều là `8e1c310f2731ccbb2b7f815b7bbaf9c57d611b6f`. |
| PR | [#25](https://github.com/nhon2511/InventoryAssistant/pull/25), `codex/production-validation-02` → `main`, Draft, `MERGEABLE / CLEAN`, trường reviewDecision trống tại thời điểm kiểm. |
| Divergence | `origin/main` ở `f673d03`, merge-base `2b909fa`. Candidate có 137 commit riêng, main có 1. Tree main và merge-base cùng `dde7dece`. Diff review gồm 215 file, +20.994/−8.384 dòng. Các số liệu này tính trước commit báo cáo. |
| Project gốc | Kiểm tra chỉ đọc tại `InventoryAssistant`, nhánh `codex/project-delivery-20261201`, HEAD `a18641d`. Có 138 mục porcelain tính cả file untracked. Đối chứng dùng status, diff staged/unstaged và nội dung untracked, không bao gồm file ignored. |

## Nhận xét theo mức độ

| Mức | Phát hiện và tác động | Cách xử lý |
| --- | --- | --- |
| **P0 · production** | 06G1 đã xác nhận STAFF có thể đọc phiếu người khác qua Supabase Direct API. Nest kiểm owner trên route phiếu, nhưng client có thể dùng Direct API độc lập. SQL004 trong PR mới có bằng chứng trên Local. | Giữ release production ở trạng thái chặn. Theo thứ tự 06G1/H1, xác minh backend, kiểm kê Web/APK/integration cũ, cutover và rollback client, rồi trình Owner duyệt backup/SQL/impact/recovery. Chỉ đóng P0 sau đối chứng đúng role trên target được duyệt. [06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md) · [06H1](TASK-06H1-PRODUCTION-CLIENT-HTTPS-READINESS.md) |
| **P1 · API legacy** | `POST /api/v1/ai/create-draft` trong `backend/src/ai-assistant/` ghi phiếu và thiếu khóa replay. Retry sau khi mất phản hồi có thể tạo phiếu thứ hai. Flutter hiện hành gửi qua Orders. Consumer bên ngoài chưa được kiểm kê. | Xác nhận caller trước cutover. Nếu còn sử dụng, chuyển sang Orders hoặc bổ sung idempotency và test cùng actor/payload trước phát hành cho caller đó. [06B3-C](TASK-06B3-C-GEMINI-FINAL-RELIABILITY.md) |
| **P1 · artifact Android** | APK 06F1 trỏ production được build trước bản sửa R8. APK 06F2 có bản sửa nhưng trỏ HTTPS Local và ký thử. Dùng lại 06F1 sẽ đưa lỗi constructor vào artifact. | Trước phân phối phải build mới từ source đã sửa, kiểm target, manifest, signing, SHA và constructor. [06F2](TASK-06F2-ANDROID-RELEASE-RUNTIME-VALIDATION.md) |
| **P2 · coverage R8** | Regression có bằng chứng runtime cho candidate. `.github/workflows/flutter-ci.yml` build Web, chưa tự động kiểm APK release đã minify hoặc phát hiện constructor bị R8 loại. | Thêm kiểm tra build release và bốn constructor nếu thay đổi plugin, Gradle hoặc keep rules. Smoke native theo ma trận bên dưới. |
| **P2 · số phiếu tháng** | Trong `backend/src/orders/orders.service.ts`, khóa theo prefix xử lý cạnh tranh nhưng vẫn lấy mã lớn nhất theo thứ tự chuỗi. Khi đã có cả hậu tố `9999` và `10000`, sắp xếp giảm dần dạng chữ số thông thường lại chọn `9999`. Lượt tiếp theo có thể đụng unique constraint. Logic sắp mã đã tồn tại trên main. | Test biên 9.999–10.001 theo prefix trước khi hỗ trợ quy mô đó. Cần cấp số theo giá trị số. 06I1 kiểm ví dụ sắp chuỗi độc lập, chưa chạy ca này trên PostgreSQL. |
| **P2 · dependency** | 06G2 ghi nhận 3 high theo cây production và 4 high toàn backend. Số đếm gồm cả package cha; đường đã xác định đi qua Prisma config/tooling và CLI tương tác. | Duy trì mitigation 06G2, đánh giá bản vá tương thích khi đổi lockfile. Đây là số liệu audit 06G2. [06G2](TASK-06G2-SECURITY-DEPENDENCIES-HARDENING.md) |

## Diff theo nhóm

| Nhóm | Phạm vi và kết quả đối chiếu |
| --- | --- |
| Flutter Web và nghiệp vụ | `lib/bootstrap.dart`, `lib/core/network/`, `lib/core/di/`, `lib/features/{inventory,orders,reports,stocktake}/`. Kiểm tra endpoint HTTPS, token từ session, danh mục và phiếu qua Nest, mapping lỗi và refresh UI. Supabase Auth và datasource realtime vẫn có mặt. Flutter ≥3.47, CI ghim 3.47.1. `pubspec.yaml` đóng gói asset `.env`, vì vậy mỗi lần build release phải kiểm nội dung asset chỉ có cấu hình client công khai. |
| AI và nhập liệu | `backend/src/ai-assistant/`, `lib/features/ai_assistant/`, `lib/features/inbound/`, `lib/core/services/`. Retry có timeout cho generation/read, review transcript/OCR và preview trước khi lưu phiếu. Đối chiếu test timeout/replay, lifecycle scanner, fixture và bằng chứng native của B/C/D/E/F2. |
| Nest, Auth, nghiệp vụ kho | `backend/src/{auth,products,orders,inventory-contract}/`. Auth test được giới hạn ở môi trường Local, barcode lookup có endpoint riêng, FEFO trừ phần đã reserve và lọc hết hạn. Draft kiểm owner/payload khi replay, khóa cấp mã theo tháng. Kiểm tra unit spec và các kiểm chứng thật trong `scripts/test-environment/`. |
| Prisma và SQL | Diff không đổi schema Prisma hay thêm migration dưới `supabase/migrations/`. Có raw SQL khóa trong transaction Nest và hai script review tại `backend/sql/release/final04_restore_prerequisites.review.sql` và `backend/sql/test-environment/004_direct_api_hardening.review.sql`. Workflow business dùng stack synthetic, kiểm identity/checksum và backup trước SQL Local. |
| Dependency, Android | Review manifest, Gradle, pubspec và lockfile npm/Dart, migration tooling test Nest sang Vitest, `image_picker` và các dependency ML Kit 16.0.1 cho OCR. Cấu hình signing có thể build unsigned nếu thiếu key. Keep rule giới hạn constructor công khai không tham số của ML Kit registrar. |
| CI, tooling, tài liệu | Ba workflow, script QA/restore, fixture seed, evidence và tài liệu bàn giao. Một số harness QA05 cũ dùng đường dẫn worktree/emulator cố định, ví dụ `scripts/test-environment/android-back-qa.mjs`. Các script đó dành cho môi trường rehearsal được mô tả. |

## File ngoài ý muốn và secret

- Duyệt danh sách 215 file và scan 400 blob trong lịch sử riêng của candidate. Không có kết quả khớp các mẫu đã kiểm cho private key, Google API key, GitHub token, Supabase secret hoặc JWT, cũng như ba giá trị cấu hình nhạy cảm Local được đối chiếu trong bộ nhớ.
- Không thấy APK/AAB, keystore, `key.properties`, dump DB, `.env` thật hoặc nội dung `test-environment/runtime/` trong cây Git. `.env.test.example`, config và SQL thử, seed synthetic, JSON bằng chứng và chín ảnh QA05 được commit có chủ đích. Đã xem loạt ảnh QA05. Các kiểm tra theo mẫu có giới hạn với secret không nhận diện được.

## CI và Supabase Preview

| Check trên `8e1c310` | Kết quả |
| --- | --- |
| Backend CI · pull_request | [PASS](https://github.com/nhon2511/InventoryAssistant/actions/runs/47332305119) · generate/validate Prisma, build, lint, unit, e2e và guard |
| Business Database Integration · pull_request | [PASS](https://github.com/nhon2511/InventoryAssistant/actions/runs/47332305156) · Nest, PostgreSQL/Supabase Local, role/RLS, Auth và seed |
| Flutter CI · pull_request / push | [PR PASS](https://github.com/nhon2511/InventoryAssistant/actions/runs/47332305157) · [push PASS](https://github.com/nhon2511/InventoryAssistant/actions/runs/47332295787) · generated code, analyze, test và build Web release |
| Supabase Preview | **SKIPPED** theo GitHub Checks API, check run `145038730018`. App Supabase báo nhánh Git chưa liên kết với Supabase Branch. Không có kết quả kiểm thử hosted preview. CI Local vẫn cung cấp bằng chứng nghiệp vụ/RLS của cấu hình synthetic; trạng thái RLS production theo 06G1. |

## Regression trước merge và release

1. Nếu chỉ thêm tài liệu vào `8e1c310`, kiểm diff/checkpoint và CI tự động ở SHA mới. Với cùng nội dung ứng dụng và cùng tree base, dùng lại bằng chứng business, Gemini, voice và emulator đã có.
2. Với bản sửa R8 hiện tại, 06F2 đã tái hiện lỗi rồi xác nhận camera preview và OCR Photo Picker thực trên APK release Local. 06I1 đối chiếu lại SHA-256 `ccfdd379f6f3eac5b2a7e3c5c1ea53d2c2d72790bacdad8bcdc2a6421f9b8f98` và bốn constructor trong `build/app/outputs/mapping/release/seeds.txt`. Nếu đầu vào Android thay đổi, build lại APK minified, kiểm constructors và chạy đúng hai ca native này, đọc logcat tìm lỗi reflection/crash. Quét QR virtual scene vẫn **BLOCKED** ở 06F2; ca trên điện thoại theo [checklist](PHYSICAL-DEVICE-TEST-CHECKLIST.md).
3. Nếu main hoặc candidate thay đổi code, tính lại merge-base và chọn regression theo diff. Với Auth/SQL/Orders chạy Business Database Integration Local (owner, replay, FEFO). Với Flutter chạy spec trực tiếp cùng analyzer và Web release. Với thay đổi transport AI chạy mock timeout/retry; với thay đổi lockfile chạy install từ lock và audit đúng phạm vi.
4. Hosted preview, xác minh production hiện tại và ký/phân phối APK production đều **NOT TESTED** trong review. Owner quyết định readiness sau khi biết quan hệ merge/deploy và xử lý các điều kiện release nêu trên.

Điểm dừng tại TASK-06I1.
