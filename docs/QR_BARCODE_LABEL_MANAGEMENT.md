# QR & Barcode Label Management — Audit, Contract & Delivery Guide

Tài liệu kỹ thuật và nghiệm thu cho hệ thống sinh mã QR, Barcode, xuất ảnh PNG, in nhãn PDF (đơn, hàng loạt A4, nhãn nhiệt 100×150 mm) và tích hợp quy trình kho khép kín trong dự án **InventoryAssistant (Smart WMS)**.

---

## 1. Audit chức năng trước triển khai (TASK-QR-02)

### 1.1. Bảng đánh giá năng lực trước triển khai (Baseline tại `49fbb02`)

| Chức năng | Trạng thái trước | Source code ban đầu | Test evidence (Baseline) | Công việc đã bổ sung |
|---|---|---|---|---|
| Tự cấp chuỗi mã định danh nội bộ | **MISSING** | Chưa có generator ở Flutter hoặc Backend. | Chưa có | Bổ sung `InternalCodeGenerator` và nút tạo mã tự động trong `InventoryEditDialog` (không ghi đè mã có sẵn). |
| Sinh ảnh QR Code (Widget & PNG) | **MISSING** | `barcode: 2.2.9` mới chỉ nằm gián tiếp qua `pdf`. | Chưa có | Bổ sung `QrCodeView`, `BarcodeCanvasPainter`, `LabelPngExporter.renderQrPng`. |
| Sinh ảnh Barcode 1D (Widget & PNG) | **MISSING** | Chưa có widget hiển thị Code 128 / EAN-13 / EAN-8. | Chưa có | Bổ sung `BarcodeView` và `LabelPngExporter.renderBarcodePng` kiểm tra chặt checksum. |
| Quét mã bằng camera | **VERIFIED** (emulator/mock) / **NOT_VERIFIED** (vật lý) | `ScannerCameraSession`, `CameraScanDialog`, `BatchScanScreen`, `PickVerifyScreen`. | `scanner_camera_session_test.dart`, `scanner_navigation_test.dart`, `order_batch_scan_test.dart` PASS. | Giữ nguyên camera session hiện tại; tích hợp thêm quét vị trí vào phiếu nhập/xuất và kiểm kê. |
| Phân loại định dạng & validate mã | **PARTIAL** | `BarcodeParser.detectFormat` và `isValidEan13`. | `barcode_parser_test.dart` PASS. | Bổ sung `isValidEan8`, `canEncodeCode128`, `validateQrPayload`, `resolveRenderSymbology`. |
| Tra cứu sản phẩm theo mã | **VERIFIED** | `GET /api/v1/products/lookup/barcode?code=...`, `BarcodeLookupScreen`. | `nest_catalog_datasource_test.dart`, `barcode_lookup_test.dart`, `products.service.spec.ts` PASS. | Giữ nguyên contract table-scoped backend; bổ sung phát hiện `BarcodeLookupAmbiguous` khi quét tại Scanner. |
| Tra cứu vị trí kho theo mã | **PARTIAL** | `GET /api/v1/locations/:id` nhận UUID hoặc `locationBarcode`, chưa có `/lookup/barcode` và chưa hỗ trợ trên `BarcodeLookupScreen`. | `locations.service.spec.ts` PASS. | Thêm `GET /api/v1/locations/lookup/barcode?code=...`, `ReadInventoryUseCase.lookupAny()`, cảnh báo trùng mã và tra vị trí ở Lookup/Order/Stocktake. |
| Tải ảnh QR/Barcode (PNG) | **MISSING** | Chưa có xuất PNG nhãn. | Chưa có | Bổ sung `LabelPngExporter` + `label_file_saver` (tải trực tiếp trên Web, Share sheet trên Mobile). |
| In nhãn sản phẩm & vị trí (PDF đơn, A4, nhiệt) | **MISSING** | Mới có `ReportExporter` xuất báo cáo PDF/Excel. | `reports_test.dart` PASS cho báo cáo. | Bổ sung `LabelPdfGenerator`, `LabelPrintService`, `LabelPreviewDialog`, `BatchLabelPrintDialog` hỗ trợ nhãn đơn, A4 (8 nhãn/trang) và nhiệt 100×150 mm. |
| Tích hợp UI Sản phẩm & Vị trí (Mobile & Web Admin) | **PARTIAL** | `ProductListScreen`, `ProductDetailScreen`, `LocationListScreen`, `InventoryEditDialog`. | `frontend_widgets_test.dart`, `representative_design_test.dart` PASS. | Tích hợp xem QR/Barcode, sao chép mã, tải PNG, in nhãn đơn và chọn nhiều dòng in nhãn hàng loạt. |
| Nghiệp vụ Nhập / Xuất / Kiểm kê với QR | **PARTIAL** | Nhập/xuất có `batch-scan` sản phẩm; `StocktakeScreen` chọn từ dropdown. | `warehouse_workflows_test.dart`, `stocktake_test.dart` PASS. | Bổ sung quét vị trí ở `OrderFormScreen`, quét vị trí/sản phẩm + hiển thị chênh lệch ở `StocktakeScreen`, và test khép kín + RBAC. |

