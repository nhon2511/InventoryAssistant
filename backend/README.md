# Smart WMS backend — NestJS REST / Prisma

Backend xác minh Supabase JWT, đọc trusted_user_roles và xử lý business writes
trong transactions. Không dùng legacy Direct API/RPC để xác nhận phiếu.

## Chạy cho nhóm

Theo [SETUP](../docs/delivery/SETUP.md) và [TEST-ENVIRONMENT-01](../docs/TEST-ENVIRONMENT-01.md).
Docker/Supabase Local dùng cho test riêng; Node24+ chạy backend trên host.
Hướng dẫn NO DOCKER/cloud-only cũ đã được thay bằng quyết định Owner.

Từ root sau bootstrap/seed/RLS được duyệt:

```powershell
node scripts/test-environment/control.mjs backend
node scripts/test-environment/control.mjs health
node scripts/test-environment/business-e2e.mjs
node scripts/test-environment/rls-e2e.mjs
node scripts/test-environment/auth-session-e2e.mjs
```

Launcher đọc guarded runtime/.env.test, không fallback cloud credentials. Không
copy backend/.env production cho business tests. Không tự đổi Render Environment.

## API và checks

Prefix /api/v1; Swagger /docs, JSON /docs-json. Xem [API/RBAC](../docs/delivery/API-RBAC.md).
Health public; business cần Bearer JWT.401 xác thực,403 quyền,409 stale/stock/
idempotency conflict,503 dependency; không gộp mọi lỗi thành logout.

```powershell
npm ci
npm run prisma:generate
npm run prisma:validate
npm run build
npm run lint
npm test
npm run test:e2e
```

Generate/validate không chạy migration. HTTP suite dùng mocks; business runner
kiểm PostgreSQL/Auth thật. Historical test:db/test:local-db có target/guard riêng;
không trỏ sang stack cũ hoặc bỏ guard. Không migrate/db push/reset production.

## AI và security

Gemini key chỉ server-side, test key explicit runtime/.env.test; trống thì503.
Generation read tối đa2 attempts,4s mỗi attempt,9s tổng; không retry draft mutation.
Logs chỉ model/correlation/category/status/duration, không key/token/prompt/rows.
Runtime model production phải xác minh sau deployment được Owner duyệt.

Audit còn3 high production/4 high all; xem [security assessment](../docs/SECURITY-HARDENING-03.md).
Không audit fix --force, không ép major ngoài compatibility. SQL004/recovery là
runbook riêng, không auto apply trên startup/deploy, không tự mở lại broad grants.

## Production read-only verification sau approval vận hành

Operator dùng release-smoke-readonly.mjs với RELEASE_CONFIG_ROOT trỏ thư mục
credentials nội bộ đã xác minh và RELEASE_PRODUCTION_SMOKE=read-only. Script
chỉ Auth login và fixed business GETs; không ghi kho/RPC/draft. Không chạy trong
CI hoặc dùng source config của người khác. Trước SQL004, gate STAFF cross-owner
read vẫn fail và script exit1; không bỏ qua để gắn nhãn Production Ready.
Sau approved rollout chạy lại cùng probe và đối chiếu Live SHA/catalog. Runtime
Gemini cần safe logs từ chính deployment mới; xem GEMINI-RELIABILITY-03 và
SECURITY-FINALIZATION-04 trong docs. Không copy raw output/config để nhờ debug.
