# TASK-06H1 — Production Client & HTTPS Readiness

03/12/2026 (Asia/Saigon), branch `codex/production-validation-02`, baseline
`9d311ea`. Tiếp nối phần inventory client thực trong [TASK-06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md).

## Cấu hình và bằng chứng

| Hạng mục | Kết quả |
|---|---|
| Flutter Web/Android | Entry chuẩn `lib/main.dart` dùng provider thật. Nest URL từ `NEST_API_BASE_URL`, alias cũ `NESTJS_BASE_URL`. Auth URL và anon/publishable key nằm trong asset `.env`. Release/profile kiểm cả hai URL trước khi khởi tạo Supabase. Debug vẫn hỗ trợ HTTP Local/emulator. |
| Web release cục bộ | Build JavaScript đạt với Render HTTPS và asset Auth HTTPS. Kiểm file biên dịch có API URL dự kiến, không thấy các URL Local/CI đã kiểm. Asset chỉ chứa hai trường công khai, key xác nhận là loại public. Có cảnh báo Wasm từ package image. CI dùng dữ liệu giả cho compile, artifact CI không dùng cutover. |
| Android | Package `com.smartwms.smart_wms`, source version `1.0.0+1`. Cleartext opt-in ở manifest debug. Release dùng cấu hình ký riêng nếu có `android/key.properties`, thiếu cấu hình thì Gradle chọn unsigned. signingReport đạt cả hai trường hợp. Build chuẩn dừng ở R8 do thiếu lớp ML Kit trong plugin OCR, nên chưa kiểm được chữ ký và nội dung APK release. |
| Render HTTPS/CORS | Lượt đầu timeout. Lượt sau HTTPS liveness 200, preflight với origin thử nghiệm trả 204, cho header Authorization và `Access-Control-Allow-Origin: *`. Chưa biết origin Web thực. Repo hỗ trợ `CORS_ORIGINS` phân cách dấu phẩy. Chốt allowlist theo origin thực và kiểm lại trước cutover. |
| Supabase HTTPS | Auth settings của project cấu hình trong candidate trả 200 qua HTTPS với public key. Chưa xác nhận project này khớp cấu hình Render Live. |
| Web/APK đang phân phối | Credential GitHub hiện có trả 404 cho Pages, không có GitHub Release hoặc deployment record trả về. Không thấy APK release được theo dõi trong Git. QA05 có APK debug Local và báo cáo production cũ có Web release chạy từ localhost trỏ Render. Chưa xác minh phiên bản Web đang host, APK đã cài hoặc nguồn phân phối ngoài GitHub. |

[Bootstrap](../lib/bootstrap.dart) · [Nest API client](../lib/core/network/nest_api_client.dart) ·
[Android Gradle](../android/app/build.gradle.kts) · [CORS](../backend/src/config/cors.ts) ·
[Production validation trước đây](PRODUCTION-VALIDATION-02.md) · [QA05](AUTONOMOUS-DEMO-QA-05.md)

Cấu hình build của operator chỉ đưa URL project và anon/publishable key vào
asset frontend. Kiểm asset trước khi đóng gói vì runtime guard không loại bỏ
file đã bundle. Kiểm source SHA, artifact checksum, API/Auth targets và chữ
ký trước khi phân phối. Dùng `android/key.properties` đã được ignore với
`storeFile` (đường tuyệt đối hoặc tương đối với thư mục android), `storePassword`,
`keyAlias` và `keyPassword`. Lấy key qua kênh riêng. Với một APK đã phân phối,
phải xác minh signer tương thích với bản đang cài trước khi thay thế.

## Auth và client legacy

- Auth dùng Supabase SDK để login, lưu/khôi phục session, refresh và sign out.
  Profile chỉ được đọc cho user hiện tại trong luồng Auth rồi lấy role từ
  `/auth/me/role`. Nest đọc access token hiện tại mỗi request, nên refresh
  không cần phát hành lại client. SQL004 giữ self-profile SELECT. Đổi origin
  Web hoặc project Auth có thể yêu cầu đăng nhập lại. Logout thu hồi refresh
  session theo bằng chứng Local, access JWT đã cấp có thể còn hạn đến expiry.
  Target test đã đối chiếu token 401, cấu hình URL, Nest provider và profile.
  Local Auth sessions 15/15 và Playwright 29/29 là bằng chứng trước đó.
  Chưa xác minh refresh/logout từ Web origin production hoặc bản APK phát hành.
  [Auth datasource](../lib/features/auth/data/datasources/auth_remote_datasource.dart) ·
  [Client cutover regression](CLIENT-CUTOVER-04.md)
- Inbound/outbound legacy trong repo còn SELECT phiếu/dòng phiếu. Reports cũ
  còn đọc catalog/stock, Realtime adapter cũ còn trong source. Router chính dùng
  Nest và giữ Supabase Auth/self-profile theo thiết kế. Khi lập danh sách bản
  đang chạy cần kiểm cả tab/cache, APK cũ, script/integration và consumer
  Direct DML hoặc legacy RPC. Không dùng kết quả kiểm source để xác nhận mọi
  client đã cài bản mới. [Phân loại từ TASK-06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md)

## Cutover và rollback tương thích SQL004

1. Owner xác nhận backend Live SHA, Auth cùng project, Web origin chính thức
   và CORS allowlist dự kiến. Xác nhận HTTPS và preflight từ đúng origin, sau đó
   kiểm role và đọc/ghi phiếu qua Nest trên môi trường thử nghiệm có phạm vi
   đã duyệt.
2. Chọn bundle Web và APK đã ký theo SHA/checksum. Kiểm login, self-profile,
   refresh, logout, route bảo vệ và các request phiếu chỉ qua Nest. Thay asset
   Web theo phiên bản, xác nhận cache/tab cũ tải bản mới. Với APK kiểm đường
   nâng cấp, versionCode, signer và máy đại diện. Cập nhật hoặc cách ly
   integration còn phụ thuộc Direct API. Owner xác nhận danh sách này trước kỳ
   duyệt SQL004 riêng.
3. Giữ một artifact rollback dùng Nest cho nghiệp vụ, cùng Auth project và
   tương thích backend. Web có thể chuyển về bundle đó và làm mới cache.
   Nếu Android không cho cài versionCode thấp hơn, chủ kênh phát hành chuẩn bị
   bản mã rollback với versionCode cao hơn và signer tương thích. Sau SQL004,
   ưu tiên sửa tiếp trên artifact tương thích hoặc maintenance với client cũ.
   Không rollback sang build Direct DML/RPC hay mở lại quyền rộng.

**Owner cần cung cấp** origin/URL Web chính thức và build SHA đang host, cơ chế
cache và bản rollback khả dụng, kênh APK và thông tin versionCode/versionName/
SHA256/cert fingerprint của bản đang dùng, cùng danh sách integration có người
phụ trách và loại Supabase API đang gọi. Cần xác nhận Auth project và allowlist
CORS dự kiến bằng dữ liệu không chứa secret.

TASK-06H1 kết thúc tại checkpoint readiness. Production cutover còn chờ
inventory, CORS theo origin thực và nghiệm thu artifact đang phân phối.
Android còn blocker tạo APK release. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
