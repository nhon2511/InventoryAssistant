# Chạy lại demo Web / Android Local

Chạy các lệnh root trong worktree validation. Không chạy trong workspace gốc
đang có 95 mục chưa commit. Không bootstrap/reset/reapply SQL trên môi trường
đang hoạt động; các lệnh dưới chỉ dùng stack test đã được duyệt.

## Chuẩn bị

Docker Desktop Linux Engine, Node24+, Flutter/Dart theo pubspec, Chrome và
Android SDK/AVD đã cài. `maestro` không có trong máy kiểm thử; dùng Playwright,
Flutter Integration Test, ADB và UIAutomator có sẵn của SDK.

```powershell
docker info
node scripts/test-environment/control.mjs start
node scripts/test-environment/control.mjs health
```

Guard xác minh project `smartwms-business-e2e-01`, Docker ID/labels/volume,
Auth55421, PostgreSQL55422. Không dùng rehearsal/restore sandbox.
Credentials giả chỉ ở ignored `test-environment/runtime/.env.accounts.json`.

## Web

Dùng worktree Flutter riêng `../InventoryAssistant-business-web`, cùng source
được bàn giao. Nếu chưa có thì tạo bằng `git worktree add --detach`; không
ghi đè một worktree đang có thay đổi. Với worktree mới:

```powershell
node scripts/test-environment/configure-web.mjs ../InventoryAssistant-business-web
```

Script bảo toàn `.env` đã có và từ chối nếu khác cấu hình. Bản worktree đã
kiểm thử không cần cấu hình lại. Build trong chính worktree Flutter đó:

```powershell
flutter build web --debug --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301 --output=build/web-debug
```

Terminal root thứ nhất chạy backend thường, hoặc fixture AI được đánh dấu rõ:

```powershell
node scripts/test-environment/backend.mjs
# Thay backend thường bằng lệnh này nếu cần demo AI không có test key:
node scripts/test-environment/backend-demo.mjs
```

Chỉ chạy một backend ở port3301. Không kill process không xác định ownership.
`backend-demo` chỉ thay SDK generation, không bypass JWT/RBAC/database.

Terminal root khác:

```powershell
node scripts/test-environment/serve-web.mjs ../InventoryAssistant-business-web/build/web-debug
node scripts/test-environment/web-demo-qa.mjs desktop
node scripts/test-environment/web-demo-qa.mjs laptop
node scripts/test-environment/web-demo-qa.mjs tablet
node scripts/test-environment/web-demo-qa.mjs mobile
# Đối soát dashboard/reports và giờ local, không tạo thêm nghiệp vụ:
node scripts/test-environment/web-demo-qa.mjs desktop reports
```

Mở `http://127.0.0.1:8181`. Chạy viewport tuần tự để tránh xung đột Serializable
không cần thiết giữa các lượt QA. HTTP409 concurrency là yêu cầu retry cùng
idempotency key, không phải cho phép retry ghi tự động bằng key mới.
`states` là đối số thứ ba để kiểm riêng empty/loading/network/401.

## Android

Dùng worktree `../InventoryAssistant-final-release-04-mobile`, public `.env`
Local đúng với runtime; không bundle service-role/Gemini/password vào `.env`.
AVD đã dùng là `medium_phone`, `emulator-5554`. Kiểm inventory thiết bị trước
khi khởi động; không chiếm một serial/window đang được người khác sử dụng.

AVD chạy với `-read-only -no-snapshot-save -no-snapshot-load`; không lưu đè dữ
liệu AVD cũ. Tạo reverse chỉ trên emulator test:

```powershell
adb -s emulator-5554 reverse tcp:3301 tcp:3301
adb -s emulator-5554 reverse tcp:55421 tcp:55421
node scripts/test-environment/android-demo-qa.mjs catalog
node scripts/test-environment/android-demo-qa.mjs
```

