# InventoryAssistant — Smart WMS

Ứng dụng quản lý kho đồ án: Flutter Web/Mobile, Riverpod/GoRouter, NestJS REST,
Prisma và Supabase PostgreSQL/Auth. Hướng tới **v1.0.0**, chưa publish release/tag
và chưa xác nhận Production Ready.

## Nghiệp vụ

Supabase Auth cấp JWT; client gửi JWT tới Nest cho danh mục, nhập/xuất,
reservation, LOT/HSD và FEFO, kiểm kê, ledger, dashboard và báo cáo. AI hỗ trợ
hiểu tiếng Việt và tạo nháp; duyệt/hoàn tất vẫn theo workflow có phân quyền.

## Bắt đầu

Flutter stable từ 3.47.0, với Dart thỏa `^3.13.1`. CI dùng Flutter 3.47.1.

Đọc [cài đặt cho nhóm](docs/delivery/SETUP.md). Dùng Supabase Local độc lập
smartwms-business-e2e-01; không dùng production để test ghi. Docker chạy
PostgreSQL/Auth test; Nest/Flutter chạy trên host. Không ghi đè workspace cũ.

```powershell
npm ci --prefix test-environment/tooling
npm ci --prefix backend
npm --prefix backend run prisma:generate
# Kiểm Docker/project/ports; duyệt SQL bootstrap trước lần đầu.
node scripts/test-environment/control.mjs start
```

Runbook có đầy đủ bootstrap/seed/RLS/backend/health/stop và cấu hình Flutter.
Secrets chỉ ở ignored runtime/.env.test, .env.accounts.json; không commit
service-role, Gemini key, password hoặc backup.

## Bàn giao

| Tài liệu | Nội dung |
|---|---|
| [Setup](docs/delivery/SETUP.md) | Cài đặt, Docker, Nest/Flutter, Web/Android, checks |
| [Kiến trúc và ERD](docs/delivery/ARCHITECTURE-ERD.md) | Auth/transactions, models và FK thực tế |
| [API và phân quyền](docs/delivery/API-RBAC.md) | Endpoints, role/ownership, status/idempotency |
| [Demo và nghiệm thu](docs/delivery/DEMO-ACCEPTANCE.md) | Seed giả, kịch bản ba role, checklist |
| [Client cutover](docs/CLIENT-CUTOVER-04.md) | Direct API inventory, Web/Mobile, legacy clients |
| [Restore rehearsal](docs/RESTORE-REHEARSAL-04.md) | Restore thực, integrity, retention và giới hạn |
| [Release notes](docs/releases/v1.0.0.md) | Candidate scope, known issues, rollout/tag approval |
| [Hardening](docs/RELEASE-HARDENING-03.md) | Bằng chứng phase trước, giữ nguyên lịch sử |
| [Final release report](docs/FINAL-RELEASE-04.md) | Readiness, CI/regression, PR và approval còn chờ |

## Trạng thái

Local đã có Business API/PostgreSQL, RLS/JWT, Flutter và Playwright tests thật.
Unit/HTTP mock không thay thế DB integration. Preview qua main_preview.dart dùng
fixtures trong bộ nhớ, không chứng minh production.

Production còn SQL004 chưa apply, Direct API bypass đã xác nhận và3 high npm
production. Gemini200 không chứng minh model runtime hoặc nguyên nhân503 lịch
sử. Native camera/OCR, Realtime/Storage và full managed-platform recovery chưa
được nghiệm thu như core Local Web workflows. Merge/deploy/migration/tag/publish
chỉ sau Owner phê duyệt riêng.
