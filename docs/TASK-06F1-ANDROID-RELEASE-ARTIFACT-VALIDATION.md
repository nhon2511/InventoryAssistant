# TASK-06F1 — Android Release Build & Artifact Validation

04/12/2026 (Asia/Saigon). Source `4b00eae` trên
`codex/production-validation-02`. Build trong worktree validation.

## Kết quả

| Kiểm tra | Trạng thái |
| --- | --- |
| Toolchain | **PASS** cho build. Flutter 3.47.1, Dart 3.13.1, JDK 17.0.21.1, Android SDK/build-tools 37.0.0, NDK 28.2.13676358, Gradle 9.3.1, AGP 9.1.0, Kotlin plugin 2.4.0. Flutter Doctor báo chưa xác định trạng thái license; build vẫn đạt. Có cảnh báo SDK XML và Kotlin Gradle Plugin ở một số plugin. |
| R8 và dependencies | **PASS**. Release sinh R8 mapping. OCR plugin 0.14.0, commons 0.9.0. Runtime classpath có ML Kit Latin, Chinese, Devanagari, Japanese và Korean 16.0.1. APK có tài nguyên bốn script bổ sung. Speech-to-Text 7.4.0 có trong release classpath và có query `android.speech.RecognitionService`. |
| Identity và ABI | **PASS**. Package `com.smartwms.smart_wms`, versionName `1.0.0`, versionCode `1`, minSdk 24, targetSdk 36, compileSdk 37. APK cuối có `libapp.so` và `libflutter.so` cho `arm64-v8a`, `armeabi-v7a` và `x86_64`. |
| Permissions và HTTPS | **PASS**. Manifest có INTERNET, CAMERA, RECORD_AUDIO, FLASHLIGHT, ACCESS_NETWORK_STATE và quyền dynamic receiver của app. Không thấy debuggable, cleartext opt-in hay network security override. Ba AOT binary chứa URL Nest HTTPS theo 06H1/H2. Asset Auth chỉ chứa URL Supabase HTTPS và khóa công khai. Quét nội dung đóng gói không phát hiện mẫu secret đã kiểm, cấu hình mock hay URL loopback. Chuỗi `localhost` rời hiện diện trong AOT, trong khi kiểm tra endpoint từ chối localhost ở release. |
| Ký và toàn vẹn | **PASS**. Không có `android/key.properties`; bản gốc xác minh là unsigned. Bản ký thử có một signer RSA 2048 và đạt `apksigner verify` v2/v3. Các entry gốc có cùng SHA-256 sau khi ký. Cả hai đạt `zipalign -c -P 16 4`; 16 ELF 64-bit đạt kiểm tra segment `PT_LOAD` 16 KiB. [APK Signer](https://developer.android.com/tools/apksigner) · [ZIP alignment](https://developer.android.com/tools/zipalign) |
| Targeted tests | **PASS** 7 test cấu hình HTTPS/API trong hai file `test/core/network/client_endpoint_test.dart` và `test/core/network/nest_api_configuration_test.dart` với cùng Nest HTTPS build define. |
| Runtime và phát hành | **NOT TESTED** cài/mở APK mới, kết nối backend thật từ APK và các luồng Android. Chữ ký production chưa được cấp, APK này dành cho kiểm thử nội bộ. |

Bản đầu chọn arm64/x64 nhưng thư viện plugin làm APK khai báo thêm armv7
với Flutter engine và AOT còn thiếu. Lệnh build cuối thêm `android-arm`.
Một lượt chạy đồng thời `flutter test` ghi lại registrant trong khi Gradle
biên dịch. Build chạy riêng sau test đạt, không cần sửa source.

```powershell
flutter build apk --release --target-platform android-arm,android-arm64,android-x64 --dart-define=NEST_API_BASE_URL=https://smart-wms-api.onrender.com
```

## Artifact cục bộ cho TASK-06F2

Thư mục `test-environment/runtime/.env.release06f1/` trong worktree này
được Git ignore. Đây là thư mục bàn giao trên cùng máy.

| File | Byte | SHA-256 |
| --- | ---: | --- |
| `task-06f1-unsigned.apk` | 117456791 | `8c4cf777eddb4020e640cc9043437537eb82ff3cce5ef75ef7672c5908227588` |
| `task-06f1-test-signed.apk` | 117500274 | `b62796856d1c2571d889092a18a862992bb30792873da589e2bcf34eb30f836b` |

Fingerprint SHA-256 của chứng chỉ thử
`1ce5f7003b50ebb5e004e7f8e1a8e187256996d5c6217d068d81bfbcb17d122e`.
Khóa thử dùng một lần theo phương án 06H2 và đã xóa sau khi ký.
Ở 06F2, dùng chính APK ký thử và kiểm tra signer của bản đang cài trước
khi thử cài đè cùng package. Xác minh target và phạm vi test trước khi
đăng nhập vì APK đang cấu hình HTTPS theo 06H1/H2.

Không có blocker build hoặc artifact trong phạm vi đã kiểm. Dừng tại
TASK-06F1. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