Runner cần private `.env.native-defines.json` đã chuẩn bị cho ba role trong
FINAL-RELEASE-04; chỉ chứa target test, Nest base và tài khoản giả. Không commit,
chia sẻ hoặc dùng APK integration (có test defines) làm APK bàn giao.
Nếu Flutter không ở PATH, đặt `FLUTTER_BIN` bằng đường dẫn flutter.bat của máy.

Trên máy mới, sau khi seed tài khoản Local, tạo file private nếu chưa có:

```powershell
@'
import {existsSync,readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {config,assertStack,runtime,save} from './scripts/test-environment/environment.mjs';
const c=config();assertStack();const file=resolve(runtime,'.env.native-defines.json');
if(!existsSync(file)){
  const a=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
  const d={WMS_NATIVE_TEST_TARGET:'smartwms-business-e2e-01',NEST_API_BASE_URL:new URL(c.NEST_API_BASE_URL).origin};
  for(const role of ['ADMIN','MANAGER','STAFF']){
    d['TEST_'+role+'_EMAIL']=a[role].email;d['TEST_'+role+'_PASSWORD']=a[role].password;
  }
  save('.env.native-defines.json',d);
}
console.log('Private native defines prepared or preserved; no credentials printed');
'@ | node --input-type=module
```

Sau integration, build APK thường và kiểm OS Back riêng:

```powershell
node scripts/test-environment/build-demo-android.mjs
adb -s emulator-5554 install -r ../InventoryAssistant-final-release-04-mobile/build/app/outputs/flutter-apk/app-debug.apk
node scripts/test-environment/android-back-qa.mjs
```

Build thường chỉ dùng `lib/main.dart`, một define API Local, public Auth settings;
manifest private pin SHA256. Back test đối chiếu SHA APK cài thực, đóng/mở đúng
app test, đăng nhập ADMIN giả qua UI nếu cần, mở editor rồi gửi OS KEYCODE_BACK.
Không tạo sản phẩm, không xuất UI XML/credentials/logcat thô. Không gộp OS Back
với integration binding, nơi keyevent đã từng làm Activity rời foreground.
Build guard từ chối source native cũ/dirty so với cây ứng dụng của validation.
Nếu emulator thiếu chỗ cài, chỉ restart phiên read-only do mình sở hữu; không
wipe-data, thay đổi AVD gốc hay dọn ứng dụng/tài nguyên không thuộc lượt test.

## Kịch bản bảo vệ đồ án, khoảng 12–15 phút

1. Chỉ rõ Local và AI MOCK. ADMIN tạo SKU/vị trí giả mới, không dùng dữ liệu thật.
2. STAFF nhập hai LOT: EARLY10 HSD31/01/2030, LATE20 HSD31/12/2030.
3. MANAGER duyệt; STAFF hoàn tất. Chứng minh tồn30, reserved0, ledger2.
4. STAFF xuất FEFO12. Chứng minh split10/2, nháp chưa giữ chỗ.
5. MANAGER duyệt: reserved12; STAFF hoàn tất: tồn18, reserved0, ledger4.
6. Xuất thủ công LOT LATE1: tồn17. MANAGER kiểm kê lên18: ledger6, adjustment+1.
7. Mở dashboard/reports và đối chiếu UI/API/PostgreSQL. Nếu lỗi đọc nhất thời,
   dùng nút Thử lại một lần; không bấm lặp xác nhận giao dịch ghi.
8. Query tiếng Việt bằng AI MOCK; mở gợi ý vào form, xác nhận nháp, duyệt nhập2.
   Chưa hoàn tất nên tồn vẫn18. Nêu rõ Gemini live chưa được chứng nhận.
9. Trình bày role controls, network retry, session401 và logout. Nêu các mục
   camera/OCR/voice thật, HTTPS release, security và production còn cần nghiệm thu.

Evidence riêng ở runtime `.env.qa05-*`; bản an toàn ở `docs/evidence/demo-qa-05`.
Không upload runtime configs/APK integration/HAR/token/backup/volume restore.
Các test giữ fake fixtures để đối soát; không tự dọn ledger hoặc reset database.