---

## 2. Kiến trúc & thành phần đã triển khai

### 2.1. Luồng xử lý theo Clean Architecture

```text
Product / Location / Scanner / Stocktake UI
  ├── Core Utils & Shared Widgets:
  │     ├── lib/core/utils/barcode_parser.dart (EAN-13, EAN-8, Code 128, QR payload validation)
  │     ├── lib/core/utils/internal_code_generator.dart (PRD-..., LOC-...)
  │     ├── lib/core/widgets/barcode_canvas_painter.dart (shared pure-black/white quiet-zone painter)
  │     ├── lib/core/widgets/qr_code_view.dart
  │     └── lib/core/widgets/barcode_view.dart
  ├── Labels Feature (lib/features/labels/):
  │     ├── domain/entities/label_item.dart (LabelItem, BatchLabelEntry, LabelCodeMode, LabelPaperFormat)
  │     ├── presentation/services/label_png_exporter.dart (off-grid PNG rasterizer via dart:ui)
  │     ├── presentation/services/label_file_saver*.dart (Web Blob download / Mobile share_plus)
  │     ├── presentation/services/label_pdf_generator.dart (Single 105x148mm, A4 2x4 grid, Thermal 100x150mm)
  │     ├── presentation/services/label_print_service.dart (Printing.layoutPdf / sharePdf + error handling)
  │     └── presentation/widgets/{label_preview_dialog.dart, batch_label_print_dialog.dart}
  ├── Catalog & Lookup Integration:
  │     ├── ProductDetailScreen, ProductListScreen, LocationListScreen, InventoryEditDialog
  │     ├── BarcodeLookupScreen (unified Product + Location + Ambiguous detection via ReadInventoryUseCase.lookupAny)
  │     ├── OrderFormScreen (quét mã vị trí từng dòng)
  │     └── StocktakeScreen (quét mã vị trí/sản phẩm + tính chênh lệch trước khi lưu)
  └── Backend (NestJS):
        └── GET /api/v1/locations/lookup/barcode?code=... (giữ nguyên tính duy nhất theo từng bảng để tương thích API & E2E)
```

### 2.2. Dependencies (TASK-QR-06)

- `barcode: ^2.2.9` (chuyển từ transitive của `pdf` sang direct dependency — không phát sinh xung đột hay nâng cấp ngoài ý muốn).
- `image: ^4.3.0` (`dev_dependencies`, đã có sẵn ở lockfile — dùng kiểm chứng pixel và PNG header).
- `zxing2: ^0.2.3` (`dev_dependencies`, resolved `0.2.4` — bộ giải mã QR độc lập trong automated round-trip test `TASK-QR-19`).
- Tái sử dụng `pdf`, `printing`, `share_plus`, `web`, `mobile_scanner` và `assets/fonts/Roboto-Regular.ttf` hiện có.

