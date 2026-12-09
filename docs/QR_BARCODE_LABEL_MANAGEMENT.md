# QR & Barcode Label Management — Audit, Contract & Delivery Guide

Tài liệu kỹ thuật và nghiệm thu cho hệ thống sinh mã QR, Barcode, xuất ảnh PNG, in nhãn PDF (đơn, hàng loạt A4, nhãn nhiệt 100×150 mm) và tích hợp quy trình kho khép kín trong dự án **InventoryAssistant (Smart WMS)**.

---

## 1. Audit chức năng trước triển khai (TASK-QR-02)

### 1.1. Bảng đánh giá năng lực hiện tại (Baseline tại `49fbb02`)

| Chức năng | Trạng thái | Source code hiện có | Test evidence (Baseline) | Công việc còn thiếu |
|---|---|---|---|---|
| Tự cấp chuỗi mã định danh nội bộ | **MISSING** | Chưa có generator ở Flutter (`lib/core/utils/`) hoặc Backend (`backend/src/`). `InventoryEditDialog` chỉ nhập tay `barcode` / `locationBarcode`. | Chưa có | Bổ sung `InternalCodeGenerator` cho Product/Location chưa có mã (không ghi đè mã hiện có, không sinh GTIN giả), tích hợp nút tạo mã vào `InventoryEditDialog`. |
| Sinh ảnh QR Code (Widget & PNG) | **MISSING** | Chưa có widget hoặc service sinh QR. `barcode: 2.2.9` chỉ tồn tại gián tiếp qua `pdf` trong `pubspec.lock`. | Chưa có | Khai báo `barcode`, xây dựng `QrCodeView`, `BarcodeCanvasPainter`, và `LabelPngExporter`. |
| Sinh ảnh Barcode 1D (Widget & PNG) | **MISSING** | Chưa có widget hiển thị Code 128 / EAN-13 / EAN-8. | Chưa có | Xây dựng `BarcodeView` kiểm tra chặt checksum EAN-13/EAN-8 và khả năng mã hóa Code 128 (không vẽ mã lỗi). |
| Quét mã bằng camera | **VERIFIED** (emulator/mock) / **NOT_VERIFIED** (vật lý) | `lib/core/widgets/scanner_camera_session.dart`, `lib/features/inbound/presentation/widgets/camera_scan_dialog.dart`, `batch_scan_screen.dart`, `pick_verify_screen.dart`. | `scanner_camera_session_test.dart`, `scanner_navigation_test.dart`, `order_batch_scan_test.dart` PASS; TASK-06C2 PASS `analyzeImage` trên Android emulator. Camera vật lý chưa test. | Giữ nguyên kiến trúc camera session hiện tại; kiểm chứng thiết bị thật nếu có phần cứng. |
| Phân loại định dạng & validate mã | **PARTIAL** | `lib/core/utils/barcode_parser.dart` có `detectFormat` (EAN-13, EAN-8, Code 128, QR) và `isValidEan13`. | `test/core/utils/barcode_parser_test.dart` PASS. | Bổ sung `isValidEan8`, `canEncodeCode128`, `validateQrPayload` (trống, quá dài, giữ số 0 đầu) và `resolveRenderSymbology`. |
| Tra cứu sản phẩm theo mã | **VERIFIED** | `GET /api/v1/products/lookup/barcode?code=...` (`products.controller.ts`), `NestCatalogDataSource.productByBarcode`, `GetProductByBarcodeUseCase`, `BarcodeLookupScreen`. | `nest_catalog_datasource_test.dart`, `barcode_lookup_test.dart`, `products.service.spec.ts` PASS. | Thêm guard chống trùng `barcode` với `locationBarcode` ở Backend & Preview. |
| Tra cứu vị trí kho theo mã | **PARTIAL** | `GET /api/v1/locations/:id` nhận UUID hoặc `locationBarcode` (`locations.controller.ts`), `NestCatalogDataSource.location`. Chưa có query endpoint `/lookup/barcode` và chưa tích hợp vào `BarcodeLookupScreen`, `OrderFormScreen`, `StocktakeScreen`. | `locations.service.spec.ts`, `nest_catalog_datasource_test.dart` PASS cho `GET /api/v1/locations/:id`. | Thêm `GET /api/v1/locations/lookup/barcode?code=...`, `lookupAny()` phát hiện trùng mã sản phẩm/vị trí, tích hợp quét vị trí vào Lookup/Order/Stocktake. |
| Tải ảnh QR/Barcode (PNG) | **MISSING** | `Share.shareXFiles` và `package:web` đã dùng ở `ReportExporter` / `image_ocr_platform_web.dart`, chưa có cho nhãn QR/Barcode. | Chưa có | Tạo `LabelPngExporter` + `label_file_saver` đa nền tảng (Web Blob download / Mobile share sheet). |
| In nhãn sản phẩm & vị trí (PDF đơn, A4, nhiệt) | **MISSING** | `lib/features/reports/presentation/services/report_exporter.dart` có mẫu `pw.Document` + `assets/fonts/Roboto-Regular.ttf` + `Printing.layoutPdf` / `Printing.sharePdf`. Chưa có PDF nhãn. | `test/frontend/reports_test.dart` PASS cho báo cáo kho. | Tạo `LabelPdfGenerator`, `LabelPrintService`, `LabelPreviewDialog`, `BatchLabelPrintDialog` cho sản phẩm, vị trí, A4 nhiều nhãn và 100×150 mm. |
| Tích hợp UI Sản phẩm & Vị trí (Mobile & Web Admin) | **PARTIAL** | `ProductListScreen`, `ProductDetailScreen`, `LocationListScreen`, `InventoryEditDialog` dùng chung responsive layout (`MainShell` ≥1000px sidebar, <1000px bottom nav). | `frontend_widgets_test.dart`, `representative_design_test.dart` PASS. | Bổ sung hiển thị QR/Barcode, sao chép mã, tải PNG, in nhãn đơn và chọn nhiều dòng in nhãn hàng loạt trên Product & Location screens. |
| Nghiệp vụ Nhập / Xuất / Kiểm kê với QR | **PARTIAL** | Nhập/xuất có `batch-scan` và `ApplyOrderScan` theo mã sản phẩm; `StocktakeScreen` chọn từ dropdown. | `warehouse_workflows_test.dart`, `apply_order_scan_test.dart`, `stocktake_test.dart` PASS. | Bổ sung quét vị trí trên `OrderFormScreen`, quét vị trí/sản phẩm trên `StocktakeScreen`, và test end-to-end QR → Giao dịch → Ledger. |

