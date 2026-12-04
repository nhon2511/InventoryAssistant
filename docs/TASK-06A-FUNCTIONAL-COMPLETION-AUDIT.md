# TASK-06A — Functional Completion Audit

Kiểm kê ngày 03/12/2026 (Asia/Saigon) trên `codex/production-validation-02`,
HEAD `0e136f133a1d68e60ea0f4a00058777081c0fed1`, khớp remote tại thời điểm
bắt đầu. Đối chiếu route, Riverpod DI, datasource, Nest controller/service,
Prisma, SQL được theo dõi trong Git và các báo cáo trước. Trạng thái production
dưới đây dựa trên bằng chứng đã lưu. Không có probe live trong TASK-06A.

## Đối chiếu chức năng đã có

| Luồng | Kết nối từ UI | Bằng chứng đã có |
|---|---|---|
| Auth, profile và role | Supabase Auth và profile trong `lib/features/auth/data/datasources/auth_remote_datasource.dart`; Nest có current role và DB authority | Signup STAFF, đăng nhập/đăng xuất ba vai trò và refresh Local đã có bằng chứng. Android emulator chưa kiểm riêng UI JWT hết hạn. |
| Products, locations, stock | `lib/core/di/inventory_providers.dart` chọn Nest cho catalog và stock | QA05 Web bốn viewport và Android scenario catalog đã đạt trong phạm vi báo cáo. |
| Nhập, xuất, LOT, FEFO, reservation | `lib/features/orders/data/datasources/nest_order_datasource.dart` → `backend/src/orders/orders.controller.ts` → Prisma | Nhập nhiều LOT, duyệt, FEFO, LOT thủ công, hoàn tất, balance và ledger có bằng chứng UI/API/SQL Local. Các nhánh rollback, replay và concurrency có bằng chứng Business DB riêng. |
| Kiểm kê và lịch sử | `lib/features/stocktake/data/nest_stocktake_repository.dart` gọi counts/ledger | QA05 đã xác minh adjustment và ledger trên Local. |
| Dashboard, báo cáo và AI | Snapshot tổng hợp từ API thật. AI qua `lib/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart`; người dùng kiểm tra bản nháp qua form phiếu | Báo cáo Web đối soát riêng 15/15 trên mỗi viewport. Android có bằng chứng render và balance nghiệp vụ. AI QA05 dùng MOCK SDK với Auth/DB thật. |

[QA05](AUTONOMOUS-DEMO-QA-05.md) ghi backend unit 258/258, HTTP E2E 40/40,
Business PostgreSQL 135/135, RLS/JWT 31/31, Auth sessions 15/15, Flutter 186/186,
analyze và Web release compile đạt. Web workflow 93/93 mỗi viewport. Android
emulator có scenario catalog, nghiệp vụ và OS Back trên APK debug thường.
[Manifest QA05](evidence/demo-qa-05/results.json) ghi provenance và phạm vi
từng lượt. Các kết quả này được tái sử dụng, không chạy lại trong audit.

## Các vấn đề theo mức ưu tiên

P0 chặn production an toàn. P1 ảnh hưởng chức năng đã nêu hoặc nghiệm thu
release. P2 cải thiện có thể xếp sau khi luồng chính đáp ứng phạm vi bàn giao.
Out of Scope cần một yêu cầu nghiệp vụ riêng. Các dòng ghi “thiếu bằng chứng”
được xếp theo tác động nếu phát hành, chưa kết luận có lỗi runtime.