---

## 3. QR / Barcode Payload Contract (TASK-QR-04)

1. **Product QR Payload**: Chính xác bằng `product.barcode` (ví dụ `893000000001`, `8934563118020`, `PRD-20261209-A1B2C3`).
2. **Location QR Payload**: Chính xác bằng `location.locationBarcode` (ví dụ `LOC-A010101`).
3. **Nguyên tắc bất biến**:
   - Không bọc URL, JSON hoặc thêm tiền tố lạ vào QR payload.
   - Không nhầm `sku` với `barcode`; giữ nguyên số `0` ở đầu mã (`000123456789`).
   - Không nhúng tồn kho động vào QR payload.
   - Độ dài hợp lệ: `1..200` ký tự sau `trim()`.
4. **Quy tắc chọn Barcode 1D**:
   - **EAN-13**: Chỉ khi đủ 13 chữ số và `BarcodeParser.isValidEan13` đúng checksum.
   - **EAN-8**: Chỉ khi đủ 8 chữ số và `BarcodeParser.isValidEan8` đúng checksum.
   - **Code 128**: Các mã chữ/số ASCII in được (`0x20..0x7E`, tối đa 80 ký tự), bao gồm mã nội bộ `PRD-...`, `LOC-...` và mã 12 số `893000000001`.
   - Mã không thỏa điều kiện 1D (ví dụ EAN-13 sai checksum hoặc ký tự Unicode) bị từ chối vẽ 1D và hướng dẫn dùng QR Code.
5. **Chống nhận diện nhầm giữa sản phẩm và vị trí**: Backend duy trì ràng buộc duy nhất theo từng bảng (`products.barcode` và `locations.location_barcode`) để giữ nguyên API contract và các bộ E2E hiện có; `InternalCodeGenerator` tách biệt tiền tố `PRD-` / `LOC-` và loại trừ mã đã có ở cả hai danh mục khi sinh mã mới; `ReadInventoryUseCase.lookupAny`, `BarcodeLookupScreen` và `StocktakeScreen` phát hiện và cảnh báo `BarcodeLookupAmbiguous` nếu hai bảng có mã trùng nhau thay vì tự động chọn nhầm đối tượng.

---

## 4. Hướng dẫn sử dụng (Mobile, Web Admin & In nhãn)

### 4.1. Cấp mã định danh tự động (ADMIN / MANAGER)

- Khi tạo mới sản phẩm hoặc vị trí trong `InventoryEditDialog`, nhấn biểu tượng **✨ (`Tạo mã nội bộ tự động`)** ở ô mã vạch để sinh mã duy nhất (`PRD-...` hoặc `LOC-<Zone>-<Aisle>-<Rack>-<Bin>`).
- Nếu ô mã đã có giá trị (ví dụ mã vạch nhà sản xuất), hệ thống **không ghi đè**.

### 4.2. Mobile App (< 1000px)

- **Xem & in nhãn sản phẩm**: Mở *Hàng hóa → Sản phẩm → chọn sản phẩm* để xem khối **Mã QR & Nhãn sản phẩm**, nhấn *Sao chép mã*, *Tải PNG* (chia sẻ/lưu qua OS share sheet) hoặc *In nhãn*.
- **Xem & in nhãn vị trí**: Mở *Khác → Vị trí kho*, chạm vào vị trí hoặc nút mã QR để mở hộp thoại xem trước nhãn với đầy đủ Khu / Dãy / Kệ / Ô / Sức chứa.
- **In nhãn hàng loạt**: Trên màn hình danh sách Sản phẩm hoặc Vị trí, nhấn *In nhãn hàng loạt*, tích chọn các dòng cần in, chọn số bản in và nhấn *Tải / Chia sẻ PDF* hoặc *In hàng loạt*.
- **Quét mã trong nghiệp vụ**:
  - *Tra mã hàng* (`/barcode-lookup`): hỗ trợ quét hoặc nhập cả mã sản phẩm lẫn mã vị trí.
  - *Tạo phiếu nhập/xuất*: nút *Quét mã* nhập nhiều sản phẩm; biểu tượng máy quét cạnh ô *Vị trí* giúp chọn nhanh vị trí từng dòng.
  - *Kiểm kê* (`/stocktake`): nhập hoặc quét mã vị trí để lọc tồn kho tại kệ, hoặc quét mã sản phẩm để chọn nhanh dòng tồn cần đếm.

