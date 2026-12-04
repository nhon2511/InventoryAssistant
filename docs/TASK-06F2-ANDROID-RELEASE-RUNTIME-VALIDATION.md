# TASK-06F2 — Android Release Runtime Validation

04/12/2026 (Asia/Saigon). Baseline `d881710`, cùng source ứng dụng với
`4b00eae` của 06F1. Scope `medium_phone` API 36 x86_64, cùng AVD với
userdata tạm, chế độ read-only và tắt snapshot. Bản đang cài có signer
khác nên được giữ nguyên trong userdata gốc.

## Hai APK và ranh giới kết nối

| Artifact | SHA-256 | Đích |
| --- | --- | --- |
| 06F1 `test-environment/runtime/.env.release06f1/task-06f1-test-signed.apk` | `b62796856d1c2571d889092a18a862992bb30792873da589e2bcf34eb30f836b` | Nest Render HTTPS và Auth Supabase HTTPS production. Chỉ được chạy offline. |
| 06F2 `test-environment/runtime/.env.release06f2/task-06f2-local-test-signed.apk` | `1c18b3ee5ba8ec05660ceb386258ae3e445761979a243c19710eee764ee0405b` | `https://api.wms-qa.example.com:54441` và `https://auth.wms-qa.example.com:54442`, chỉ qua ADB reverse đến TLS loopback. Gateway chuyển tiếp đến Nest Local 3301 và Supabase Local `smartwms-business-e2e-01` 55421. |

APK 06F2 là release R8 với entrypoint tạm gọi entrypoint ứng dụng bình
thường. HTTP client chỉ chấp nhận hai hostname/cổng thử nghiệm, dùng
chứng chỉ từ CA tạm trong đúng tiến trình và giữ xác minh hostname/TLS.
Không đổi trust store Android hoặc thêm bypass xác minh. Build xong đã
hoàn nguyên asset cấu hình và xóa entrypoint tạm. Xác minh chữ ký v2/v3,
public Auth key Local, API HTTPS trong 3 AOT ABI và không thấy đích
production hoặc các mẫu secret đã kiểm. Hai probe HTTPS có xác minh TLS
trả 200. Chứng chỉ thử của 06F2 có fingerprint SHA-256
`94ac52655cbc15d2f06e4fecc8713361ca543dd59ed814b7c229c2787595bc39`.

## APK 06F1 chạy offline

**PASS** checksum, chứng chỉ ký thử, cài đặt và cold start. Trước khi
cài, Android ở chế độ máy bay, không có mạng mặc định, tra route IPv4
và IPv6 ra ngoài đều thất bại và chưa có ADB reverse. Màn đăng nhập
hiển thị, bàn phím mở, Android Back đóng bàn phím, Home và mở lại quay
về màn đăng nhập. Logcat theo PID không khớp lỗi nghiêm trọng hoặc
lỗi lớp/plugin đã kiểm. Không đăng nhập. Đã gỡ khỏi userdata tạm trước
khi tạo tunnel Local.

## APK Local

Đang kiểm tra phiên đăng nhập, điều hướng, nghiệp vụ và các tính năng
native trên artifact 06F2.
