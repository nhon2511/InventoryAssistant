# TASK-06H2 — Android Release R8/ML Kit Fix

03/12/2026 (Asia/Saigon), `codex/production-validation-02`. Baseline `252f989`.
Phạm vi là blocker Android release của [TASK-06H1](TASK-06H1-PRODUCTION-CLIENT-HTTPS-READINESS.md).

## Tái hiện và nguyên nhân

Baseline `flutter build apk --release` với arm64 và Nest URL Render HTTPS
thất bại ở `:app:minifyReleaseWithR8`. R8 nêu tám lớp sau, đều được dùng bởi
`com.google_mlkit_text_recognition.TextRecognizer.initialize`.

| Package | Lớp thiếu |
|---|---|
| `com.google.mlkit.vision.text.chinese` | `ChineseTextRecognizerOptions`, `ChineseTextRecognizerOptions$Builder` |
| `com.google.mlkit.vision.text.devanagari` | `DevanagariTextRecognizerOptions`, `DevanagariTextRecognizerOptions$Builder` |
| `com.google.mlkit.vision.text.japanese` | `JapaneseTextRecognizerOptions`, `JapaneseTextRecognizerOptions$Builder` |
| `com.google.mlkit.vision.text.korean` | `KoreanTextRecognizerOptions`, `KoreanTextRecognizerOptions$Builder` |

Plugin Flutter `google_mlkit_text_recognition` 0.14.0 và commons 0.9.0 giữ
nguyên. Gradle của plugin khai báo Latin `text-recognition:16.0.1` là
`implementation`, bốn script còn lại là `compileOnly` dù plugin có nhánh
khởi tạo cho chúng. Chính app cần đưa các AAR đó lên runtime classpath.
[Plugin 0.14.0](https://pub.dev/packages/google_mlkit_text_recognition/versions/0.14.0) ·
[Hướng dẫn Android của ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)

Bản sửa thêm bốn `implementation` đúng phiên bản 16.0.1 tại
[app Gradle](../android/app/build.gradle.kts). Gradle 9.3.1, AGP 9.1.0,
Kotlin 2.4.0 và compileSdk 37 giữ nguyên. Kiểm releaseRuntimeClasspath thấy
Latin và cả bốn module 16.0.1, dùng chung bundled-common 17.0.0. R8 giữ nguyên,
không thêm `dontwarn`. Bundled models làm tăng kích thước APK. Luồng OCR ảnh
Web và nhập văn bản/LOT/HSD trên Android giữ như hiện tại.

## Kiểm tra

- Flutter targeted **23/23** gồm parser LOT/HSD, duyệt/sửa kết quả OCR với
  fixture, thông báo lỗi và điều hướng quét/OCR. Đây là kiểm hồi quy ở tầng
  Dart. Không có nhận diện ảnh Android qua UI sản phẩm trong task này vì route
  hiện chỉ nối OCR ảnh trên Web.
- Build release với R8 đạt ở commit `2ae8910`. Lệnh
  `flutter build apk --release --target-platform android-arm64,android-x64 --dart-define=NEST_API_BASE_URL=https://smart-wms-api.onrender.com`
  sinh APK 92.0 MB, package `com.smartwms.smart_wms`, version `1.0.0+1`,
  minSdk 24 và targetSdk 36. APK có tài nguyên của cả bốn script.
- Manifest có INTERNET, CAMERA, RECORD_AUDIO, FLASHLIGHT, ACCESS_NETWORK_STATE
  và quyền dynamic receiver riêng của app. Không thấy debuggable, cleartext
  opt-in hay network security override trong manifest release. Kiểm hai
  `libapp.so` có Nest URL HTTPS dự kiến và không có các URL Local đã kiểm.
  Auth asset có đúng hai trường public và URL Supabase HTTPS.
- Bản test-signed xác minh thành công theo v2/v3. So sánh ZIP cho thấy mọi
  entry gốc giữ nguyên, chỉ thêm metadata chữ ký. Cài và cold start trên
  `medium_phone` API 36 x86_64 ở chế độ offline, thấy màn đăng nhập foreground
  và 0 lỗi nghiêm trọng trong log tiến trình. AVD chạy read-only và đã dừng.
  Smoke này xác minh cài đặt và khởi động, chưa xác minh nhận diện ảnh native.
- Phân loại chữ ký. **Unsigned** là output build không có `key.properties`.
  **Test-signed** là bản sao ký bằng khóa dùng một lần cho AVD. **Production-signed**
  cần signer phân phối được phê duyệt riêng. Artifact và khóa thử nằm ngoài Git.

| Artifact trong `build/app/outputs/flutter-apk/` | SHA-256 |
|---|---|
| `app-release.apk` (unsigned) | `ef5a700bb087f06a37543a839c947416cf16aba4e01ecae00e179acaa2784ef7` |
| `task-06h2-test-signed.apk` (chỉ kiểm emulator) | `c8617adf901073711c092ed11441b25e14f9144d1b980071c93469957d9db231` |

Không có APK production-signed. Khóa thử đã được xóa sau kiểm tra.
[Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
