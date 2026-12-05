# TASK-06K — Internal Production Client Cutover

05/12/2026 (Asia/Saigon). Nghiệm thu client tại Web Local và `medium_phone`.

## Baseline và phạm vi

- Worktree validation sạch tại `ff5555b`, khớp remote branch. `origin/main` ở SHA duyệt `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Diff của toàn repo giữa hai SHA chỉ gồm tài liệu. Build dùng source app và lockfile giống hệt main.
- Live SHA `9caf4fe` theo bằng chứng Render Dashboard đã được Owner xác nhận ở 06J2. OpenAPI Live mới kiểm có route barcode Nest và đã gỡ route AI legacy. Health `200/ok` và readiness `200/ready`, database connected. HTTP công khai không có trường Git SHA. Một lượt probe đầu không nhận được phản hồi, lượt đối chứng sau thành công.
- Hồ sơ private 06J2 có hai phiếu và mốc giữ đến **00:25:33 ngày 12/12/2026 (GMT+7)**. Ca 06K còn trong hạn. Chỉ dùng dữ liệu test đã được duyệt và kiểm tra nghiệp vụ đọc. [06J2](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md)

## Web và APK Release

**PASS** hai build release với `NEST_API_BASE_URL=https://smart-wms-api.onrender.com`. Asset Auth chỉ chứa URL HTTPS cùng project production đã duyệt và Supabase publishable key. APK có đúng API HTTPS trong AOT cả ba ABI, Web có đúng đích trong JavaScript release. Kiểm các mẫu secret trong entry đã kiểm không có kết quả. Git bỏ qua thư mục artifact `test-environment/runtime/.env.release06k/`.

| Artifact | Kích thước | SHA-256 |
| --- | ---: | --- |
| `task-06k-web-release.zip` | 15.460.456 bytes | `1b2ed56f0e445822d831bbfc99fc7215b9e487a6bc82ecc43c8e02fadbffb0df` |
| `task-06k-unsigned.apk` | 117.456.791 bytes | `c709e1475b0a6fdf14cea61b5ab02284249471c2c264cc91ef6975eeb510cd84` |
| `task-06k-test-signed.apk` | 117.500.274 bytes | `986b9e6e6d640c117b16093c873ef4c89a1ed478015f89144abc989095537ce4` |

- Package `com.smartwms.smart_wms`, version `1.0.0+1`, min SDK 24, target 36, compile 37. Engine và AOT có đủ `armeabi-v7a`, `arm64-v8a` và `x86_64`. Manifest không bật debuggable, cleartext hoặc network override. Quyền gồm INTERNET, CAMERA, RECORD_AUDIO, FLASHLIGHT, ACCESS_NETWORK_STATE và quyền dynamic receiver của app.
- R8 `seeds.txt` xác nhận bốn constructor registrar ML Kit từ fix 06F2. APK ký thử RSA 2048, một signer, chữ ký v2/v3 đạt. Fingerprint cert SHA-256 `aa588c354cdc2d1e507702de9d31451321fa1d949a5230c9e99f0649f61a4153`. Zipalign 16 KiB đạt và nội dung entry ứng dụng khớp bản unsigned. Khóa ký thử dùng một lần đã xóa, artifact dành cho nghiệm thu nội bộ. [06F2](TASK-06F2-ANDROID-RELEASE-RUNTIME-VALIDATION.md)

## Nghiệm thu runtime

