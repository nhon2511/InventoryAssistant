# TASK-06N — Rà soát tích hợp worktree phát triển

Ngày 06/12/2026. Bắt đầu từ checkpoint `11c8895`, nơi đã ghi Cleanup Production **PASS**. Nhánh tích hợp `codex/final-integration-06n` dùng `main` đã duyệt `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Remote `main` được đối chiếu khi bắt đầu. Common ancestor `a18641d2e05a6e0ec7d856e2afb6720c8be8f08a` cũng là HEAD project gốc. Bản local để so sánh lấy từ snapshot private đã đối chiếu bằng hash của lượt thử trước.

## 24 xung đột ba phía

**23 xử lý xong, 1 chờ quyết định.** Đã đọc `ancestor → local`, `ancestor → main` và đối chiếu trực tiếp `local ↔ main`. Với nhóm add/add, ancestor chưa có file. Các dòng “Main” đã đối chiếu đủ để chọn bản đang chạy. Bản local vẫn nằm trong snapshot private. Git index của nhánh tích hợp không có unmerged entry.

### Add/add — 13 file

| File | Khác biệt và quyết định |
| --- | --- |
| `backend/sql/task_db_04e/canonical_chain_g316/20261128100000_baseline_public_app.sql` | 577 dòng, nội dung SQL khớp sau khi bỏ khoảng trắng cuối dòng. **Main**. |
| `backend/sql/task_db_04e/canonical_chain_g316/README.md` | Local mô tả G3.16 là ứng viên. Main cập nhật đường dẫn CLI, lý do giữ tương thích RPC, vị trí draft G3.14 và bootstrap vai trò. **Main**, khớp cách đóng gói hiện hành. |
| `backend/sql/task_db_04e/canonical_chain_g37/20261128100000_baseline_public_app.sql` | 577 dòng, nội dung SQL khớp sau khi bỏ khoảng trắng cuối dòng. **Main** trong chuỗi lịch sử. |
| `backend/src/ai-assistant/ai-assistant.controller.ts` | Local có route tạo nháp cũ. Main giữ parse-intent/query-stock và luồng tạo phiếu qua Orders. **Main**, giữ quyết định TASK-06I3. |
| `backend/src/ai-assistant/ai-assistant.service.ts` | Giữ khả năng phân tích và tra cứu trên **main**, gồm LOT/HSD, kiểm response, ngân sách timeout/retry và logging correlation. Local có đường ghi Prisma riêng cho route cũ. Luồng tạo nháp hiện dùng Orders với idempotency. |
| `backend/src/auth/database-backed-principal.provider.spec.ts` | Cả hai kiểm role thay đổi giữa các request và lỗi registry. **Main** còn kiểm response lỗi chuẩn hóa và giữ nguyên trường principal đã xác thực. |
| `backend/src/auth/database-backed-principal.provider.ts` | **Main** tra registry cho mỗi request, giữ STAFF fallback khi chưa có gán role và chặn request khi registry lỗi hoặc role không hợp lệ, với lớp lỗi dịch vụ rõ ràng. |
| `backend/src/auth/role-provisioning.service.ts` | **Main** giữ provisioning và validation nguồn Auth. HTTP phục vụ Local Auth chỉ khi qua điều kiện opt-in; HTTPS production giữ nguyên. |
| `docs/audits/TASK-DB-04E_PHASE3_1_REMEDIATION_PLAN.md` | **Main** giữ phân tích gốc và phụ lục PR #21 về thứ tự G3.16 đã rehearsal; bản local thiếu phụ lục này. |
| `docs/KE_HOACH_KIEN_TRUC_TYPESCRIPT_BACKEND_SMART_WMS.md` | Hai bản 517 dòng, chỉ khác khoảng trắng cuối dòng. **Main** giữ tài liệu lịch sử. |
| `supabase/candidate_archive/task_db_04e/README.md` | Local gọi G3.7 là chuỗi đang dùng. **Main** ghi đúng G3.16 và vai trò lưu vết của hai ứng viên G3.7 đã archive. |
| `supabase/migrations/20261128100000_baseline_public_app.sql` | 577 dòng, nội dung SQL khớp sau khi bỏ khoảng trắng cuối dòng. **Main** giữ byte của migration. |
| `supabase/migrations/20261128102000_cp5_state_constraints.sql` | **Chờ Owner**. Local thêm thân hàm fail-closed cho `confirm_outbound_order(uuid)`, trả `0A000` khi được gọi. Main giữ constraints và trình tự tương thích G3.16. Quyền gọi của client trong Production hiện đã thu hồi theo 06M. Worktree giữ nguyên migration main trong lúc chờ. |

### Content conflict — 11 file

| File | Khác biệt và quyết định |
| --- | --- |
| `backend/package-lock.json` | Root production dependencies của hai bản khớp. Local có Jest, ts-jest và @types/jest từ bước chuyển test runner. **Main** dùng Vitest và lockfile khớp manifest; npm CI, build và unit test đều đạt. |
| `backend/src/auth/auth.module.spec.ts` | Cả hai đưa trusted-role provider vào đường xác thực. **Main** giữ coverage cho override Local Auth có điều kiện. |
| `backend/src/auth/auth.module.ts` | **Main** giữ provider dựa DB và nhánh Local Auth opt-in, production tiếp tục dùng Supabase. |
| `backend/src/inventory-contract/order-confirmation.service.spec.ts` | **Main** giữ fixture và assertions xác nhận phiếu của local. Thêm ca LOT hết hạn, đối chiếu status, tồn và ledger sau rollback. |
| `backend/src/inventory-contract/order-confirmation.service.ts` | **Main** giữ transaction, reservation, idempotency và audit của local. Kiểm thêm hạn LOT trước khi xác nhận xuất kho. |
| `backend/src/orders/orders.service.spec.ts` | **Main** giữ coverage PENDING/review, owner và cancel. Thêm ca replay qua va chạm unique khi tạo phiếu. |
| `backend/src/orders/orders.service.ts` | **Main** giữ review/cancel, reservation và kiểm quyền. Bổ sung FEFO, khóa dòng theo transaction và xử lý request tạo phiếu được gửi lại. |
| `lib/core/constants/app_constants.dart` | Giữ **main**. `AppConstants.nestJsBaseUrl` là hằng tương thích cũ. Cấu hình endpoint của client nằm ở `NestApiClient`; ý định kiểm tra build variable được chuyển sang test đúng điểm sử dụng. |
| `lib/features/orders/data/datasources/nest_order_datasource.dart` | **Main** giữ review/cancel và idempotency key, đồng thời hỗ trợ payload FEFO và trường nghiệp vụ hiện hành. |
| `lib/features/orders/data/repositories/nest_order_workflow_repository.dart` | **Main** giữ workflow và thông tin HTTP status qua boundary để UI phân loại lỗi. |
| `lib/features/orders/presentation/widgets/order_detail_screen.dart` | **Main** giữ luồng xác nhận/hủy và hiển thị chi tiết; giữ xử lý ngày theo giờ local và invalidate tồn kho theo sản phẩm sau thao tác. |

**Quyết định đề nghị Owner**. Với môi trường dựng mới, giữ cửa sổ tương thích G3.16 như main (đề xuất hiện tại), hoặc yêu cầu RPC từ chối ở thân hàm ngay cả khi principal còn EXECUTE. Phương án thứ hai cần một SQL mới được review riêng và kiểm compatibility caller nội bộ. Cả hai lựa chọn giữ nguyên lịch sử migration và phạm vi Production hiện tại. Quyết định này chỉ liên quan thay đổi hành vi bootstrap/RPC trong tương lai. Phát triển Flutter/Nest trên branch hiện tại có thể tiếp tục.

## Chín tài liệu audit ngày 29/11

Các điểm còn dùng được được đưa vào bảng dưới đây. Bản đầy đủ nằm trong snapshot private. Mốc thời gian giúp phân biệt bằng chứng lịch sử với TASK-06L2/06M đã hoàn tất trên Production. Theo hướng dự án, DB-04E vẫn **DEFERRED**.

| Tài liệu trong `docs/audits/` | Nội dung giữ cho bàn giao |
| --- | --- |
| `TASK-DB-04E_G1_A2_LOCAL_ADOPTION_REHEARSAL_20261129.md` | Rehearsal synthetic chứng minh cơ chế dừng trước marker khi có drift và CLI bỏ qua baseline đã đánh dấu. Cần đối chiếu catalog độc lập khi đánh giá adoption. |
| `TASK-DB-04E_G1_ADOPTION_REVIEW_20261129.md` | Phân biệt rehearsal A2 với bằng chứng A1 về catalog và migration history Production tại thời điểm review; decision record phải gắn đúng chuỗi đã duyệt. |
| `TASK-DB-04E_G2_CP5_INTEGRATION_REVIEW_20261129.md` | Lưu mốc 12/12 CP5/Auth PostgreSQL Local theo báo cáo G3.16, cùng phạm vi Prisma adapter Local và giới hạn của fixture/mock cũ. |
| `TASK-DB-04E_G3_AUTH_ROLE_REVIEW_20261129.md` | Giữ tiêu chí kiểm JWKS và role từ registry, signup STAFF bỏ qua metadata role client. Kết luận về một runtime role cần đúng môi trường. |
| `TASK-DB-04E_G4_BACKUP_ROLLBACK_REVIEW_20261129.md` | Giữ ranh giới phục hồi DB và cấu hình dịch vụ, role toàn cục, Edge, Storage. Báo cáo 06L1/06M mới hơn có evidence backup và các giới hạn recovery. |
| `TASK-DB-04E_G5_APP_ACL_RPC_REVIEW_20261129.md` | Giữ lưu ý effective grants bao gồm owner, membership và default ACL. Kiểm tra khoảng gián đoạn giữa các migration đã commit. Catalog hậu SQL004 là evidence cho phạm vi 06M. |
| `TASK-DB-04E_G6_EXTERNAL_CALLER_REVIEW_20261129.md` | Giữ cách kiểm caller và contract trước khi thu quyền. Xác nhận sau này của Owner tại 06I3/06L1 bao phủ integrations của release hiện tại. |
| `TASK-DB-04E_G7_MIGRATION_PACKAGING_REVIEW_20261129.md` | Giữ bài học về khoảng gián đoạn do chuỗi G3.7 cũ. Dùng manifest G3.16 và phụ lục PR #21 trên main để xác định đường dẫn CLI hiện hành. |
| `TASK-DB-04E_G8_OWNER_OPERATOR_SIGNOFF_REVIEW_20261129.md` | Approval phải gắn exact target, SHA, operator, thời gian, điểm dừng và postchecks. Approval SQL004 chỉ áp dụng lần thực thi đã ghi. |

## 10 file giữ riêng

Năm file private/config là `.env.example`, `backend/.env.example`, `backend/src/config/env.validation.spec.ts`, `backend/src/config/env.validation.ts`, `supabase/config.jsonc.bak`. Ba file legacy/SQL là `backend/src/ai-assistant/dto/create-draft.dto.ts`, `lib/features/ai_assistant/data/datasources/nestjs_ai_datasource.dart`, `supabase/migrations/20261128103000_cp5_authz_cutover.sql`. Một file generated là `lib/features/ai_assistant/presentation/controllers/ai_chat_controller.g.dart`. Một file test cũ là `test/core/constants/app_constants_test.dart`. Cả 10 phiên bản local được giữ trong bản sao private. Test thay thế sửa ở đường dẫn test hiện hành.

## Kiểm thử và bảo toàn project gốc

- Test cũ đọc hằng `AppConstants.nestJsBaseUrl` và fallback emulator HTTP. Khi truyền HTTPS build define, hằng legacy trên main vẫn là HTTP nên assertion cũ fail. Test thay thế khởi tạo `NestApiClient` theo mặc định, gửi GET qua mock transport và đối chiếu scheme/host/path cùng bearer synthetic. Bản thay đổi chỉ nằm trong test. Các ca release URL parser và 401 vẫn được kiểm.
- **PASS** `flutter analyze --no-pub`; **31/31** targeted network/orders; **230/230** full Flutter với `--dart-define=NEST_API_BASE_URL=https://warehouse.example.com/api/v1`. HTTPS ở đây là cấu hình synthetic của test. Mock không kết nối host.
- **PASS** `npm ci --no-audit --no-fund`, Prisma generate, backend build, **271/271** Vitest trên 43 file. Production smoke và SQL migration ở lượt này **NOT TESTED**. Dùng evidence đã ghi ở checkpoint nguồn.
- **PASS** phạm vi staged chỉ gồm test và Markdown, kiểm credential patterns và whitespace. Không stage generated, cấu hình, archive, artifact hay dữ liệu private.
- **PASS** 618 mục project gốc (613 Git và 5 mục bổ sung đã chọn), HEAD, index hash và porcelain Git status khớp snapshot trước. Giữ đủ 61 tracked modified và 77 untracked. Manifest SHA-256 `f985892a59331b4281d0c71afd77636ef18c553ccc84e2635554b003e347a528`. Bản sao private khớp **138/138**, gồm **10/10** held.

## Bàn giao workspace

**GO cho phát triển trên worktree tích hợp sau khi Owner chọn chuyển workspace.** Dùng thư mục `InventoryAssistant-integration-06N` làm root IDE và branch `codex/final-integration-06n` làm mốc bắt đầu. Thiết lập cấu hình phát triển Local ngoài Git từ example của nhánh, giữ project gốc và snapshot private để tra lại các quyết định. Mỗi thay đổi tiếp theo có thể tách từ branch này. Chưa chuyển workspace mặc định, đồng bộ project gốc hoặc đề nghị triển khai Production từ branch tích hợp.
