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

## Runtime

Đang nghiệm thu runtime tại thời điểm chốt micro-task artifact.