| Ca | Web Local | Android `medium_phone` |
| --- | --- | --- |
| Cài và khởi động | **PASS** Bundle release trên `http://127.0.0.1:8765` | **PASS** APK v2/v3, cold start 2.385 ms trên phiên AVD dùng userdata tạm. Không có crash của app trong crash buffer đã kiểm. |
| Login, role và self-profile | **PASS** STAFF test, Auth thật, Nest trả STAFF, Supabase profile GET lọc đúng ID session | **PASS** STAFF test, màn công việc STAFF và hồ sơ hiện role Nhân viên |
| Khôi phục phiên | **PASS** reload vẫn có STAFF, không gọi lại login password | **PASS** force-stop và cold launch vào màn công việc STAFF |
| Refresh | **PASS** Cho đồng hồ trình duyệt riêng tiến sát hạn để SDK tự gọi refresh trên Supabase thật, kết quả HTTP thành công và token mới được lưu. Khôi phục đồng hồ browser ngay sau response. | **NOT TESTED** refresh native trong lượt này. Đã kiểm restore và logout riêng. |
| Logout | **PASS** Supabase 204, reload về login và session local không còn | **PASS** xác nhận logout và cold launch về login |
| Sản phẩm, tồn và phiếu | **PASS** Network quan sát GET Nest danh mục, tồn sản phẩm synthetic, danh sách nhập và chi tiết phiếu own STAFF đã duyệt | **PASS** UI hiện sản phẩm synthetic, dữ liệu tồn và đúng một phiếu STAFF khi lọc nhãn 06J2. Mạng Android được đối chiếu theo artifact/DI chung, chưa thu trace HTTP riêng. |

- Web chạy qua origin thực `http://127.0.0.1:8765`. Preflight Render HTTP **204**, allow-origin `*` và cho `Authorization`. Browser gửi được GET có JWT và nhận kết quả. Giữ nguyên cấu hình Render đang quan sát.
- **PASS** đường đọc client. Web guard chỉ cho phép các GET nghiệp vụ Nest, Auth token/logout và self-profile; trong các lượt nghiệm thu cuối không có request Direct API phiếu/dòng, route legacy hoặc request ghi nghiệp vụ bị chặn. Router và DI của cùng source Release dùng Nest cho phiếu, danh mục và tồn. Supabase dùng Auth và self-profile. Việc caller legacy đã bị gỡ được đối chiếu từ 06J2. [DI phiếu](../lib/core/di/order_workspace_providers.dart) · [DI danh mục/tồn](../lib/core/di/inventory_providers.dart) · [Auth datasource](../lib/features/auth/data/datasources/auth_remote_datasource.dart)
- Các lượt đầu logout Web và chọn màn Android dừng vì selector/thời điểm UI chưa sẵn sàng. Ca mục tiêu đạt khi chờ đúng màn và dùng đúng selector. Không sửa code sản phẩm. Phiên AVD thử dùng serial riêng, read-only và không lưu snapshot. Phiên thử đã đóng sau logout, phiên `medium_phone` gốc được khởi động lại với userdata cũ.

## Rollback và quyết định

**GO kỹ thuật cho cutover nội bộ có kiểm soát qua NestJS**, trong phạm vi Web Local và APK ký thử đã nghiệm thu. Owner quyết định thời điểm đưa nhóm nội bộ vào dùng. Giữ exact SHA/checksum làm baseline rollback.

- Web dừng bundle mới nếu lỗi, đóng tab cũ và phục vụ lại archive 06K đã kiểm trên origin nội bộ. Dùng cùng Auth project và API Nest HTTPS. Kiểm login, self-profile và scope trước khi mở lại.
- Android dừng pilot, giữ APK 06K và fingerprint. Nếu cần quay lui trong emulator, cài artifact 06K trên phiên thử sạch hoặc xác minh signer tương thích trước cập nhật. Khóa thử đã xóa nên không dựa vào cài đè một APK khác signer.
- Giữ rollback tương thích SQL004 bằng việc chỉ dùng client đã xác minh phiếu/dòng qua NestJS và cùng Auth/self-profile. Nếu backend không phục vụ hợp đồng này, dừng pilot. Sau SQL004 vẫn cần smoke được phê duyệt riêng. Không dùng lại binary legacy còn gọi Direct API phiếu/dòng.
- **NOT TESTED** phát hành APK production và thiết bị vật lý. SQL004 và thao tác trên hai phiếu 06J2 vẫn theo phê duyệt riêng. Dừng tại TASK-06K.
