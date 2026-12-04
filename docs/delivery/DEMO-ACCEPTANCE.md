# Demo bảo vệ đồ án và checklist nghiệm thu

## Chuẩn bị trên Local riêng

Theo [SETUP](SETUP.md), health200, đủ ba accounts private và SQL004 Local.
Chạy demo-seed.mjs: SKU DEMO04-CAFE, vị trí DEMO04-A-01-01,4 LOT giả:
EARLY10 HSD2030-01-31, LATE20 HSD2030-12-31, EXPIRED3 HSD2020-01-01,
UNDATED5 không HSD. Initial on_hand38, reserved0, available hợp lệ35.
HSD2030 là dữ liệu giả phục vụ demo2026; nếu demo sau đó cần seed version mới
được review, không tự đổi/refill LOT đang tồn tại.

Seed lần hai tạo0 LOT và giữ38/0; bốn ledger seed được đối chiếu DB. Nếu đã
demo trừ tồn, rerun seed giữ balances hiện tại; không tự reset để quay lại38.
Muốn rehearsal lặp từ đầu dùng test reset có approval/backup theo runbook hoặc
fixtures business mới; không restore dữ liệu production vào test.

## Kịch bản khoảng15–20 phút

1. Giới thiệu diagram Flutter→Nest→Prisma→PostgreSQL/Auth và ba role. Nêu rõ
   Local demo khác preview-memory và production. Không mở file passwords/key.
2. MANAGER xem danh mục/vị trí, lọc DEMO04-CAFE. STAFF đăng nhập, cho thấy nút
   sửa/tạo catalog bị ẩn; backend403 được chứng minh bằng regression.
3. STAFF tạo phiếu nhập5, LOT DEMO04-IN, HSD2031. MANAGER duyệt, STAFF chủ phiếu
   hoàn tất. Draft/review chưa tăng tồn; complete làm tăng5 và có ledger.
4. STAFF tạo xuất12, bật tự động FEFO. Server chọn EARLY10+LATE2, bỏ EXPIRED,
   giữ UNDATED cuối. MANAGER duyệt: reservation12. STAFF complete: không âm,
   reservations consumed, hai ledger LOT; replay không xuất lần hai.
5. MANAGER kiểm kê UNDATED từ5→6 có lý do; delta+1, ledger có actor. Với seed
   chưa bị dùng trước, tổng sản phẩm sau nhập5/xuất12/count+1 là32. Dashboard
   toàn kho có fixtures khác; đối chiếu report theo sản phẩm và SQL sum, không
   nhầm32 là tổng toàn database.
6. Xem order/ledger/report, ADMIN kiểm quyền quản trị; nêu audit override có lý
   do và trusted-role registry, không thay role bằng profiles/JWT giả.
7. AI: khi có test key riêng, tiếng Việt→intent→draft→manager review→owner confirm.
   Nếu key trống, demo thông báo503 an toàn và trình evidence mock/API draft
   workflow; không nói Gemini live đã chạy Local. Không gọi production để demo ghi.
8. Session hết hạn: action đăng nhập lại; logout và refresh revocation có15
   assertions ba role. Quét bằng nhập barcode; camera/OCR/voice thiết bị thật
   chỉ demo khi đã rehearsal trên thiết bị, không giả nghiệm thu từ widget test.

## Chứng cứ khi phản biện

Business135 assertions trên PostgreSQL/Auth thật, RLS31, Playwright29, Auth
sessions15, FEFO/concurrent pools, rollback, ledger append-only và idempotency.
JSON sanitized/CI links trong báo cáo phase; không mở raw backup hoặc tokens.
HTTP E2E40 là mock transport suite, không thay thế business integration.
Android native scenario đã PASS ba role trên AVD read-only: login/role/refresh/
catalog controls/logout; không coi đó là nghiệm thu camera/OCR/voice thiết bị thật.

## Demo Ready / Release Ready / Production Ready

| Mức | Tiêu chí | Hiện trạng candidate |
|---|---|---|
| Demo Ready | Local Web core workflow/three roles/seed/DB evidence | Đạt trong phạm vi trên; Google AI live/native hardware còn giới hạn |
| Release Ready | Code+CI, review PR, native scope được nghiệm thu, dependencies/risk được Owner chấp thuận, rollout/recovery rõ | Chờ Owner review/acceptance; chưa publish/tag |
| Production Ready | Deployment được duyệt, client cutover, SQL004 được duyệt/applied, post-verification không bypass, AI/runtime evidence, smoke thực | Chưa đạt |

## Checklist Owner nghiệm thu

- [ ] Review PR và release notes; xác nhận commit/SHA artifacts.
- [ ] CI Backend/Business/Flutter success trên source cuối, full Local regression.
- [ ] Chấp thuận phạm vi Web demo; Mobile native login/refresh/logout và thiết
  bị camera/OCR nếu thuộc yêu cầu bàn giao. APK build không thay native E2E.
- [ ] Xác nhận xử lý hoặc chấp nhận residual3 high production/4 high all.
- [ ] Xác nhận mọi client ngoài repo đã cutover, maintenance/rollback nếu cần.
- [ ] Managed backup/owner-ACL/PITR recovery plan và RTO/RPO được operator chốt.
- [ ] Duyệt merge/deploy backend rồi frontend riêng; giữ SHA Live.
- [ ] Duyệt riêng SQL004 checksum, target, backup, recovery/verification.
- [ ] Post-migration không còn cross-owner STAFF reads, Auth và Nest hoạt động.
- [ ] Gemini runtime model/log correlation được kiểm sau approved deployment.
- [ ] Duyệt tag v1.0.0 và publish release riêng, không làm trước các acceptance.