### 4.3. Web Admin (≥ 1000px)

- Giao diện sidebar cố định bên trái cung cấp đầy đủ các chức năng trên ở bố cục rộng (Product detail, Product list, Location list, Order form, Stocktake).
- Khi nhấn *Tải PNG QR* hoặc *Tải PNG Barcode* trên Web Admin, trình duyệt tải trực tiếp file `.png` (`qr_product_<SKU>_<CODE>.png`, `barcode_location_<CODE>.png`) mà không cần gọi API bên ngoài.
- Khi chọn *In nhãn* hoặc *Tải / Chia sẻ PDF*, hỗ trợ 3 khổ:
  1. **Nhãn chuẩn đơn (`105 × 148 mm`)**
  2. **Khổ A4 nhiều nhãn (`2 × 4 = 8 nhãn/trang`)** với tự động phân trang theo số bản in của từng nhãn.
  3. **Nhãn nhiệt (`100 × 150 mm`)** chuẩn PDF từng trang 100 × 150 mm.

---

## 5. Kịch bản Demo chuẩn

1. **Đăng nhập** với tài khoản `MANAGER` (hoặc trên Preview Mode bằng `manager@preview.local`).
2. **Tạo vị trí & sản phẩm**:
   - Vào *Vị trí lưu trữ → Thêm*, nhập Khu `Z`, Dãy `09`, Kệ `01`, Ô `01`, nhấn biểu tượng `✨` tạo `LOC-Z-09-01-01` → *Lưu*.
   - Vào *Sản phẩm → Thêm*, nhập Tên, SKU `DEMO-QR`, đơn vị `cái`, nhấn `✨` tạo `PRD-DEMOQR-...` → *Lưu*.
3. **Sinh & In nhãn**:
   - Mở chi tiết sản phẩm → kiểm tra QR + Code 128 → nhấn *Tải PNG* hoặc *In nhãn* (chọn khổ chuẩn hoặc nhiệt 100×150 mm).
   - Quay lại danh sách Sản phẩm / Vị trí → nhấn *In nhãn hàng loạt* → chọn nhiều mục, chỉnh số lượng bản → xuất PDF khổ A4.
4. **Quét mã & Nhập kho**:
   - Dùng *Tra mã hàng* quét/nhập mã sản phẩm và mã vị trí → xác nhận tồn kho chưa tăng khi chỉ quét.
   - Tạo phiếu nhập 100 đơn vị (quét mã sản phẩm + quét mã vị trí) → *MANAGER/ADMIN* phê duyệt → người tạo xác nhận hoàn tất → tồn kho tăng `+100` và ghi stock ledger.
5. **Xuất kho**:
   - Tạo phiếu xuất 30 đơn vị → duyệt → hoàn tất → tồn còn `70`. Thử xuất `75` (> 70) → bị chặn.
6. **Kiểm kê**:
   - Mở *Báo cáo → Kiểm kê & lịch sử* → quét mã vị trí `LOC-Z-09-01-01` → nhập thực tế `68` → hệ thống hiển thị `Chênh lệch: -2`, ghi lý do và lưu kiểm kê.

---

## 6. Kết quả kiểm thử (Regression & Acceptance)

