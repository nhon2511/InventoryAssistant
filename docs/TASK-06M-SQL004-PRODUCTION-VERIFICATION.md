# TASK-06L2 và TASK-06M — Xác minh SQL004 production

05/12/2026 GMT+7. **TASK-06L2 PASS. TASK-06M PASS trong phạm vi đã kiểm. P0 Direct API đóng trong phạm vi production đã kiểm.** Pilot giữ đóng. [Runbook](TASK-06L2-SQL004-PRODUCTION-RUNBOOK.md)

## TASK-06L2 — Apply đã phê duyệt

- Owner duyệt riêng đúng Supabase Production target và SHA-256 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`, chấp nhận giới hạn Free Plan. Cutoff apply **16:49:25**, cutoff recovery **17:09:25** nếu smoke thiết yếu chưa đạt.
- Đối chiếu lại hash file và hai hash backup trước apply. Backup bắt đầu **16:34:43.9598719**, còn trong mốc 30 phút tại apply. Guard cùng kết nối trả `pre_sql004_ok=1`. Owner xác nhận `COMMIT` thành công, `psql` exit 0 và không có lỗi SQL. Marker local của psql exit 0 lúc **16:45:51 GMT+7**, trước cutoff. Chỉ một lần apply.
- Hai catalog snapshot hậu apply chạy riêng trong transaction `READ ONLY`. Đối chiếu với catalog trước apply. `current_user=session_user=postgres` trên đúng target. Các artifact backup/catalog giữ private. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)

## TASK-06M — Catalog và kiểm chứng HTTP chỉ đọc

| Phạm vi | Kết quả |
| --- | --- |
| Policies, RLS và helper | **PASS** đủ bảy policy mới với predicates đúng phạm vi, sáu policy cũ biến mất. Sáu bảng giữ owner và RLS. Helper `wms_is_inventory_manager()` khớp definition, owner `postgres`, SECURITY DEFINER, `search_path=''` và ACL. |
| Quyền hiệu lực | **PASS** 12 dòng `anon`/`authenticated`. `anon` không có quyền mức bảng/cột trên sáu bảng. `authenticated` có SELECT và chỉ UPDATE `profiles.full_name`/`profiles.phone_number` dưới self-profile RLS. Không còn INSERT, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN, UPDATE cấp bảng hoặc grant option. Prisma owner giữ quyền. |
| RPC legacy | **PASS** `confirm_outbound_order(uuid)` còn tồn tại, giữ definition và chỉ owner có EXECUTE. Effective EXECUTE false với `anon`, `authenticated`, `service_role`. Kiểm bằng catalog. |
| Realtime và GraphQL | **PASS** publication, views, triggers, membership và default ACL so với baseline không đổi. GraphQL extension vắng và entrypoint khớp stub chuẩn theo catalog. GraphQL runtime **NOT TESTED**. |
| STAFF Direct API | **PASS** exact-ID GET phiếu/dòng own đều `200` và có đúng hàng. Exact-ID GET phiếu/dòng MANAGER đều `200` với mảng rỗng. |
| ADMIN và MANAGER Direct API | **PASS** cả hai role thấy đúng phiếu/dòng của cả hai đối chứng đã duyệt, đều `200`. Cùng chính các đối chứng dùng cho kết quả rỗng của STAFF. |
| Nest/Auth/self-profile | **PASS** Auth và trusted role của ADMIN/MANAGER/STAFF. Health `200/ok`, readiness `200/ready`, database connected. Nest own `200`, STAFF đọc other `404`. STAFF self-profile, sản phẩm, vị trí và tồn kho synthetic qua các route đã duyệt đạt. |
| Phiếu, stock/reservation và ledger | **PASS** cả hai phiếu vẫn `PENDING`, đúng hai owner, mỗi phiếu một dòng với số lượng 1/0. Tồn của cặp sản phẩm/vị trí synthetic và quantity reserved khớp baseline 06J2. Số mục ledger theo sản phẩm khớp baseline, không có mục mới sau mốc 06J2. Mỗi đối chứng có 0 mục ledger. Chỉ so sánh phạm vi test đã duyệt. |

**P0:** đối chứng dương với ADMIN/MANAGER và own STAFF xác nhận dữ liệu hiện hữu. STAFF không thấy phiếu lẫn dòng của MANAGER qua Supabase Direct REST API. Các quyền ghi client và EXECUTE legacy đã được khóa ở catalog. Không gọi RPC hoặc thử ghi để kiểm. [SQL004 đã review](../backend/sql/test-environment/004_direct_api_hardening.review.sql)

## Artifact client 06K

- **Web Local PASS** trên archive khớp SHA-256 06K, trình duyệt headless và origin loopback. CORS, login thật, role STAFF, self-profile đúng identity, danh mục/tồn/phiếu own qua Nest đạt. Không thấy request Direct API phiếu/dòng, legacy hoặc business write trong trace smoke. Web refresh/logout riêng tái sử dụng bằng chứng 06K.
- **Android PASS** trên phiên cô lập của AVD `medium_phone`, APK test-signed khớp SHA-256 06K. Cài và khởi động đạt, đăng nhập và cold launch khôi phục phiên STAFF. UI đọc được sản phẩm/tồn synthetic, danh sách nhập lọc ra đúng một phiếu STAFF và self-profile hiện đúng role. Hai lần dừng do bộ chọn màn hình cũ, tiếp tục từ màn đang mở và kiểm đạt. Crash buffer cô lập không có mục của app trong mẫu đã kiểm. Phiên tạm đã đóng. Native HTTP trace, thiết bị vật lý và refresh Android riêng **NOT TESTED** trong 06M. [Baseline artifact](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

GraphQL runtime, replay archive mới và RTO phục hồi toàn bộ **NOT TESTED**. Security smoke thiết yếu đạt trước cutoff nên không kích hoạt recovery. Hai phiếu đối chứng vẫn giữ nguyên và pilot đóng. Cleanup, rollback và restore cần quyết định riêng của Owner.
