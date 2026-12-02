# RELEASE-HARDENING-03 — TASK-01: Compatibility review

Ngày 02/12/2026, Asia/Saigon. Review trên worktree validation riêng; không merge/deploy.

## Repository và phạm vi review

PR #24 của branch production-validation-02 đã MERGED ngày 01/12/2026;
không có PR đang mở cho các commit mới. Không coi CI của PR đã merge là CI
của release hiện tại. origin/main đã fetch, tại f673d03. `git merge-tree
--write-tree HEAD origin/main` exit 0: không có merge conflict ở lần kiểm tra.
Workspace gốc không được checkout, stash, clean hoặc stage.

19 commit được yêu cầu là `04fe4cb..694f95f`, không gồm commit proposal 04fe4cb.
Đã đối chiếu diff, tests và cấu hình của từng nhóm dưới đây:

| Commit | Nội dung / kết luận compatibility |
|---|---|
| 2a8e85c | Local Auth chỉ khi bật explicit local environment; cloud vẫn fail closed. |
| 535e6ca | Lifecycle/bootstrap/seed test riêng; không được dùng bootstrap 001–003 cho production. |
| ade372e | Business runner đọc/ghi local, có target guard; không đổi runtime contract. |
| 854aff4 | SQL004 chỉ là review artifact; không tự chạy trên startup/deploy. |
| 9cdfb78 | RLS/JWT regression local cho ba role, không đổi production schema. |
| 1001c43 | Scoped undici override của Mau tooling; có regression TLS callback. |
| 5b44988 | Gemini read timeout/retry bounded; 503 giữ nguyên HTTP contract, thông báo an toàn hơn. Không retry create-draft. |
| 486db92 | Flutter giữ typed failures, action đăng nhập lại cho 401; repository/navigation cũ được giữ. |
| c5d18d9 | AI draft chuyển DRAFT → PENDING để được duyệt. Cần smoke AI draft/review trên backend mới. |
| a42d971 | Backend/Business CI local; không dùng production credentials. |
| ffb9e1d | Xác minh Auth gateway, network, labels và identity Docker; xung đột thì dừng. |
| 97d71bf | Playwright local workflows, không đổi production runtime. |
| b7dd703 | Chỉ lấy Gemini test key explicit; không fallback cloud/ambient key. |
| 61c6c63 | Server-only runtime model metadata, không key/prompt/token. |
| 09d96fe | CI artifact allowlist; cơ chế bỏ qua FEFO gap đã được loại bỏ trong release này. |
| 8ce8eaf | Tài liệu AI, không thay runtime. |
| e08dbd4 | Tài liệu advisory/reachability, không thay runtime. |
| f3f4065 | Runbook local start/reset/stop, không tự tác động remote. |
| 694f95f | Báo cáo bằng chứng và gap, không thay runtime. |

## Backend có phụ thuộc SQL004 không?

**Không có phụ thuộc bắt buộc.** Prisma schema không đổi so với origin/main.
Backend dùng database connection của owner: catalog production read-only xác nhận
owner trên các bảng ứng dụng và `FORCE ROW LEVEL SECURITY=false`. SQL004 thay
grants/policies của anon/authenticated và legacy RPC; không đổi bảng/cột/enum,
trigger hoặc quyền owner. Backend dùng Prisma transaction, không gọi
`wms_is_inventory_manager()` hay legacy `confirm_outbound_order` RPC.
Điều kiện này phải được xác minh lại nếu deployment đổi sang database role khác.

FEFO mới cũng không cần SQL/schema migration: materialize LOT thành order items
hiện có, fingerprint trong idempotency_keys hiện có. Khóa product/location và
row locks giữ cùng contract với stock movements. Review mới từ chối LOT hết hạn,
kể cả luồng manual; đây là thay đổi nghiệp vụ chủ đích cần thông báo người dùng.

## Tương thích frontend và thứ tự rollout đề xuất

1. Owner duyệt release backend riêng. Deploy backend trước: DTO cũ/manual vẫn
   hợp lệ; FEFO là allocationMode tùy chọn. Frontend FEFO gọi backend cũ có thể
   nhận 400 vì field mới; không phát hành frontend trước backend.
2. Smoke JWT/role, CRUD qua Nest, draft/review/confirm trên môi trường được phép;
   production chỉ read-only cho tới khi có quyền ghi smoke riêng.
3. Owner duyệt frontend riêng, build với HTTPS Nest URL đúng. Xác minh clients
   dùng Nest cho business DML; kiểm kê/cutover hoặc ngừng bản Mobile/Web cũ ghi
   trực tiếp Supabase. Không thể chứng minh mọi client ngoài repo đã cutover từ
   source code; cần xác nhận vận hành của Owner.
4. Duyệt SQL004 theo runbook production riêng. Backup mới, kiểm drift và recovery,
   maintenance/cutover nếu còn clients cũ. Chỉ sau phê duyệt mới áp dụng SQL.
5. Post-migration: Auth/login/profile được phép; scoped Direct API reads;
   Direct DML/RPC bị chặn; Nest hoạt động. Không tự chạy production write smoke.

SQL004 không nên chờ vô thời hạn: bypass cross-owner read đã được xác nhận.
Nếu Owner chọn SQL trước frontend vì ưu tiên bảo mật, phải chấp nhận cửa sổ
maintenance/bản client cũ lỗi ghi; không coi đó là rollout tương thích tự động.
Rollback backend chỉ về bản còn dùng Nest writes và hỗ trợ PENDING; không rollback
về client cần Direct API DML sau khi SQL004 đã thu hồi quyền.

## Acceptance và giới hạn

Review đủ 19 commit, không conflict với main đã fetch, xác định backend/schema
dependencies và thứ tự rollout: đạt cho preparation. Đây không phải approval
merge/deploy. CI thực tế và residual risks được ghi riêng trong RELEASE-HARDENING-03.