| Hạng mục kiểm thử | Kết quả | Chi tiết bằng chứng |
|---|---|---|
| `dart format --output=none --set-exit-if-changed` | **PASS** | 37 files kiểm tra, 0 thay đổi. |
| `flutter analyze` | **PASS** | 0 issues. |
| `flutter test` (Full suite) | **PASS** | 278 passed, 1 pre-existing skip (`async_panel_auth_test` / baseline), 0 failed. |
| Round-trip QR PNG + ZXing decoder (`qr_roundtrip_test.dart`) | **PASS** | 3/3 groups PASS (numeric, alphanumeric, leading zeros `000123456789`/`0012345678905`, location, missing, empty, oversized, duplicate collision). |
| E2E QR Inbound / Outbound / Stocktake / RBAC (`qr_warehouse_workflow_test.dart`) | **PASS** | 2/2 tests PASS trên `PreviewRepository` + in-memory stock/ledger. |
| `flutter build web` | **PASS** | `Built build\web` (87.6s). |
| `flutter build web -t lib/main_preview.dart` | **PASS** | `Built build\web` (91.2s). |
| `flutter build apk --debug` | **PASS** | `Built build\app\outputs\flutter-apk\app-debug.apk` (152.9s). |
| Backend `npm --prefix backend run lint` | **PASS** | 0 errors. |
| Backend `npm --prefix backend test` | **PASS** | 43 files, 278 tests passed (gồm `locations.service.spec.ts`, `locations.controller.spec.ts`, `products.service.spec.ts`). |
| Backend `npm --prefix backend run build` | **PASS** | Compile thành công. |
| Quét camera trên thiết bị vật lý (`TASK-QR-24`) | **NOT_VERIFIED / BLOCKED** | Không có điện thoại vật lý gắn vào môi trường chạy test. |
| In nhãn thực tế trên máy in A4 / máy in nhiệt (`TASK-QR-24`, `TASK-QR-18`) | **NOT_VERIFIED / BLOCKED** | Không có máy in vật lý; mới xác minh tạo đúng PDF vector khổ A4 và 100×150 mm. |

---

## 7. Giới hạn hiện tại & Lưu ý triển khai

- Backend trên Render **chưa được deploy lại** trong phạm vi nhiệm vụ này; endpoint mới `GET /api/v1/locations/lookup/barcode?code=...` chỉ hoạt động khi backend nhánh này được build/deploy.
- Mẫu nhãn nhiệt `100 × 150 mm` đã xuất đúng kích thước trang PDF (`100 * mm × 150 * mm`), chưa kiểm chứng trên máy in nhiệt vật lý hay driver ESC/POS/ZPL chuyên dụng.
- Quét camera qua ống kính vật lý từ màn hình Web Admin sang Flutter Mobile chưa kiểm chứng phần cứng (`NOT_VERIFIED`).

---

## 8. Danh sách commit trên `feature/qr-barcode-label-printing`

- `b3162ab` — `docs(qr): document barcode capability audit and payload contract`
- `f4e6549` — `build(qr): declare barcode dependency and test decoder`
- `937c253` — `feat(backend): add location barcode lookup and cross-entity conflict guard`
- `98a3c05` — `feat(qr): add identifier validation, internal code generator, and unified lookup`
- `450b180` — `feat(qr): implement shared QR code painter and widget`
- `0987133` — `feat(barcode): implement shared barcode widget with symbology validation`
- `7b4f4f8` — `feat(labels): implement label domain models and PNG export`
- `20fdf75` — `feat(labels): implement single, A4 batch, and thermal 100x150mm label PDF generator`
- `f4269c8` — `feat(labels): add single and batch label preview and printing dialogs`
- `a53a7a4` — `feat(products): integrate QR display, PNG export, and batch label printing`
- `c4c3c29` — `feat(locations): integrate location QR display, lookup, and batch label printing`
- `5b30df3` — `feat(scanner): support location QR lookup in barcode lookup, orders, and stocktake`
- `bbce5a2` — `test(qr): verify generated QR and barcode PNG round-trip with independent decoder`
- `74a1549` — `test(workflows): verify QR end-to-end inbound, outbound, stocktake, and RBAC`
- `92f22a8` — `docs(qr): finalize usage guide, demo script, and acceptance evidence`
- Commit bản vá tương thích CI kế tiếp — `fix(backend): keep product and location barcode uniqueness table-scoped for API compatibility`
