# TASK-06G1 — Direct API Security Readiness

03/12/2026 (Asia/Saigon). Baseline kiểm tra `8d315fb2ca37cb6dfce688bc3a5a60fc450da487`,
khớp origin khi bắt đầu. Phạm vi là A01 trong TASK-06A.

## Bằng chứng và quyết định

Catalog production ghi ngày 02/12 có policy authenticated rộng trên cả phiếu
và dòng phiếu. Tài khoản STAFF có role đã được Nest xác nhận và Direct API đã
trả về ít nhất một phiếu ngoài phạm vi sở hữu. Smoke sau đó ghi 28/29, thất bại
ở kiểm tra này. Bằng chứng thu thập khi đó là kết quả đọc phiếu. Phạm vi thực tế
của dòng phiếu cần được xác minh riêng sau khi khắc phục. TASK-06G1 dùng lại
báo cáo đã lưu, không gọi production hoặc đọc backup chứa dữ liệu thật.
[Production RLS review](PRODUCTION-RLS-004-ROLLOUT.md) · [Security finalization](SECURITY-FINALIZATION-04.md)

P0 vẫn mở và rollout production **NO-GO**. Nest đã lọc danh sách theo chủ sở
hữu và trả 404 cho chi tiết ngoài phạm vi STAFF. Route Flutter chính đã dùng
Nest, nhưng Direct API thực thi quyền ở PostgreSQL. Biên kiểm soát cần sửa là
grants/RLS tại database. Không tìm thấy lỗi trong đường đọc Nest/Flutter đang
được route cần vá để xử lý P0.
[`orders.controller.ts`](../backend/src/orders/orders.controller.ts) ·
[`orders.service.ts`](../backend/src/orders/orders.service.ts) ·
[`order_workspace_providers.dart`](../lib/core/di/order_workspace_providers.dart)

## SQL004 và phạm vi bằng chứng Local

