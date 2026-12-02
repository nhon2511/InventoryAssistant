# Cài đặt và chạy InventoryAssistant cho nhóm

## Yêu cầu

Git, Node24+/npm, Flutter stable thỏa Dart^3.13.1, Chrome, Docker Desktop Linux
Engine. Supabase CLI3.4.0 pin trong test-environment/tooling; không cần psql host.
Dùng worktree riêng; không stash/clean/ghi đè công việc hoặc Docker resources cũ.

## Supabase Local và Nest

Kiểm Docker inventory, project smartwms-business-e2e-01 và ports55420–55424,
3301,8181. Chi tiết identity/backup/SQL approvals ở
[TEST-ENVIRONMENT-01](../TEST-ENVIRONMENT-01.md). Không tái sử dụng rehearsal cũ.

```powershell
npm ci --prefix test-environment/tooling
npm ci --prefix backend
npm --prefix backend run prisma:generate
node scripts/test-environment/control.mjs start
# Lần đầu: Owner môi trường duyệt SQL001–003 trước bootstrap.
node scripts/test-environment/bootstrap.mjs
node scripts/test-environment/seed.mjs
# Duyệt riêng004 trên chính Local stack này trước bước sau.
$env:WMS_TEST_RLS_APPROVED='0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5'
node scripts/test-environment/apply-rls.mjs
```

Không db push/link/migrate cloud hoặc bootstrap/reset database đang có dữ liệu.
Guard kiểm loopback URL/JWT, Docker ID/labels/mount/network và Auth gateway;
cloud/mixed targets bị từ chối. start không fallback production credentials.
Account ADMIN/MANAGER/STAFF giả có password ngẫu nhiên ở ignored
runtime/.env.accounts.json; không gửi file này/token/screenshot config lên chat.
.env.test.example chỉ là template, không phải credentials hoạt động.

Terminal root chạy backend:

```powershell
node scripts/test-environment/control.mjs backend
```

Terminal root khác kiểm health và seed business demo:

```powershell
node scripts/test-environment/control.mjs health
node scripts/test-environment/demo-seed.mjs
```

Demo seed dùng Nest API: SKU DEMO04-CAFE, location DEMO04-A-01-01,4 LOT giả.
Chạy lại không refill/đổi balances đang có. Account seed khác business demo seed;
không import dữ liệu thật từ backup vào stack test.

## Flutter Web riêng

Chọn đường dẫn worktree chưa tồn tại, chạy từ root đã cấu hình Local:

```powershell
git worktree add --detach ../InventoryAssistant-demo-web HEAD
node scripts/test-environment/configure-web.mjs ../InventoryAssistant-demo-web
Set-Location ../InventoryAssistant-demo-web
flutter pub get
dart run build_runner build
flutter analyze
flutter test --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301
flutter build web --debug --output=build/web-debug --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301
```

configure-web chỉ ghi public Local Auth URL/anon key, từ chối ghi đè .env khác.
Không đưa service-role/Gemini/database secrets vào Flutter. Từ terminal root
backend worktree, serve build với absolute path tương ứng máy bạn:

```powershell
node scripts/test-environment/serve-web.mjs D:/path/InventoryAssistant-demo-web/build/web-debug
node scripts/test-environment/web-business-e2e.mjs
```

Web http://127.0.0.1:8181, Nest3301/api/v1, Auth55421. Trên Linux/macOS đặt
PLAYWRIGHT_CHROME_PATH tới Chrome đã cài nếu dùng runner. Release client đòi
HTTPS Nest URL; compile gate dùng https://api.example.test không phải artifact
kết nối thật. Không nhầm release build PASS với release deployment PASS.

## Android/Mobile

Android SDK/JDK theo Flutter doctor; APK debug đã build. Native E2E cần thiết
bị/emulator riêng; Windows không build/sign iOS. Với Android test device nối adb:

```powershell
adb devices
adb -s <test-device-id> reverse tcp:3301 tcp:3301
adb -s <test-device-id> reverse tcp:55421 tcp:55421
flutter run -d <test-device-id> --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301
```

Chỉ map thiết bị test của mình. Không mở DB55422 cho điện thoại, nới guard hoặc
đổi Docker firewall. Debug cho HTTP; release cần HTTPS/Auth project được duyệt.
Camera/OCR/voice/refresh/logout cần kiểm trên thiết bị thật trước nghiệm thu
Mobile. Source Web/Mobile dùng chung providers; không dùng production để test ghi.

## Quality checks và dừng

Từ root backend worktree, backend/Web phải đang chạy cho các suites kết nối:

```powershell
npm --prefix backend test
npm --prefix backend run test:e2e
node --test scripts/test-environment/target-guard.test.mjs
node --test scripts/release/restore-target-guard.test.mjs
node scripts/test-environment/business-e2e.mjs
node scripts/test-environment/rls-e2e.mjs
node scripts/test-environment/auth-session-e2e.mjs
node scripts/test-environment/web-business-e2e.mjs
```

Business luôn strict, UI fixtures nối tiếp không reset DB để test đạt. Ctrl+C
đúng process Backend/Web của mình rồi control.mjs stop; stop giữ volumes. Reset
chỉ explicit owned test target với approval/backup theo runbook; không prune.
Recovery sandbox smartwms-release-restore-04 chứa dữ liệu thật là phạm vi riêng,
không được dùng để seed/demo/test ghi nghiệp vụ.

## Troubleshooting

401: session/Auth project, không tắt auth.403: role DB/ownership, không sửa JWT
claims/profiles.role để tăng quyền.503 AI: test key/model/provider/DB; xem log
category, không in secrets. Readiness fail: dừng ghi, kiểm guarded config. Port/
identity conflict: dừng, không stop/xóa container khác để lấy port.
