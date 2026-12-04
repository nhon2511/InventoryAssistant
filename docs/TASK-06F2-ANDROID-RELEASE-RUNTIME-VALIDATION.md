# TASK-06F2 — Android Release Runtime Validation

04/12/2026 (Asia/Saigon). Baseline `d881710`, cùng source ứng dụng với
`4b00eae` của 06F1. Scope `medium_phone` API 36 x86_64, cùng AVD với
userdata tạm, chế độ read-only và tắt snapshot. Bản đang cài có signer
khác nên được giữ nguyên trong userdata gốc.

## Hai APK và ranh giới kết nối

| Artifact | SHA-256 | Đích |
| --- | --- | --- |
| 06F1 `test-environment/runtime/.env.release06f1/task-06f1-test-signed.apk` | `b62796856d1c2571d889092a18a862992bb30792873da589e2bcf34eb30f836b` | Nest Render HTTPS và Auth Supabase HTTPS production. Chỉ được chạy offline. |
| 06F2 `test-environment/runtime/.env.release06f2/task-06f2-local-test-signed.apk` | `ccfdd379f6f3eac5b2a7e3c5c1ea53d2c2d72790bacdad8bcdc2a6421f9b8f98` | `https://api.wms-qa.example.com:54441` và `https://auth.wms-qa.example.com:54442`, chỉ qua ADB reverse đến TLS loopback. Gateway chuyển tiếp đến Nest Local 3301 và Supabase Local `smartwms-business-e2e-01` 55421. |

APK 06F2 là release R8 với entrypoint tạm gọi entrypoint ứng dụng bình
thường. HTTP client chỉ chấp nhận hai hostname/cổng thử nghiệm, dùng
chứng chỉ từ CA tạm trong đúng tiến trình và giữ xác minh hostname/TLS.
Không đổi trust store Android hoặc thêm bypass xác minh. Build xong đã
hoàn nguyên asset cấu hình và xóa entrypoint tạm. Xác minh chữ ký v2/v3,
public Auth key Local, API HTTPS trong 3 AOT ABI và không thấy đích
production hoặc các mẫu secret đã kiểm. Hai probe HTTPS có xác minh TLS
trả 200. Sai hostname và thiếu CA đều bị từ chối. Chứng chỉ ký APK thử
06F2 có fingerprint SHA-256
`ceed5b80ce0bd096c0b2ce585a1fbe97a884d154ff7b14b984ac19efe57c2eca`.
Bản unsigned cùng build có SHA-256
`2b507cf388c2b1d55ea52a6c7067e0d64d57a5f098e3b7d6cc4f465b1203d598`.
Bản TLS thử đầu chuyển socket TCP trực tiếp khiến kết nối Auth thất bại.
Bộ chuyển tiếp trong bản sau trả socket đã hoàn tất TLS với hostname
thử nghiệm; đăng nhập Local xác nhận lưu lượng qua đúng gateway.

## APK 06F1 chạy offline

**PASS** checksum, chứng chỉ ký thử, cài đặt và cold start. Trước khi
cài, Android ở chế độ máy bay, không có mạng mặc định, tra route IPv4
và IPv6 ra ngoài đều thất bại và chưa có ADB reverse. Màn đăng nhập
hiển thị, bàn phím mở, Android Back đóng bàn phím, Home và mở lại quay
về màn đăng nhập. Logcat theo PID không khớp lỗi nghiêm trọng hoặc
lỗi lớp/plugin đã kiểm. Không đăng nhập. Đã gỡ khỏi userdata tạm trước
khi tạo tunnel Local.

## APK Local

| Hạng mục | Kết quả |
| --- | --- |
| Auth và session | **PASS** Đăng nhập STAFF Local, self-profile và role qua Nest, khôi phục sau force-stop, Home/resume, logout HTTP 204 và mở lại về màn đăng nhập. |
| Điều hướng và loading | **PASS** Mở tổng quan, nhập, xuất, form nháp, trợ lý, tra mã và OCR. Android Back đóng bàn phím ở màn login; tab điều hướng đưa về danh sách phiếu sau khi mở form. Tăng độ trễ có kiểm soát ở tra mã để thấy trạng thái đang tải chuyển sang kết quả. |
| Tồn kho, nhập và xuất | **PASS** Tồn kho và danh sách/form phiếu tải từ Nest/PostgreSQL Local. Smoke đọc và mở form, chưa lưu hoặc hoàn tất giao dịch. |
| AI Assistant | **PASS** Gửi câu synthetic qua parse-intent và query-stock, hai endpoint trả HTTP 200. Nest và PostgreSQL thật trên Local, nhà cung cấp Gemini dùng fixture QA05. **NOT TESTED** Gemini live trong task này. |
| Camera và Barcode | **PASS** Camera lên preview, có client camera trong Android và ứng dụng thực sự dùng quyền CAMERA. Đóng quay về màn tra mã; nhập tay mã synthetic trả sản phẩm Local. **BLOCKED** Kết quả quét QR qua camera. Emulator chấp nhận ảnh synthetic vào virtual scene nhưng ứng dụng chưa phát hiện mã ở lượt thử. |
| OCR | **PASS** Android Photo Picker và ML Kit native đọc từ ảnh synthetic có văn bản tiếng Việt, LOT `AB-123` và HSD `25/12/2027` trên APK đã sửa R8. |
| Voice | **PASS** Runtime hỏi quyền, mở phiên Speech-to-Text, AppOps ghi dùng mic và UI hiện thông báo khi im lặng. **NOT TESTED** Transcript dương tính trong 06F2. Đối chiếu bằng chứng thủ công trên APK debug từ 06E3. |
| Logcat | **PASS** Bản sau sửa không có lỗi reflection, lớp/plugin bị thiếu, fatal hoặc crash/ANR của package trong lượt kiểm native. |

## Sửa lỗi R8 tìm thấy khi chạy

**FAIL trước sửa.** Manifest release khai báo bốn ML Kit
`ComponentRegistrar` được dựng bằng reflection. R8 đã giữ tên lớp nhưng
loại constructor không tham số. Logcat ghi `NoSuchMethodException` cho
`CommonComponentRegistrar`, `BarcodeRegistrar`, `VisionCommonRegistrar`
và `TextRegistrar`. OCR hỏng khi chọn ảnh và camera scanner không lên.

**PASS sau sửa.** Thêm `android/app/proguard-rules.pro` chỉ giữ constructor
công khai không tham số của registrar ML Kit. Flutter thêm file vào
cấu hình release, R8 vẫn chạy. `seeds.txt` xác nhận cả bốn constructor.
Build lại, đăng nhập Local và chạy regression camera/OCR native thành
công. [R8 và constructor gọi bằng reflection](https://developer.android.com/topic/performance/app-optimization/jetpack-keep-annotations)

**DEFERRED — PHYSICAL DEVICE TEST**. Đã cập nhật
[checklist bàn giao](PHYSICAL-DEVICE-TEST-CHECKLIST.md).
Không có đăng nhập hoặc thao tác production. Dừng tại TASK-06F2.
