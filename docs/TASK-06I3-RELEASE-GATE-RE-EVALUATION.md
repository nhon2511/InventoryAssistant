# TASK-06I3 — Release Gate Re-evaluation

Ngày 04/12/2026 (Asia/Saigon). Baseline `d4fe912e49d62bff0c3cad4e8d15ce5bf56b4f08`, base `f673d03b24e6393d51d0a4fca95714e81aa44be2`. Bản sửa source được review là `b82978b55f411d838c6bb51a26b6991546b38cff`. Commit báo cáo và checkpoint tiếp theo chỉ đổi tài liệu. Dùng HEAD của PR sau commit tài liệu khi duyệt merge, và dùng SHA trên `main` sau merge để chốt deploy riêng. [06I1](TASK-06I1-PR-25-TECHNICAL-REVIEW.md) · [06I2](TASK-06I2-SECURITY-PRODUCTION-RELEASE-GATE.md) · [PR #25](https://github.com/nhon2511/InventoryAssistant/pull/25)

## Inventory production do Owner xác nhận

| Hạng mục | Bằng chứng Owner |
| --- | --- |
| Render | `smart-wms-api`, `nhon2511/InventoryAssistant`, nhánh `main`, Root Directory `backend/`. Auto-Deploy **Off**. Live `f673d03`, các deploy thành công trước đó `852a33f` và `43f14a9`. |
| Build và start | Build `npm ci --include=dev && npx prisma generate && npm run build`. Pre-Deploy trống. Start `npm run start:prod` gọi `node dist/main`. Đối chiếu package scripts, Prisma service và schema. Các lệnh trên tạo client/biên dịch/khởi động, không chạy migrate hoặc DB push. |
| Runtime | `NODE_ENV=production`, `PRISMA_SKIP_CONNECT=false`, `API_PREFIX=/api/v1`. Owner xác nhận Live đã phục hồi sau đổi mật khẩu DB. Health và readiness HTTP 200, DB connected. Readiness kiểm kết nối/SELECT 1. Quyền nghiệp vụ còn cần đối chiếu. |
| Auth/DB và AI | `DATABASE_URL`, `DIRECT_URL` và `SUPABASE_URL` đã cấu hình, project ID quan sát được khớp. Model `gemini-3.5-flash-lite`, Gemini key đã cấu hình. Cần bằng chứng issuer/JWKS và role theo đúng target trong smoke được duyệt. |
| CORS | Owner chưa thấy biến `CORS_ORIGINS`. Source mặc định wildcard nếu biến không có, phù hợp với preflight lịch sử. Android native không chịu CORS trình duyệt. Với smoke Web, xác nhận đúng origin Local được phép và kiểm preflight cho Authorization. Nếu sau này host Web công khai, xác nhận origin và allowlist trước khi phát hành. |
| Web, Android, tích hợp | Web chỉ chạy Local, chưa có hosting riêng. Chưa phát hành APK chính thức, Android chủ yếu chạy emulator. Owner xác nhận không có integration ngoài repo dùng Supabase Direct API và không có client ngoài repo gọi route AI legacy. |

Dữ liệu vận hành ở bảng trên do Owner quan sát. Kiểm tra trong task gồm Git/GitHub, source và test synthetic. [Package scripts](../backend/package.json) · [Prisma service](../backend/src/prisma/prisma.service.ts) · [CORS](../backend/src/config/cors.ts)

## Route AI legacy

- **Gỡ trong candidate.** Các caller trong repo là Business E2E, HTTP tests và adapter Flutter `NestJsAiDataSource` không còn wiring. Owner đã xác nhận không có caller ngoài repo. Gỡ route, service ghi riêng, DTO và adapter cũ. Các phiếu cũ vẫn do Orders quản lý. Luồng Flutter đang dùng parse-intent, preview để người dùng xác nhận, rồi lưu qua `POST /api/v1/orders/draft` với `requestId`.
- **Kiểm thử.** HTTP trả 404 cho route đã gỡ với token STAFF hợp lệ. Chuyển các assertion JWT, role outage, chống trường actor/trạng thái do client chèn và ràng buộc verified actor sang route Orders. Business E2E dùng preview synthetic đã duyệt, xác nhận replay chỉ lưu một phiếu, lưu nháp chưa đổi tồn, rồi duyệt và hoàn tất qua Orders. Kiểm tại máy **PASS** 34 Nest unit, 19 Nest HTTP, 3 Flutter, build Nest, lint file đổi và cú pháp runner. Bản Live `f673d03` còn route legacy theo source; route được gỡ ở Live khi triển khai candidate. [Backend CI](https://github.com/nhon2511/InventoryAssistant/actions/runs/47376578278) · [Business Database Integration](https://github.com/nhon2511/InventoryAssistant/actions/runs/47376578211) · [Flutter CI](https://github.com/nhon2511/InventoryAssistant/actions/runs/47376578259)

## Merge và quy trình Owner

- Đã rà toàn bộ workflow trong candidate và base. `Backend CI` build/test, `Business Database Integration` chỉ dựng Supabase trong runner cho dữ liệu synthetic và chạy SQL Local, `Flutter CI` analyze/test/build Web mẫu. Không có job phát hành Web, gọi Render, hoặc chạy migration production. Owner xác nhận Render Auto-Deploy Off. Supabase Preview SKIPPED theo 06I1 vì nhánh Git chưa liên kết Supabase Branch. [GitHub checks](https://github.com/nhon2511/InventoryAssistant/pull/25/checks) · [Render deploys](https://render.com/docs/deploys)
- Owner mở PR #25, đối chiếu HEAD với commit chốt TASK-06I3, base `f673d03`, checks và mergeability. Nếu head/base dịch chuyển, rà delta và checks tương ứng. Xác nhận Render vẫn Off và không có hook deploy riêng nếu Owner có cấu hình. Sau review, Owner chuyển PR khỏi Draft và merge theo quy trình repo. Ghi SHA thực trên `main` và đối chiếu Render vẫn Live ở `f673d03` sau merge. SHA trên main là đầu vào cho lần phê duyệt backend deploy riêng.

## Cutover tối thiểu và ưu tiên P0

1. Sau khi được duyệt, deploy đúng SHA backend và xác minh Live SHA, health/readiness, role ADMIN/MANAGER/STAFF và scope phiếu qua Nest theo bộ smoke được phép. Xử lý sai Auth hoặc quyền Prisma trước khi mở nhóm thử nghiệm.
2. Dùng client Local/emulator cho nhóm thử nghiệm đã biết. Owner xác nhận họ đã ngừng bản cũ hoặc đã cập nhật, chốt phiên bản và Auth/API targets. Khi được phép thử với backend đã triển khai, xác nhận login, refresh/logout, self-profile và luồng đọc phiếu qua Nest. Thử lưu/duyệt bằng dữ liệu synthetic trên Local. Có thể giữ frontend trong phạm vi Local/emulator; việc có host Web hoặc phát hành APK công khai không phải điều kiện để siết P0. Khi cần ngừng thử nghiệm, dừng các client thử nghiệm cũ và giữ artifact Nest đã xác minh tương thích với backend. [06H1](TASK-06H1-PRODUCTION-CLIENT-HTTPS-READINESS.md)
3. Chuẩn bị preflight và hồ sơ SQL004 song song với merge/smoke. Kiểm catalog mới và quyền hiệu lực của role Prisma và JWT role trên đúng project. Rà cả các policy song song, bảng phiếu và dòng, helper/owner/ACL, registry, RPC, view và Realtime liên quan. Chốt operator, cửa sổ, backup mới, hash SQL, managed recovery/PITR và RTO/RPO. Hash đã kiểm tại I2 là `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`. Dùng lại bằng chứng rehearsal, trình Owner duyệt thay đổi DB riêng.
4. Chỉ đóng P0 sau khi có catalog sau apply và đối chứng đọc đủ cho STAFF phiếu/dòng của mình và ngoài quyền, ADMIN/MANAGER đúng scope, Auth/self-profile và Nest hoạt động. Nếu rollout trì hoãn, có thể trình Owner lựa chọn cô lập đọc phiếu và dòng tại lớp Supabase trong cửa sổ riêng. Phương án đó cần review tác động và baseline SQL004 mới. [06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md) · [Runbook SQL004](PRODUCTION-RLS-004-ROLLOUT.md)

## Điều kiện còn thiếu và rollback

- **Prisma/target.** Khớp project ID và readiness là đủ để xác nhận tiến triển về target, còn lại xác minh qua operator metadata của `DATABASE_URL`/`DIRECT_URL` và xác nhận role thực của Prisma, membership, quyền hiệu lực với schema/bảng/sequence/function, owner và FORCE RLS. So sánh trước/sau SQL004, để Nest không phụ thuộc các grants sẽ bị thu hồi. Kiểm JWT issuer/JWKS, audience và DB role với ba role của bộ test đã duyệt. Chỉ ghi metadata và trạng thái đã lọc.
- **Backend rollback sau đổi mật khẩu.** Ưu tiên chốt `f673d03` đang healthy làm bản quay lui, hai deploy cũ là ứng viên dự phòng. Owner xác nhận deploy ID, artifact hoặc khả năng build lại, và cấu hình hiện hành còn tương thích. Render Dashboard Rollback có thể dùng lại biến môi trường của deploy đích. Với deploy trước đổi mật khẩu, cần xác minh credential hiện hành tại Render. Nếu snapshot cũ không còn hợp lệ, phương án trong cửa sổ được duyệt là deploy lại SHA cũ bằng cấu hình hiện hành đã kiểm. Kiểm health/readiness, Auth, scope và cặp client/backend. Các bản cũ có thể đưa route legacy trở lại; nếu đã áp SQL004, giữ ACL đã siết và kiểm lại quyền backend. [Render rollback](https://render.com/docs/rollbacks)
- **Client và database rollback.** Với pilot Local/emulator, dừng pilot hoặc quay về bản Nest đã kiểm tương thích. Nếu Auth/DB sai scope sau SQL004, dừng mở traffic thử nghiệm và ưu tiên forward-fix quyền hẹp đã duyệt. Nếu lỗi trước COMMIT, xác minh rollback bằng kết nối mới. Khi trạng thái COMMIT chưa rõ, xác minh catalog trước mọi retry. Giữ cách ly phiếu/dòng và dùng kế hoạch managed recovery đã duyệt nếu cần phục hồi toàn hệ thống. [06I2](TASK-06I2-SECURITY-PRODUCTION-RELEASE-GATE.md)
- **Dependency.** Lockfile giữ nguyên evidence audit của I2. Ba mục high production cùng advisory `deepmerge-ts`. Build Render dùng `--include=dev`, nên cần kiểm runtime tree thực tế và phạm vi CLI `tmp` trong artifact. Owner quyết định xử lý hoặc chấp thuận có phạm vi trước deploy theo gate I2. [06G2](TASK-06G2-SECURITY-DEPENDENCIES-HARDENING.md)

## Kết luận theo bước

| Bước | Quyết định và điều kiện |
| --- | --- |
| Merge PR #25 | **GO kỹ thuật cho merge riêng** khi HEAD cuối đạt các checks và GitHub báo không xung đột. Auto-Deploy Off do Owner xác nhận; repo không có workflow deploy. Owner quyết định và thực hiện theo các bước trên. |
| Backend deployment | **NO-GO hiện tại.** Lệnh build/start đã rõ, schema hiện có tương thích theo I2. Còn xác nhận quyền Prisma thực, rollback dùng cấu hình sau rotation, xử lý hoặc chấp thuận advisory và duyệt deploy riêng. |
| Frontend cutover | **NO-GO cho pilot trỏ Live** đến khi candidate backend qua smoke và client nội bộ/target/Auth được chốt. Client/fixture Local tiếp tục dùng cho nghiệm thu. Không còn phụ thuộc Web hosting, APK công khai hoặc integration ngoài repo. |
| SQL004 production | **NO-GO hiện tại.** Sau smoke và cutover tối thiểu, cần catalog/ACL mới, backup/recovery và approval SQL riêng. |
| Production release | **NO-GO** đến khi đối chứng đúng target đóng P0 và Owner nghiệm thu phạm vi phát hành. |

Dừng tại TASK-06I3. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