### 1.2. Hiện trạng kiến trúc dữ liệu & API liên quan

- **Product**: `lib/features/inventory/domain/entities/product.dart`, `ProductModel`, `backend/prisma/schema.prisma` (`products`: `sku @unique`, `barcode @unique`), `backend/src/products/`. Không tự sinh mã.
- **Location**: `lib/features/inventory/domain/entities/location.dart`, `LocationModel`, `backend/prisma/schema.prisma` (`locations`: `zone_code`, `aisle_code`, `rack_code`, `bin_code`, `location_barcode @unique`, `max_capacity_kg`), `backend/src/locations/`. Không tự sinh mã; phân cấp `Zone-Aisle-Rack-Bin` (`displayLabel`).
- **Preview Mode**: `lib/core/preview/preview_repository.dart` và `lib/main_preview.dart` có dữ liệu mẫu gồm `893000000001`..`893000000004` (sản phẩm) và `LOC-A010101`, `LOC-B010201` (vị trí).

---

## 2. QR / Barcode Payload Contract (TASK-QR-04)

### 2.1. Quy tắc payload

1. **Product QR Payload**: Chính xác bằng `product.barcode` (ví dụ: `893000000001`, `8934563118020`, `PRD-20261209-A1B2C3`).
2. **Location QR Payload**: Chính xác bằng `location.locationBarcode` (ví dụ: `LOC-A010101`).
3. **Bất biến**:
   - Không tự ý bọc URL, JSON, hoặc thêm tiền tố vào payload khi sinh QR/Barcode.
   - Không nhầm `product.sku` với `product.barcode`.
   - Không loại bỏ các chữ số `0` ở đầu mã (ví dụ `000123456789` giữ nguyên `000123456789`).
   - Không đưa tồn kho động vào QR payload.
   - Giới hạn độ dài hợp lệ: không rỗng sau `trim()`, tối đa `200` ký tự (khớp DTO `ProductBarcodeQueryDto`).

### 2.2. Quy tắc chọn định dạng Barcode 1D & QR

| Định dạng | Điều kiện áp dụng | Ghi chú |
|---|---|---|
| **QR Code** | Mọi mã định danh hợp lệ (1–200 ký tự, không chỉ toàn khoảng trắng). | ISO/IEC 18004, mức sửa lỗi Medium (`M`), vùng trắng (quiet zone) tối thiểu xung quanh ma trận. |
| **EAN-13** | Đúng 13 chữ số (`^\d{13}$`) **và** `BarcodeParser.isValidEan13(code) == true`. | Không dùng EAN-13 cho mã sai checksum hoặc độ dài khác 13 (như `893000000001` gồm 12 số). |
| **EAN-8** | Đúng 8 chữ số (`^\d{8}$`) **và** `BarcodeParser.isValidEan8(code) == true`. | Kiểm tra checksum chuẩn GS1. |
| **Code 128** | Mã chữ/số ASCII in được (`0x20..0x7E`), dài 1–80 ký tự (không khớp EAN-13/EAN-8 hợp lệ). | Ưu tiên cho mã nội bộ (`PRD-...`, `LOC-...`) và mã số 12 ký tự nội bộ. |

### 2.3. Chống trùng mã liên bảng & định danh đối tượng

- `product.barcode` và `location.locationBarcode` phải phân biệt duy nhất trên toàn hệ thống.
- Backend (`ProductsService`, `LocationsService`) và `PreviewRepository` từ chối tạo/sửa nếu mã bị trùng giữa Product và Location (`409 Conflict`).
- `ReadInventoryUseCase.lookupAny(code)` kiểm tra cả sản phẩm và vị trí; nếu phát hiện trùng cả hai, trả về trạng thái `BarcodeLookupAmbiguous` và cảnh báo người dùng thay vì chọn nhầm đối tượng.

### 2.4. Quy tắc tự cấp mã nội bộ (TASK-QR-05)

- Không bao giờ tự động ghi đè mã hiện có hoặc mã nhà sản xuất.
- Chỉ hỗ trợ gợi ý/tạo mã khi người dùng chủ động nhấn tạo mã lúc thêm mới hoặc khi trường mã đang trống:
  - Sản phẩm: `PRD-<YYYYMMDD>-<6HEX>` (hoặc `PRD-<SKU_CLEAN>-<4HEX>`), không giả mạo tiền tố GTIN/EAN thương mại (`893...`).
  - Vị trí: `LOC-<ZONE><AISLE><RACK><BIN>` (chuẩn hóa chữ hoa/số, tự thêm hậu tố `-02`, `-03` nếu đã tồn tại trong danh mục đang tải).