- Hash bytes của [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql)
  khớp bản Local và rollout đã ghi:
  `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
  Transaction siết quyền client trên sáu bảng, giữ self-profile đọc và cập nhật
  hai trường cho phép, giữ catalog/stock đọc, thu hồi legacy RPC. STAFF thấy
  phiếu của mình, dòng phiếu kế thừa phạm vi phiếu cha. ADMIN/MANAGER dựa vào
  registry role DB qua helper SECURITY DEFINER với search path rỗng. SQL004
  phụ thuộc RLS hiện có trên cả hai bảng phiếu.
- Kiểm tra effective privileges, RLS enabled và mọi policy đồng thời trên cả
  hai bảng. Cần xác nhận quyền owner/role của helper đối với registry,
  EXECUTE thực tế qua PUBLIC và role membership, cùng quyền của kết nối Prisma.
  Rà surface đọc phiếu khác được công bố qua view, RPC hoặc Realtime nếu
  catalog có. Schema drift, ACL ngoài dự kiến hoặc dependency chưa kiểm đều
  yêu cầu review lại trước apply.
- [RLS/JWT Local 31/31](validation/business-e2e-01-rls.json) hỗ trợ kết luận về
  STAFF parent scope, các chặn DML/RPC được test, cập nhật profile cá nhân và
  JWT/role. Ca ADMIN có phiếu khác chủ. Ca MANAGER lịch sử chọn phiếu cùng chủ
  dù nhãn ghi khác chủ. Artifact lịch sử không có assertion Direct API dòng
  phiếu hoặc positive control cho phiếu chính STAFF.
- TASK-06G1 sửa [runner Local](../scripts/test-environment/rls-e2e.mjs) để
  kiểm phiếu và dòng phiếu có thật trong dữ liệu synthetic. ADMIN/MANAGER kiểm
  đọc khác chủ, STAFF kiểm cả phiếu mình và phiếu ngoài phạm vi. Thiếu fixture
  khiến suite dừng. Chế độ `--orders-only` tách các kiểm tra đọc khỏi các ca
  ghi của suite đầy đủ và xuất artifact riêng. Kết quả Local **8/8** ở commit
  `2d586f1`. [Chi tiết kiểm tra](PROJECT-COMPLETION-CHECKPOINT.md)
- [Restore rehearsal](RESTORE-REHEARSAL-04.md) đã phục hồi public/auth,
  đối chiếu 40/40 tập dữ liệu và giữ 7 trigger. Tái sử dụng bằng chứng này,
  giữ sandbox cũ ở trạng thái đã dừng. Mapping owner/ACL và backup/PITR toàn
  nền tảng còn ngoài phạm vi rehearsal. Bản backup mới sát cửa sổ apply và
  phương án recovery quyền vẫn là điều kiện riêng.

## Client Direct API và tác động cutover

| Nhóm | Quan sát từ repo | Việc còn cần xác nhận |
|---|---|---|
| Flutter Web/Android candidate | Router và provider dùng chung Nest cho đọc và ghi phiếu. Auth, session và đọc self-profile vẫn dùng Supabase. | Kiểm artifact thực qua HTTPS, login/refresh/logout, self-profile, role đúng, phiếu đúng phạm vi. |
| Flutter inbound/outbound legacy | Các datasource cũ còn SELECT phiếu/dòng phiếu. Ghi trực tiếp bị chặn trong source hiện tại. Route chính dùng màn chung theo Nest. | Xác định bản Web đang host, cache/tab cũ, APK thực tế. Client phụ thuộc đọc ngoài phạm vi có thể mất dữ liệu hiển thị đúng theo chính sách mới. |
| Catalog, báo cáo và Edge legacy | Còn adapter đọc catalog/stock/report và Edge implementation cũ. Catalog/stock vẫn được đọc theo policy sau SQL004. Chưa có dữ liệu về consumer ngoài repo. | Xác nhận integration, script, Edge đã deploy, Realtime/view liên quan phiếu nếu có và consumer direct DML/RPC. Có chủ sở hữu cho từng bản/consumer trước cutover. |

[Router](../lib/app/router/app_router.dart) ·
[Auth datasource](../lib/features/auth/data/datasources/auth_remote_datasource.dart) ·
[Inbound datasource](../lib/features/inbound/data/datasources/inbound_remote_datasource.dart) ·
[Outbound datasource](../lib/features/outbound/data/datasources/outbound_remote_datasource.dart) ·
[Client cutover](CLIENT-CUTOVER-04.md)

## Điều kiện trước từng bước

| Bước | Điều kiện để Owner quyết định GO | Điều kiện qua bước |
|---|---|---|
| Backend deployment | Chốt SHA được review và CI phù hợp. Xác minh target/Auth cùng project, cấu hình CORS cho artifact dự kiến, Prisma dùng đúng role DB. Xác nhận build/start command không chạy migration/DB push. Chuẩn bị rollback về SHA backend tương thích. | Ghi SHA Live thực. Health và role Auth đạt, kiểm scope Nest cho STAFF và role có quyền. Candidate vận hành trên schema hiện có trước SQL004. |
| Frontend cutover | Backend Live đã qua kiểm tra. Xác định exact Web bundle/Android artifact, HTTPS origin, phiên bản client, cache/tab cũ và mọi integration phụ thuộc. Chứng minh Auth/self-profile và Nest workflow trên cấu hình được duyệt. | Từng client cũ đã cập nhật, ngừng sử dụng hoặc thuộc maintenance được Owner chấp nhận. Artifact rollback đã dùng Nest và tương thích sau SQL004. Cutover hoàn tất vẫn chưa đóng P0. |
| SQL004 | Owner duyệt target, operator, cửa sổ, hash SQL, tác động, recovery. Có backup mới và retention, xác nhận tùy chọn managed recovery. Kiểm drift chỉ đọc về policy, grants, RLS, helper, role registry, triggers và Prisma role trên đúng target. Tái sử dụng kết quả rehearsal. | Operator được duyệt áp dụng đúng bản trong thay đổi riêng. Timeout/drift hoặc trạng thái commit không rõ thì dừng và xác minh catalog. Giữ nguyên kiểm soát bảo mật trong phương án khôi phục. |
| Xác minh sau SQL004 | Có catalog trước/sau, SHA backend/client và mẫu đối chứng đã được phép. Chỉ ghi trạng thái, không lưu nội dung phiếu. | STAFF đọc được phiếu/dòng của mình, phiếu và dòng ngoài phạm vi bị lọc; ADMIN/MANAGER đọc được theo role. Catalog xác nhận RLS/grants đúng, Auth/self-profile và Nest vẫn hoạt động. Smoke 29/29 là tín hiệu bổ sung. Mảng rỗng thiếu đối chứng hoặc thiếu kiểm tra dòng phiếu là chưa đủ để đóng P0. |

[Runbook rollout gốc](PRODUCTION-ROLLOUT-04.md) · [Runbook client](CLIENT-CUTOVER-04.md)

## Cô lập tạm thời

- Nếu cần giảm phơi nhiễm trước cutover, ưu tiên trình Owner phương án cô lập
  tại Supabase dành riêng cho dữ liệu phiếu và dòng phiếu, với thời hạn và mức
  gián đoạn đã chấp nhận. Siết phạm vi SELECT bảo toàn trải nghiệm hơn chặn
  đọc toàn bộ, nhưng vẫn cần kiểm cả hai bảng, quyền backend, client cũ và
  các đường đọc được công bố. Nếu xây delta riêng, cần backup/SQL/impact/
  recovery, regression synthetic và kế hoạch hợp nhất với SQL004 vì điều kiện
  DROP POLICY hiện tại phụ thuộc baseline chính xác.
- Có thể cân nhắc maintenance mạnh hơn tại lớp Supabase nếu không thể bảo đảm
  scope an toàn kịp thời. Tắt Data API toàn project có thể làm hỏng self-profile
  trong flow đăng nhập, catalog và integrations. Việc này cần quyết định Owner
  sau khi rà tác động và khả năng rollback. Chặn UI/CORS ở Flutter hoặc Nest
  không kiểm soát được endpoint Supabase đang phục vụ JWT hợp lệ. Thu hồi
  refresh session cũng không bảo đảm access token đã cấp hết hiệu lực ngay.
- TASK-06G1 không kích hoạt biện pháp cô lập. Nếu quyền sai sau COMMIT, ưu tiên
  maintenance và sửa quyền hẹp có review. Tránh khôi phục các policy rộng từng
  gây mất cô lập. Trước COMMIT, xác minh rollback và catalog từ kết nối mới.

## Micro-task còn lại để đóng P0

1. **Chốt inventory client thực và rollback** — Owner/operator xác nhận Web host,
   tab/cache, APK và integrations. Ghi bản đã cập nhật và cách xử lý client cũ.
2. **Chốt backend SHA và smoke sau deploy** — chuẩn bị/duyệt riêng rồi xác nhận
   Nest role và ownership trên SHA Live thực.
3. **Cutover client** — nghiệm thu artifact HTTPS và chuyển các consumer còn
   phụ thuộc đường phiếu cũ. Ghi bằng chứng Auth và scope của bản đang dùng.
4. **Preflight và approval SQL004** — kiểm catalog/ACL chỉ đọc, backup mới,
   hash/target, ảnh hưởng và phương án recovery. Nếu dùng cô lập tạm, đối chiếu
   lại baseline và trình SQL cập nhật trước khi apply.
5. **Thực thi SQL004** — operator được duyệt áp dụng đúng file, ghi SHA,
   target và kết quả transaction. Dừng khi drift hoặc trạng thái chưa rõ.
6. **Xác minh sau apply và quyết định đóng P0** — đối chiếu catalog và scope
   đọc với đối chứng cho cả phiếu lẫn dòng. Ghi trạng thái P0 theo bằng chứng
   chỉ đọc.
