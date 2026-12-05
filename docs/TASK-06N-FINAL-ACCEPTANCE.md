# TASK-06N — Final Acceptance

05/12/2026 GMT+7. Nghiệm thu dựa trên roadmap P01–P15, kế hoạch PC06, AGENTS.md và checkpoint. Báo cáo giữ nguyên kết quả lịch sử và phạm vi từng lần kiểm. Không chạy lại các bộ test đã PASS. [Roadmap](PROJECT_ROADMAP.md) · [Kế hoạch PC06](PROJECT-COMPLETION-06.md) · [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)

## Quyết định theo phạm vi

| Phạm vi | Kết luận | Điều kiện và bằng chứng |
| --- | --- | --- |
| Development | **PASS** | Kiến trúc Flutter/Riverpod, NestJS, Prisma, Supabase giữ nguyên. QA05 Local có 258 backend unit, 40 HTTP E2E, 135 Business DB, 31 RLS/JWT, 15 Auth session và 186 Flutter ca đạt. Các thay đổi sau QA05 có targeted tests và CI theo checkpoint. Repo gốc chưa đồng bộ, xem bên dưới. |
| Internal Testing | **GO kỹ thuật** | Hai artifact 06K đúng SHA và đã qua smoke Web Local/Android emulator sau SQL004. Dùng dữ liệu synthetic và tài khoản đã duyệt. Pilot người dùng thật vẫn đóng. |
| Demo | **GO kỹ thuật có giới hạn** | Demo Local trên dữ liệu synthetic, Web/emulator và kịch bản AI mock đã qua QA05. Gemini live tiếng Việt, parse/query/draft và lỗi provider có bằng chứng 06B riêng. Có thể trình diễn thao tác gõ/nhập tay nếu thiết bị không hỗ trợ camera thật hoặc nhận diện. Owner chốt phạm vi nghiệm thu demo riêng. |
| Public Production | **NO-GO** | Backend production và gate Direct REST đạt phạm vi đã kiểm. Còn thiếu kênh Web public và APK production-signed đã duyệt, nghiệm thu phân phối/thiết bị thật cho các luồng sử dụng phần cứng và nghiệm thu ghi bằng release client trên staging nếu đưa các luồng này vào bản public. Cần Owner quyết định rollout, recovery và residual risk cho phạm vi public. |

