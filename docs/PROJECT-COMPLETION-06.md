# PROJECT-COMPLETION-06 — Hoàn thiện theo checkpoint

Cập nhật 04/12/2026 (Asia/Saigon). Đây là kế hoạch tiếp nối từ QA05 trên
`codex/production-validation-02`; không thay thế roadmap P01–P15, báo cáo QA,
release hay các phê duyệt riêng. Mỗi mục là một micro-task độc lập, chỉ bắt đầu
khi được giao. Sau từng mục phải ghi kết quả vào
[`PROJECT-COMPLETION-CHECKPOINT.md`](PROJECT-COMPLETION-CHECKPOINT.md), kiểm tra
phù hợp, commit Conventional Commit và push branch hiện hành. Dừng tại mục được
giao, không tự chuyển mục.

## Baseline đã có bằng chứng

- HEAD lúc lập kế hoạch: `c32b8f2404698bffd775137b4da24d372acbf53a`;
  branch và `origin/codex/production-validation-02` cùng SHA, worktree sạch.
- `AUTONOMOUS-DEMO-QA-05.md`: Demo Local Ready có giới hạn; backend unit
  258/258, HTTP E2E 40/40, Business DB 135/135, RLS/JWT 31/31, Auth sessions
  15/15, Flutter 186/186, analyze và Web release compilation đạt; Web bốn
  viewport 93/93 mỗi viewport; Android emulator scenarios đạt như báo cáo.
- QA05 xác nhận không dùng production hoặc dữ liệu restore, không thêm schema,
  migration hay API. Workspace gốc được báo cáo còn nguyên thay đổi và Docker
  resources được bảo toàn.
- QA05 kết luận Release Ready và Production Ready đều **NO-GO**. Các mục dưới
  đây giữ nguyên giới hạn này cho tới khi có bằng chứng và quyết định cần thiết.

## Micro-task backlog có thứ tự

| ID | Đầu ra giới hạn | Điều kiện bắt đầu / xác minh | Trạng thái |
|---|---|---|---|
| PC06-01 / TASK-06A | Kiểm kê chức năng Flutter, NestJS và database, phân loại P0/P1/P2/Out of Scope | Đối chiếu source ở HEAD bắt đầu với bằng chứng QA05/release và ghi thứ tự xử lý | Hoàn tất audit. [Báo cáo TASK-06A](TASK-06A-FUNCTIONAL-COMPLETION-AUDIT.md) |
| PC06-02 | Xác nhận release security findings và phạm vi chấp nhận/xử lý | Đối chiếu A01/A02 với `FINAL-RELEASE-04.md` và trình kết quả để Owner quyết định | Đã review; P0 đóng theo 06M, residual dependency theo quyết định Owner |
| PC06-03 | Chuẩn bị riêng gói xác minh HTTPS client cutover | Target, origin/CORS, hosting/cache và client versions được chỉ định; build/test không deploy | PASS nội bộ Web Local/APK test-signed 06K; public chưa phát hành |
| PC06-04 | Kiểm tra runtime Gemini an toàn sau khi có quyền và bằng chứng runtime | Exact deployed SHA và quyền đọc log/runtime được cung cấp; chỉ đọc metadata đã sanitize, không đổi environment | PASS runtime Gemini theo evidence 06J2 trên SHA Live |
| PC06-05 | Hoàn tất kiểm thử ghi UI trên staging/test target được chỉ định | Owner chỉ định target cô lập, tài khoản và dữ liệu demo; chỉ ghi trong phạm vi được duyệt, đối chiếu UI → Nest → DB và ledger | PASS ghi synthetic trên Local; nghiệm thu ghi release client trên staging còn thiếu |
| PC06-06 | Quyết định và thực hiện SQL004 nếu được giao riêng | Backup ngay trước thay đổi, exact SQL, impact, recovery, target/current SHA và phê duyệt Owner theo AGENTS.md; không thuộc mặc định của kế hoạch này | PASS Owner duyệt SQL004; đã COMMIT một lần ở 06L2 |
| PC06-07 | Post-change smoke và cập nhật readiness trên exact deployed SHA | Chỉ sau các approval/deployment riêng; dùng read-only probes trước, không ghi production nếu không có phê duyệt riêng | PASS smoke 06M trên production đã được duyệt |
| PC06-08 | Đóng acceptance và chốt bàn giao theo quyết định Owner | Các mục bắt buộc có bằng chứng và Owner chấp thuận; không tự merge, deploy, tag hoặc phát hành | TASK-06N nghiệm thu theo phạm vi, cleanup và integration trial đã xong; chờ quyết định đồng bộ thật |

## Quy tắc thực hiện

- Chỉ xử lý micro-task được giao trong prompt hiện tại; không lặp QA05 hoặc
  chạy lại restore rehearsal.
- Bảo toàn workspace gốc, Docker resources cũ và dữ liệu; không dùng restore
  sandbox chứa dữ liệu thật. Không mở rộng project hoặc tạo test data ngoài
  target được duyệt.
- Không thực hiện migration, production write, merge, deploy, tag hay phát hành
  nếu chưa được giao và phê duyệt tương ứng. Với SQL, tuân thủ backup/SQL/
  impact/recovery approval trong `AGENTS.md`.
- Không đưa credential, token, dữ liệu cá nhân hoặc log thô vào tài liệu/
  commit. Chỉ lưu metadata và bằng chứng đã được sanitize.
- Khi test không áp dụng, ghi rõ `N/A` và lý do; không suy diễn PASS. Giữ lại
  failure có thật, không retry ghi chỉ để đổi kết quả.
- Mỗi micro-task hoàn chỉnh: rà diff và chỉ stage file của task; thực hiện
  verification phù hợp; commit Conventional Commit; push feature branch; cập
  nhật checkpoint với SHA mới, kết quả và bước tiếp theo.

## Ràng buộc kiểm thử từ TASK-06D1

- Ưu tiên automated tests có mục tiêu, integration tests, Flutter Web và
  Android Emulator `medium_phone` đang chạy.
- Dùng AVD hiện có. Không tạo thêm AVD chỉ để hoàn thành ca native.
  Giới hạn thời gian xử lý lỗi hạ tầng emulator.
- Hiện chưa có điện thoại Android vật lý. Ghi các ca cần điện thoại thật là
  **DEFERRED — PHYSICAL DEVICE TEST** trong
  [checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md). Thiếu thiết bị
  vật lý không chặn các nhiệm vụ phát triển độc lập.
- Chỉ ghi **PASS** cho ca đã có bằng chứng. Báo cáo riêng mock, fixture,
  Web và native emulator. Giữ bằng chứng các task đã hoàn thành.

## Điểm dừng hiện tại

Dừng tại [TASK-06N — Final Acceptance](TASK-06N-FINAL-ACCEPTANCE.md). Hai phiếu đã cleanup và worktree tích hợp thử đã được kiểm. Chờ Owner quyết định đồng bộ thật và chốt phạm vi nghiệm thu demo.
