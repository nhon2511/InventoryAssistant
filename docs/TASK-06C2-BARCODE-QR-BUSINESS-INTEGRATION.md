# TASK-06C2 — Barcode/QR Business Integration

Ngày 04/12/2026 (Asia/Saigon). Baseline `10b7abf` trên
`codex/production-validation-02`. Phạm vi Barcode/QR của backlog A07.

## Luồng hiện có và bản sửa

| Commit | Phạm vi |
| --- | --- |
| `4362135` | `backend/src/products/` và `lib/features/inventory/data/` dùng `GET /api/v1/products/lookup/barcode?code=…` cho tra mã chính xác. Route cũ theo UUID hoặc barcode vẫn hoạt động. Client mới cần backend có endpoint này. |
| `cbc26c8` | `batch_scan_screen.dart` đếm mã từ camera theo khoảng vắng tối thiểu 1,2 giây cho từng mã. Nhập tay vẫn cộng số lượng theo từng thao tác. `camera_scan_dialog.dart` chỉ trả một kết quả và bỏ frame đến sau khi đóng. |
| `3dae881` | `barcode_lookup_screen.dart` phân biệt lỗi kết nối với mã không có, giữ mã để thử lại, bỏ kết quả cũ khi sửa mã và giữ màn tra cứu khi mở chi tiết sản phẩm. |
| `49d43bb` | `order_form_screen.dart` đưa mã khớp vào dòng trống hoặc dòng duy nhất. Khi một sản phẩm có nhiều dòng, yêu cầu nhập số lượng theo từng dòng để tránh ghi nhầm LOT. |

Màn đối soát phiếu đã duyệt dùng `apply_order_scan.dart`. Test giữ giới
hạn số lượng, nhập đúng dòng, từ chối mã lạ và quét lặp trong khoảng chặn.
Đối soát nhiều LOT vẫn nhập tay theo dòng. Route pick verification chưa có
bằng chứng caller sản xuất truyền dữ liệu, nên chỉ rà source.

## Kết quả theo môi trường

| Môi trường | Trạng thái và bằng chứng |
| --- | --- |
| NestJS và PostgreSQL Supabase Local `smartwms-business-e2e-01` | **PASS** 11 kiểm tra. JWT STAFF từ Auth Local, fixture synthetic `DEMO04-CAFE` đọc bằng truy vấn PostgreSQL read-only và đối chiếu ID, tên, barcode với phản hồi HTTP 200. Mã lạ và UUID chỉ có ở trường ID trả 404. Mã trắng hoặc quá dài trả 400, thiếu JWT trả 401, đường dẫn chi tiết cũ vẫn đạt. Hai endpoint xác minh chỉ đọc dữ liệu. |
| Backend unit | **PASS** 23 test Products, build và lint các file sửa. |
| Flutter tự động, mock/fixture | **PASS** 23 test tập trung (6 catalog HTTP mock, 13 debounce/đối soát/parser, 1 tra cứu, 3 handoff phiếu). Có EAN-13 sai checksum ở test parser, payload QR có ký tự dành riêng ở test transport, retry lỗi mạng, chi tiết/quay lại, mã lạ, hủy batch và giữ số lượng khi nhiều dòng LOT. |
| Android emulator `medium_phone`, giải mã ảnh | **PASS** ML Kit Android qua `MobileScannerController.analyzeImage` nhận đúng QR `DEMO04-CAFE`, Code 128 `CODE128-06C2` và QR lạ `SYNTHETIC-06C2-UNKNOWN`. Ảnh trắng không trả mã. Các ảnh synthetic chạy qua bộ giải mã thật trên Android. |
| Android emulator `medium_phone`, đóng scanner | **PASS** Hộp thoại dùng camera ảo đang chạy, đóng khi chưa có mã, trả `null` và hiển thị lại màn gọi. |
| Android emulator, quét nhãn qua camera | **BLOCKED** Ảnh trong virtual scene chưa đưa được vào khung quét. Lần thử với nguồn camera video trên AVD sao chép **FAIL** do System UI ANR và APK launch timeout cả sau retry. Chưa có kết quả nhận nhãn dương tính qua camera hoặc kiểm đếm lặp trên camera native. |
| Android vật lý và camera Web | **NOT TESTED** Chưa chạy quét nhãn trên các môi trường này. |

Nguồn kỹ thuật kiểm thử emulator: [Android Emulator camera support](https://developer.android.com/studio/run/emulator-use-camera).

Kiểm tra HTTP Local và Android chạy độc lập. Không gộp kết quả thành một
lượt camera đến database. Dừng ở TASK-06C2. Phần QA tiếp của A07 là quét
nhãn qua camera và đối chiếu hành vi trên thiết bị vật lý.
