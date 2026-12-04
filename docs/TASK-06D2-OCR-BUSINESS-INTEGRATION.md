# TASK-06D2 — OCR Business Integration

04/12/2026 (Asia/Saigon), baseline `27d253e` trên
`codex/production-validation-02`.

## Phạm vi và các thay đổi

- Route `/ocr-scan` trả LOT/HSD đã xem lại cho đúng dòng phiếu nhập khi
  có context `inbound-line`. Màn tra độc lập chỉ xem kết quả. Mã sản phẩm,
  số lượng và vị trí tiếp tục lấy từ form/danh mục. AI Assistant là luồng riêng
  và không nhận văn bản OCR. Không gọi AI live.
- `0269de8`, `60e402c` chỉnh `ocr_text_extractor.dart`: nhận nhãn số lô
  tiếng Việt, nhãn và giá trị khác dòng, chỉ dùng ngày có nhãn HSD/EXP.
  Ngày NSX/MFG và ngày đứng riêng vẫn thấy trong văn bản gốc để người dùng xem.
- `1531a15` chỉnh màn OCR và form nhập. Người dùng sửa tay và xác nhận
  trước khi thay kết quả đã chỉnh. Khi hủy, bỏ ảnh mới và giữ kết quả cũ.
  HSD sai được giữ để sửa nhưng chặn áp dụng. Có thể bỏ riêng trường này để
  đưa LOT vào form. Trường OCR thiếu không ghi đè dữ liệu đang có của dòng.
- `6bb7167` siết DTO tạo nháp để chặn ngày lịch không tồn tại. Ngày
  `2028-02-31` từng lọt validator và có thể bị JavaScript cuộn sang tháng sau.
- `6dcae14` ghi Flutter >=3.47.0 trong pubspec và tài liệu, pin Flutter CI
  3.47.1/Dart 3.13.1. Archive Linux x64 và `flutter pub get --enforce-lockfile`
  đã được kiểm. [Archive SDK](https://docs.flutter.dev/install/archive)

## Bằng chứng

| Môi trường | Trạng thái và kết quả |
| --- | --- |
| Flutter mock/fixture | **PASS** 18 test mục tiêu (11 parser, 6 màn OCR, 1 handoff tới Nest mock). Đã kiểm hủy, nhận diện lại, sửa LOT/HSD, sai định dạng, dữ liệu thiếu, SKU lạ không ghi đè dòng, và chỉ gửi payload khi bấm xác nhận lưu nháp. Analyze các file sửa đạt. |
| NestJS | **PASS** 2 test DTO, lint và build. |
| NestJS/Auth/PostgreSQL Local | **PASS** 24 kiểm tra trên stack `smartwms-business-e2e-01`. Capture payload từ test Flutter, map ID fixture sang hai cặp sản phẩm/vị trí synthetic đã xác minh qua Nest và PostgreSQL, rồi dùng JWT STAFF Local. HSD không tồn tại và số lượng 0 trả 400. Sản phẩm không tồn tại trả 404. Ba request lỗi không sinh phiếu. |
| Lưu nháp có xác nhận | **PASS** Một request hợp lệ trả 201. GET Nest và SQL read-only khớp hai dòng theo product, location, số lượng dự kiến, LOT và HSD đã sửa. Phiếu vẫn `PENDING`, chưa duyệt/hoàn tất, số lượng thực 0. Tồn thực, reservations và ledger giữ nguyên. Giữ lại một phiếu synthetic để đối chiếu. |
| Flutter CI | **PASS** Setup 3.47.1 và cài dependencies. **FAIL** Job tổng còn cùng ba test đã lỗi ở baseline: hai ca lưu phiếu trong `representative_design_test.dart` và một ca số đếm Barcode trong `scanner_navigation_test.dart`. [Baseline](https://github.com/nhon2511/InventoryAssistant/actions/runs/47265037831) · [CI đã pin](https://github.com/nhon2511/InventoryAssistant/actions/runs/47265576553) |
| Nhận diện ảnh native và thiết bị thật | Dùng bằng chứng OCR native từ 06D1. **NOT TESTED** Handoff từ ảnh trên Android/Web runtime trong task này. **DEFERRED — PHYSICAL DEVICE TEST** cho ca điện thoại thật. |

Dừng tại TASK-06D2. [Checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md)