P01–P04 có roadmap, kết nối, catalog và SQL được duyệt. P05–P11 có Auth/role, CRUD, luồng kho, ledger, kiểm kê và báo cáo trong phạm vi Local/demo/live đã ghi. P12–P14 có bằng chứng HTTPS client, luồng nghiệp vụ dùng Nest thay mock và integration synthetic. P15 có Render production, artifact nội bộ và runbook, phát hành public còn mở. TASK-DB-04E Gate 1/5 giữ **DEFERRED** theo roadmap. [QA05](AUTONOMOUS-DEMO-QA-05.md) · [Production QA](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md) · [Artifact 06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## Source, CI và production

- PR #25 đã merge. Candidate `74750f1d6ffe420228248fac4820358b7095eaf0` là parent thứ hai và có cùng tree với main `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Worktree validation sạch tại `0baaf41` trước nghiệm thu và trùng remote. Delta từ main gồm tài liệu, SQL review/catalog và công cụ smoke; source ứng dụng, workflow và lockfile không đổi. [PR #25](https://github.com/nhon2511/InventoryAssistant/pull/25)
- Trên full SHA main, Flutter CI, Backend CI và Business Database Integration đều **PASS**. Supabase Preview của PR **SKIPPED** vì chưa liên kết Supabase Branch. Flutter CI trên checkpoint `0baaf41` cũng đã **PASS**. [Flutter](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267717) · [Backend](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267742) · [Business DB](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267477) · [CI checkpoint](https://github.com/nhon2511/InventoryAssistant/actions/runs/47506770836)
- Render Live `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, Auto-Deploy Off theo xác nhận Owner ở cửa sổ 06L2. Kiểm HTTP tại 06N trả health `ok`, readiness `ready`, DB connected. HTTP không công bố deploy SHA. SQL004 COMMIT một lần lúc 06L2, psql exit 0 lúc 16:45:51 GMT+7, catalog sau apply và 06M đạt. [06M](TASK-06M-SQL004-PRODUCTION-VERIFICATION.md)
- **P0 A01 CLOSED trong phạm vi Supabase Direct REST Production đã kiểm**. STAFF thấy đúng phiếu/dòng của mình, thấy mảng rỗng với đối chứng MANAGER, trong khi ADMIN/MANAGER đọc được cả hai. Catalog chứng minh quyền ghi trái phép và EXECUTE legacy đã thu hồi. PostgreSQL/Prisma owner giữ quyền. Không suy rộng kết quả thành GraphQL runtime PASS. [06M](TASK-06M-SQL004-PRODUCTION-VERIFICATION.md)

## P1/P2 còn lại

| Mục 06A | Đánh giá ở 06N |
| --- | --- |
| A02 — P1 dependency | `deepmerge-ts` là một advisory tạo ba high qua graph production đã audit. Owner chấp nhận tạm cho rollout hiện tại với mitigation đã ghi. Non-blocker trong phạm vi đã duyệt; rà chậm nhất 04/01/2027 hoặc khi có bản vá tương thích. Public rollout cần quyết định riêng về rủi ro còn lại. |
| A03/A04 — P1 release HTTPS và signing | Nội bộ đã đạt bằng chứng HTTPS, CORS, Auth và APK test-signed. Hosting Web public, signer và phát hành APK chính thức còn thiếu, **blocker cho phân phối public**. |
| A05 — P1 Gemini | Đã có Gemini live 06B và bằng chứng model/retry trên Render 06J2. **Non-blocker** trong phạm vi đã test. API `/ai/create-draft` legacy đã gỡ ở 06I3. |
| A06/A07 — P1 OCR/Barcode/camera | Android OCR ảnh thư viện đã chạy native trên emulator, OCR handoff và barcode lookup/điền phiếu đã test. QR/Code 128 native từ ảnh đạt. Quét qua camera thật, OCR từ camera/Web runtime và kiểm quyền trên điện thoại chưa đủ bằng chứng. Fallback nhập tay hỗ trợ demo. **Blocker cho nghiệm thu tính năng phần cứng public**, non-blocker cho Development/Internal/Demo giới hạn. Dùng đối soát từng dòng cho ca barcode trùng sản phẩm nhiều LOT. |
| A08/A09 — P1 outbound route riêng và release write | Luồng xác nhận phiếu chính có bằng chứng nghiệp vụ và data synthetic. Route pick verify riêng chưa có bằng chứng tích hợp end-to-end với luồng chính. Chỉ chặn nếu đưa route riêng vào phạm vi phát hành. Nghiệm thu ghi bằng artifact release trên staging được duyệt còn thiếu, **blocker với public write**, non-blocker cho smoke nội bộ chỉ đọc. |
| A10–A14 — P2 | Báo cáo theo kỳ, số dư đầu/cuối và phân trang ledger; realtime liên phiên; xác minh độ đầy đủ tiếng Việt/thiết bị thật cho Voice; deep link khi restore và ca JWT thực hết hạn; intent `report` trong AI. Native mic emulator đã có transcript ngắn. Các mục P2 là **non-blocker** cho phạm vi hiện tại. |

[Audit gốc](TASK-06A-FUNCTIONAL-COMPLETION-AUDIT.md) · [Dependency gate](TASK-06J1-POST-MERGE-BACKEND-DEPLOYMENT-PREFLIGHT.md) · [Kiểm camera/Barcode](TASK-06C2-BARCODE-QR-BUSINESS-INTEGRATION.md) · [Voice manual](TASK-06E3-MANUAL-VOICE-VALIDATION.md)

## Cleanup hai phiếu 06J2 — PASS sau phê duyệt riêng

Owner duyệt từ `5da8293`. Chỉ gửi một POST review `approve:false` cho mỗi phiếu đã duyệt bằng MANAGER test. Trình kiểm tra ban đầu chỉ nhận HTTP 200 nên tạm dừng trước phiếu thứ hai. GET xác minh phiếu STAFF đã `CANCELLED`, đúng ID/owner/dòng và cùng baseline tồn/reserved/ledger. Không gửi lại phiếu STAFF. Phiếu MANAGER sau đó trả HTTP 201, GET xác nhận `CANCELLED`. Cả hai giữ bản ghi, một dòng, quantity 1/0 và 0 mục ledger theo phiếu. Đã đối chiếu stock/reserved/ledger trước và sau từng bước. Snapshot đầy đủ dòng stock và tập ledger được so trước/sau phiếu MANAGER. Reservation được xác minh qua `quantityReserved`. Không chạy DML trực tiếp. Idempotency key và hồ sơ chi tiết chỉ lưu trong thư mục private đã kiểm ACL.

06M xác nhận đúng hai phiếu INBOUND `PENDING` khác chủ, mỗi phiếu đúng một dòng synthetic số lượng dự kiến 1 và thực tế 0. Hạn lưu theo approval cũ là 00:25:33 ngày 12/12/2026 GMT+7 nếu chưa gia hạn. Scope được định danh từ hồ sơ private 06J2 tại máy. Git chỉ lưu quy trình và kết quả tổng hợp. [06J2](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md) · [06M](TASK-06M-SQL004-PRODUCTION-VERIFICATION.md)

1. Owner duyệt riêng target production, tài khoản test MANAGER hoặc ADMIN và phạm vi đúng hai phiếu. Recheck backend Live, trusted role, đúng hai ID/owner/dòng/sản phẩm/vị trí và trạng thái `PENDING`. Dừng nếu hết hạn hoặc lệch baseline. Chụp snapshot chỉ đọc trước thao tác.
2. Với từng phiếu, gửi **`POST /api/v1/orders/{id}/review`** với `{"approve":false,"idempotencyKey":"<key riêng cho phiếu>"}`. Lưu key riêng trong hồ sơ private trước khi gửi. Source kiểm `PENDING` ở server, chuyển `CANCELLED` và không vào nhánh tạo reservation/ghi tồn. Phiếu/dòng vẫn lưu. Key idempotency và metadata phiếu là thay đổi dự kiến. Kiểm phiếu đầu và snapshot trước khi xử lý phiếu thứ hai. Không dùng route cancel dành cho `CONFIRMED`. [Controller](../backend/src/orders/orders.controller.ts:132) · [Transition](../backend/src/orders/orders.service.ts:303)
3. Snapshot trước/sau từng phiếu gồm GET chi tiết qua Nest, `GET /inventory/stock?productId=…&locationId=…` để so cùng tập ID dòng/LOT và on-hand/reserved, `GET /warehouse/ledger?productId=…&limit=100` và `GET /warehouse/ledger?orderId=…&limit=100` cho từng phiếu. So tập ID ledger private, giữ 0 ledger theo phiếu. Reservation được đối chiếu qua `quantityReserved` và nhánh source, kiểm trực tiếp bảng reservation chưa có bằng chứng. Sau cleanup yêu cầu đúng hai trạng thái mới `CANCELLED`, cùng owner/line, tồn/reserved/ledger giữ nguyên.
4. Timeout hoặc mất kết nối thì kiểm GET trước. Dừng khi `409`, trạng thái mơ hồ hay có tác động ngoài dự kiến. Chỉ khi còn trong scope được duyệt và đã xác minh trạng thái, retry cùng key và payload, tránh tạo request mới. Nếu phiếu đầu đã hủy và phiếu thứ hai lỗi, báo partial completion và giữ nguyên phiếu thứ hai đến khi Owner quyết định. Hủy phiếu là trạng thái nghiệp vụ cuối của hai fixture; mọi hành động phục hồi cần phê duyệt riêng.

## Thử đồng bộ riêng — hoàn tất kiểm kê, chờ quyết định xung đột

Owner duyệt thử riêng. Tạo worktree `InventoryAssistant-integration-06N`, branch `codex/final-integration-06n`, từ đúng main `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Đã tạo bản sao private của đủ 138 file local. Đối chiếu SHA-256 của 618 mục trong snapshot gồm tracked/untracked và các đường dẫn cấu hình local đã chọn, cùng HEAD, hash index và status. Hai manifest trước/sau giống nhau, digest `f985892a59331b4281d0c71afd77636ef18c553ccc84e2635554b003e347a528`. Không thay đổi project gốc. Danh mục đường dẫn và bản sao giữ ngoài Git.

| Phân loại 138 file | Số file | Kết quả |
| --- | ---: | --- |
| Đã có trên main | 95 | 91 khớp sau chuẩn hóa CRLF. 4 merge sạch cho kết quả giống main. |
| Local độc lập ở worktree thử | 9 | Tài liệu audit để review. Chưa stage hoặc push. |
| Xung đột tracked | 11 | Giữ hai phiên bản và base để Owner quyết định. |
| Untracked trùng đường dẫn, khác nội dung | 13 | Giữ bản local private và bản main trong worktree thử. |
| Cấu hình/private | 5 | Giữ riêng ngoài Git, gồm bản `.bak` được giữ lại sau review. |
| Generated khác main | 1 | Giữ private, chờ quyết định về source rồi tạo lại bằng công cụ khi cần. |
| Legacy hoặc migration chưa duyệt | 3 | Giữ riêng DTO/datasource AI legacy và migration CP5, chưa áp dụng. |
| Test local không tương thích | 1 | `app_constants_test.dart` đạt default và analyze, nhưng FAIL với `--dart-define` vì test nhắm `AppConstants.nestJsBaseUrl` legacy. Đã giữ riêng. |

**Kiểm thử worktree tích hợp.** `flutter pub get --offline` đạt. Dùng `.env` placeholder gitignored không chứa credential. Test cấu hình Nest hiện hành đạt 3, skip 1 khi chạy default, rồi **4/4 PASS** khi truyền URL HTTPS synthetic bằng `--dart-define`. `git diff --check` đạt. Sau review, worktree tích hợp giữ nguyên các file tracked của main và có 9 tài liệu audit untracked để Owner xem. Không chạy SQL, hướng dẫn adoption hoặc migration nằm trong các file local đã giữ lại.

- Worktree gốc `codex/project-delivery-20261201` ở `a18641d`, là ancestor và sau main 174 commit. Có **61 file tracked sửa chưa stage, 77 file untracked** khi đếm từng file, không có staged/unmerged. 60/61 tracked chạm đường dẫn main đã đổi. 63/77 untracked có đường dẫn đã tồn tại trên main. Số 95 ở checkpoint cũ dùng chế độ gộp thư mục untracked. Phạm vi local gồm backend, Flutter, SQL, test, script và tài liệu. Worktree validation riêng ở branch preflight với evidence SQL004 đã push. Chỉ dùng lệnh đọc trên project gốc trong 06N.
- **Phương án đề xuất** tiếp tục phát triển từ worktree mới có tracked source khớp main. Review 9 tài liệu audit trước khi chọn tài liệu nào để giữ. Dùng danh mục private chọn cách xử lý 24 xung đột theo đường dẫn/nội dung. Review từng nhóm và giữ cả bản local lẫn bản main đến khi quyết định. Sửa test local theo API cấu hình hiện hành nếu cần thêm coverage. Tạo lại generated file từ source sau khi chốt nội dung.
- Sau quyết định Owner, chỉ mang các thay đổi đã xác minh vào branch tích hợp và chạy targeted checks trên phần khác biệt. Cấu hình private được chuẩn bị tại máy, tài liệu SQL review đứng ngoài cơ chế migration. Đối chiếu lại manifest trước khi đổi workspace mặc định. Nếu Owner cần dùng lại đường dẫn gốc, trình phương án chuyển đường dẫn riêng và giữ bản gốc/bản snapshot phục hồi. Chưa thực hiện đồng bộ thật, pull/merge/reset/clean/stash hoặc ghi đè project gốc.

## Checklist bàn giao

- [x] Source SHA, CI main, provenance Render, SQL004 và P0 Direct REST được ghi nhận.
- [x] Chỉ định artifact Web/APK 06K và bằng chứng smoke 06M. Không phân phối APK ký thử công khai.
- [x] Bàn giao checklist Android vật lý **DEFERRED — PHYSICAL DEVICE TEST**. GraphQL runtime, Android HTTP trace và replay archive mới **NOT TESTED**. RTO full restore chưa xác minh; Free Plan không dựa PITR, giữ phương án forward-fix quyền. [Physical checklist](PHYSICAL-DEVICE-TEST-CHECKLIST.md) · [Recovery](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md)
- [x] Owner duyệt riêng, cleanup hai phiếu qua Nest và đối chiếu before/after đạt.
- [x] Owner duyệt và đã thử đồng bộ trên worktree riêng, hash xác minh project gốc nguyên trạng.
- [ ] Owner duyệt phương án đồng bộ thật và cách xử lý các file xung đột/giữ riêng.
- [ ] Owner xác nhận phạm vi demo/nội bộ và chỉ định người tiếp nhận ca phần cứng, tài liệu setup và tài khoản test qua kênh riêng. Pilot công khai chưa mở.