| ID / Mức | Phát hiện và bằng chứng | Source liên quan | Đề xuất |
|---|---|---|---|
| A01 · P0 | Smoke production trước đây 28/29. Kiểm tra cô lập phiếu theo chủ sở hữu qua Supabase Direct API thất bại. SQL004 chưa được áp dụng theo báo cáo rollout. Local RLS đạt trên cấu hình test. | `backend/sql/test-environment/004_direct_api_hardening.review.sql`, `backend/src/orders/orders.service.ts`, `supabase/migrations/20261128100000_baseline_public_app.sql` | Kiểm kê các client cũ, chốt backend và client cutover, trình Owner backup mới, SQL chính xác, ảnh hưởng và recovery. Sau rollout được duyệt, kiểm quyền và catalog trên đúng target. [Security finalization](SECURITY-FINALIZATION-04.md) |
| A02 · P1 | Audit gần nhất ghi 3 high production cùng đường phụ thuộc Prisma/deepmerge và 4 high toàn backend, gồm tooling. Chưa có bằng chứng về thành phần thực tế trong artifact triển khai. | `backend/package.json`, `backend/package-lock.json`, `backend/prisma/schema.prisma` | Xác minh dependency trong artifact, thử phương án tương thích riêng hoặc ghi quyết định Owner về rủi ro tồn dư. [Security finalization](SECURITY-FINALIZATION-04.md) |
| A03 · P1 | QA05 Web chạy debug HTTP Local, Android dùng debug APK. Release từ chối HTTP, còn URL mặc định dành cho emulator. Candidate hiện tại thiếu bằng chứng HTTPS end-to-end với origin/CORS, cache/tab cũ và phiên bản Android thực tế. | `lib/core/network/nest_api_client.dart`, `lib/core/constants/app_constants.dart`, `backend/src/main.ts` | Chốt cấu hình release và chứng minh Auth/API trên target HTTPS đã chỉ định. Bằng chứng production read-only cũ thuộc deployment trước. [Client cutover](CLIENT-CUTOVER-04.md) · [Production validation](PRODUCTION-VALIDATION-02.md) |
| A04 · P1 | Gradle release dùng debug signing. TODO signing ảnh hưởng artifact phân phối Android. TODO Application ID là mẫu Gradle, hiện đã có ID cụ thể. | `android/app/build.gradle.kts` | Xác định kênh phân phối và ký release bằng cấu hình phù hợp trước khi bàn giao Android release. |
| A05 · P1 | Gemini live chưa được nghiệm thu cho candidate. QA05 dùng fixture có guard ở test harness. Hai lần đọc live thành công trước đây chưa xác minh model runtime của candidate. Sự cố 503 lịch sử chưa đủ dữ liệu xác định nguyên nhân. | `scripts/test-environment/mock-gemini.mjs`, `backend/src/ai-assistant/ai-assistant.service.ts`, `backend/src/config/env.validation.ts` | Xác nhận cấu hình test riêng và kiểm tiếng Việt, lỗi provider, model/version theo deployed SHA bằng metadata đã lọc. [QA05](AUTONOMOUS-DEMO-QA-05.md) · [Security finalization](SECURITY-FINALIZATION-04.md) |
| A06 · P1 | OCR ảnh chỉ được nối ở Web qua Tesseract/CDN. Android chạy stub và route không truyền dịch vụ OCR native, nên còn đường dán văn bản và rà soát thủ công. Chưa có bằng chứng OCR ảnh thực tế trong QA05. | `lib/core/services/image_ocr_service.dart`, `lib/core/services/image_ocr_platform_stub.dart`, `lib/core/services/image_ocr_platform_web.dart`, `web/ocr_bridge.js`, `lib/features/inbound/presentation/widgets/ocr_scan_screen.dart`, `lib/app/router/app_router.dart` | Xác nhận OCR Android thuộc phạm vi bàn giao. Nếu có, bổ sung adapter native và kiểm ảnh mẫu trên máy thật. Kiểm Web với CDN khả dụng và khi tải thất bại. |
| A07 · P1 | Barcode lookup, batch scan và form đối soát có camera/nhập tay. Scan đối soát phiếu từ chối barcode khớp nhiều dòng của cùng sản phẩm, nên ca nhiều LOT phải nhập theo dòng. Camera thật, nhãn Barcode/QR thật và tình huống từ chối quyền chưa có bằng chứng QA05. | `lib/features/inbound/presentation/widgets/barcode_lookup_screen.dart`, `lib/features/inbound/presentation/widgets/batch_scan_screen.dart`, `lib/features/inbound/presentation/widgets/camera_scan_dialog.dart`, `lib/features/orders/domain/usecases/apply_order_scan.dart`, `android/app/src/main/AndroidManifest.xml` | Kiểm Web HTTPS và Android vật lý với nhãn thật, fallback nhập tay và nhiều LOT. Chốt yêu cầu chọn dòng nếu cần đối soát nhiều LOT bằng scan. |
| A08 · P1 | Luồng chính dùng form xác nhận phiếu. Route pick verify riêng chỉ dùng danh sách từ `state.extra`, giữ tiến độ trong phiên, không tự tải phiếu và không trả tiến độ về form. Tìm theo route/name không thấy caller từ luồng chính. | `lib/app/router/app_router.dart`, `lib/features/outbound/presentation/widgets/pick_verify_screen.dart`, `lib/features/orders/presentation/widgets/order_detail_screen.dart` | Chốt một đường đối soát outbound chính. Nếu giữ route riêng, kết nối phiếu và đưa kết quả vào form xác nhận theo đúng quyền. |
| A09 · P1 | Chưa có bằng chứng nghiệm thu ghi bằng release client trên staging/test target được chỉ định. QA05 đã đạt luồng ghi UI trên Supabase Local dữ liệu giả. | `lib/features/orders/data/datasources/nest_order_datasource.dart`, `backend/src/inventory-contract/prisma-inventory-transaction.adapter.ts`, `backend/prisma/schema.prisma` | Nếu yêu cầu nghiệm thu môi trường release, dùng target và dữ liệu demo được chỉ định. Chạy smoke tập trung vào khác biệt môi trường và đối soát ledger. |
| A10 · P2 | Dashboard/reports dùng catalog/stock/orders thật nhưng không gọi GET `warehouse/dashboard` hoặc `warehouse/reports`. Các nguồn được đọc riêng; chưa có bằng chứng cho số dư đầu/cuối kỳ. Ledger lấy mặc định 50, tối đa 100 và client chưa có phân trang. | `lib/features/reports/domain/usecases/load_warehouse_report_usecase.dart`, `lib/features/reports/presentation/widgets/reports_screen.dart`, `lib/features/stocktake/data/nest_stocktake_repository.dart`, `backend/src/warehouse-operations/warehouse-operations.controller.ts`, `backend/src/warehouse-operations/warehouse-operations.dto.ts` | Chốt định nghĩa báo cáo theo kỳ và phân quyền, sau đó chọn contract tổng hợp và bổ sung phân trang lịch sử nếu cần. |
| A11 · P2 | Provider Supabase Realtime tồn tại nhưng không thấy màn nghiệp vụ subscribe. Màn tồn dùng snapshot và invalidate sau ghi trong app. Cập nhật từ phiên khác chưa được chứng minh tức thời. | `lib/features/inventory/presentation/controllers/inventory_realtime_controller.dart`, `lib/features/inventory/data/datasources/inventory_remote_datasource.dart`, `lib/features/inventory/presentation/widgets/stock_overview_screen.dart` | Chốt yêu cầu cập nhật liên phiên và kiểm hai client nếu bật lại theo roadmap. |
| A12 · P2 | Voice dùng SpeechToText, đưa lời nói vào ô nhập. Độ sẵn sàng tiếng Việt, quyền micro và lỗi khởi tạo trên browser/Android thật chưa được kiểm. | `lib/features/ai_assistant/presentation/widgets/ai_chat_screen.dart`, `lib/core/services/speech_service.dart`, `android/app/src/main/AndroidManifest.xml` | Kiểm nhập giọng nói tiếng Việt, từ chối quyền và chuyển sang gõ văn bản trên hai nền tảng. |
| A13 · P2 | Router có thể mất URL đích khi Auth đang khôi phục. QA05 Web đã quan sát phải vào lại màn mục tiêu. Android chưa có bằng chứng riêng cho UI JWT hết hạn. | `lib/app/router/app_router.dart`, `lib/core/network/nest_api_client.dart` | Kiểm lại reload/deep link và session hết hạn trên cả hai nền tảng, giữ đường dẫn đích khi hợp lệ. |
| A14 · P2 | Backend nhận diện intent `report`, chat rơi vào nhánh chưa hỗ trợ. `create-draft` đã được gọi để tạo bản xem trước. | `backend/src/ai-assistant/ai-assistant.service.ts`, `lib/features/ai_assistant/presentation/controllers/ai_chat_controller.dart`, `lib/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart` | Dẫn người dùng sang Reports hoặc thống nhất phạm vi hỗ trợ intent trước khi triển khai thêm. |
| A15 · Out of Scope | API receive/ship trực tiếp và admin role provisioning không thấy màn Flutter gọi. Luồng nhập/xuất hiện đi qua Orders, role có server authority. | `backend/src/inventory/inventory.controller.ts`, `backend/src/auth/role-provisioning.controller.ts`, `lib/features/orders/data/datasources/nest_order_datasource.dart` | Giữ cho consumer đã có. Chỉ mở UI riêng khi có yêu cầu về thao tác kho hoặc quản trị người dùng. |
| A16 · Out of Scope | Provider/datasource Supabase cũ của inbound/outbound/reports và AI Edge còn trong repo. Route chính trỏ sang Nest; QA05 ghi 0 request Direct business DML/legacy Edge trong phạm vi kiểm. | `lib/core/di/inbound_providers.dart`, `lib/core/di/outbound_providers.dart`, `lib/core/di/reports_providers.dart`, `lib/core/di/ai_assistant_providers.dart` | Xử lý dọn code legacy khi có task riêng. Kiểm cả consumer ngoài repo trước khi cutover SQL004 (A01). |

