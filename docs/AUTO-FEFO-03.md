# RELEASE-HARDENING-03 — TASK-02: Auto FEFO

## Contract và acceptance criteria

Không đổi schema/SQL/Prisma. POST /orders/draft, type OUTBOUND, mỗi item có thể
thêm allocationMode=FEFO cùng productId/locationId/expectedQuantity. Không gửi
lotNumber/expiryDate với FEFO. Omit mode hoặc MANUAL giữ luồng chọn LOT cụ thể.
Inbound FEFO/conflicting selectors bị409; mode không hợp lệ400.

- Ưu tiên expiry gần nhất còn hợp lệ; HSD hôm nay vẫn dùng đến hết ngày kho
  Asia/Ho_Chi_Minh. HSD trước ngày kho bị loại, kể cả review/confirm thủ công.
- Available=on_hand-reserved, chỉ số nguyên dương; chia qua nhiều LOT.
- Cùng HSD: LOT ordinal tăng rồi inventory ID; không HSD xếp sau mọi LOT có HSD.
- Manual lines trong cùng pool được tính trước; không double allocate giữa
  manual/auto hoặc nhiều auto lines. Identity LOT mơ hồ thì fail closed409.
- Draft materialize concrete LOT lines nhưng chưa reserve. Review transaction
  khóa và kiểm lại; thay đổi stock có thể khiến409, không tự đổi LOT khi duyệt.
  Người dùng kiểm tồn/tạo nháp mới thay vì âm thầm thay lựa chọn đã nhìn thấy.
- Row/advisory locks và reservation hiện tại được giữ; concurrency review trả
  success/409, không âm tồn. Serialization/lock conflict được chuyển409 an toàn,
  không tự retry mutation. Completion có transaction/idempotency contract cũ.
- requestId replay kiểm fingerprint gốc, không so payload auto với lines đã
  split. Changed replay409, concurrent same requestId chỉ tạo một order.
  Dùng idempotency_keys hiện có, không tạo adoption marker/table mới.
- Flutter có switch Tự động phân bổ LOT (FEFO); mặc định manual, vẫn chọn LOT
  thủ công. UI loại stock hết hạn, backend luôn là nơi kiểm cuối.

## Bằng chứng kiểm thử

Pure allocator tests: expiry boundary/timezone, available/reserved, multi-LOT,
stable ties/null expiry, manual+auto duplicate demand, insufficient/overflow,
ambiguous identity. Confirmation unit kiểm expired LOT rollback không thay
status/balance/ledger. HTTP E2E mới5 ca:201 split/replay,409 changed/insufficient,
400 enum và409 invalid selectors/type, backward manual contract.

Business PostgreSQL thật135/135 (thay gap88/89 trước đây): fixtures giả có LOT
hết hạn100, hôm nay3, cùng HSD6/4, muộn5, không HSD7. Hold manual2, auto9 chọn
TODAY3/A-EARLY4/B-EARLY2. Review/complete/replay chỉ ba ledger và ba reservation
consumed; expired100 không đổi. Undated được dùng sau dated; thiếu hàng rollback
không tạo order; concurrent approvals có đúng một success và một409; cancel
giải phóng toàn reserved; concurrent request ID chỉ một order.
Thêm bốn pool FEFO độc lập tạo draft song song đều201, mã phiếu khác nhau.
Transaction advisory lock theo prefix tháng bảo vệ cấp mã trước khi đọc số cuối,
tránh unique collision giữa các pool. Không đổi schema hoặc dùng retry mutation.

Playwright28/28: giữ workflow manual nhập/xuất và kiểm kê; thêm UI auto9 qua
ba LOT, duyệt/hoàn tất, PostgreSQL COMPLETED và đúng ba ledger. Không console
error, failed backend request hoặc external host bị chặn ngoài dự kiến.
Flutter có mapping test explicit FEFO/legacy manual và warehouse midnight tests.

## Vận hành và giới hạn

Backend phải được rollout trước frontend FEFO. Không tự tạo reservation ở draft;
allocation chỉ là snapshot, không cam kết giữ hàng tới lúc duyệt. Không dùng
SKIP LOCKED để tránh chọn LOT muộn chỉ vì LOT sớm đang khóa. Không tự điều chỉnh
LOT mơ hồ hoặc dữ liệu hết hạn; trả409 cho người có quyền xử lý.
Không thực hiện bất kỳ ghi/schema change production nào trong tính năng này.