## Ghi chú về TODO, placeholder và database

- Không thấy TODO/FIXME nghiệp vụ trong runtime Flutter/NestJS đã rà. Hai
  TODO Gradle được đánh giá ở A04. `_CameraPlaceholder` tại
  `lib/features/inbound/presentation/widgets/batch_scan_screen.dart` là UI
  báo camera không sẵn sàng. URL emulator mặc định (A03), debug signing (A04)
  và thiếu adapter Android OCR (A06) có tác động thực.
- Prisma khai báo model tồn kho, phiếu, reservation, ledger, idempotency và
  audit role/override. `backend/sql/delivery/001_complete_backend_schema.sql`
  có [báo cáo áp dụng](DATABASE_DELIVERY_APPLIED_20261201.md) với phạm vi riêng.
  Sự hiện diện model hoặc file review không xác nhận catalog live hiện tại.
  A01 vẫn là blocker theo [báo cáo rollout](PRODUCTION-ROLLOUT-04.md).
  TASK-DB-04E adoption tiếp tục DEFERRED theo AGENTS.md.

## Thứ tự xử lý đề xuất

1. Ưu tiên A01 theo thứ tự phụ thuộc backend → HTTPS client cutover (A03) →
   SQL004 được Owner duyệt → xác minh lại quyền. Đánh giá dependency A02
   trước quyết định phát hành.
2. Chốt Android release signing (A04) và môi trường nghiệm thu (A09). Tách
   Gemini live (A05), OCR ảnh (A06), quét nhãn (A07) và đối soát lấy hàng
   (A08) thành từng task theo phạm vi Owner chọn.
3. Xếp A10–A14 sau các tiêu chí release. Giữ A15–A16 ngoài backlog thực thi
   hiện tại.

Demo Ready giữ phạm vi Local + AI MOCK. Release và Production vẫn **NO-GO**
theo bằng chứng hiện có. Owner acceptance là quyết định riêng, còn chờ.
