# RELEASE-HARDENING-03 — TASK-05: Advisory và security review

Audit thực tế ngày 02/12/2026 trên backend; không audit nhầm package root.

| Phạm vi | Audit đầu phase | Sau cập nhật CLI |
|---|---|---|
| Toàn backend | 6 high | 33 tổng: 3 low, 26 moderate, 4 high, 0 critical |
| npm audit --omit=dev | 3 high | 3 high, 0 critical |

So với báo cáo 01/12 có thêm high minimatch và ancestor @nestjs/cli. Advisory
được cập nhật nên số đầu phase là 6, không phải giữ cứng baseline4 của hôm trước.
Đã cập nhật @nestjs/cli12.0.12→12.0.15 theo range hiện tại; minimatch11.0.5→11.0.9.
Không dùng audit fix/force, không override major hoặc thay Prisma schema.
Lockfile có transitive updates hợp lệ từ npm update CLI, đã build/lint/regression.

## Từng advisory còn lại (npm entries có thể đếm ancestor nhiều lần)

| Advisory / severity | Điều kiện khai thác và phạm vi trong repo | Quyết định |
|---|---|---|
| [GHSA-ggr8-5vv4-36mx](https://github.com/advisories/GHSA-ggr8-5vv4-36mx), high | deepmerge-ts7.1.5 qua Prisma6.19.3/config. Hai object graph có vòng tham chiếu gây stack exhaustion. HTTP JSON không tạo cycle; source/dist app không import config merger trên request path. | Bản vá8 ngoài major hiện tại; npm đề xuất Prisma7.10.1. Giữ residual risk, nâng major cần task compatibility riêng. |
| [GHSA-ph9p-34f9-6g65](https://github.com/advisories/GHSA-ph9p-34f9-6g65), high | tmp0.0.33, Mau→inquirer→external-editor. Untrusted prefix/postfix cho phép path traversal khi mở editor. Tooling interactive, không có HTTP handler gọi. | 0.2.6 ngoài range ^0.0.33. Không ép override hoặc chạy interactive deploy/editor bằng input không tin cậy. |
| [GHSA-52f5-9888-hmc6](https://github.com/advisories/GHSA-52f5-9888-hmc6), low | Cùng tmp; symlink dir do attacker điều khiển, cần local preconditions. | Tránh shared writable temp với untrusted local users; chờ upstream consumer compatible. |
| [GHSA-3g3m-2fjr-6pw4](https://github.com/advisories/GHSA-3g3m-2fjr-6pw4), moderate | glob nhánh cũ qua test-exclude: traversal có thể tiếp tục sau AbortSignal. | Build/test tooling; không cho client gửi glob, CI timeout; nhánh patched13 ngoài major của consumer. |
| [GHSA-qxr8-q827-836c](https://github.com/advisories/GHSA-qxr8-q827-836c), moderate | glob ignore brace expansion không có limit tương ứng. Pattern từ build/test config, không từ HTTP. | Không nhận ignore pattern ngoài repo; chờ compatible consumer update. |
| [GHSA-g3hv-75wg-m249](https://github.com/advisories/GHSA-g3hv-75wg-m249), moderate | minimatch9/10 trong lint/test tree có amplification khi attacker kiểm soát globparts. | CLI nhánh11 đã vá; không ép mọi consumer9/10 lên11. CI giới hạn tài nguyên/input đáng tin cậy. |
| [GHSA-c859-jr93-m5j4](https://github.com/advisories/GHSA-c859-jr93-m5j4), moderate | minimatch.escape có thể khớp khác literal, ảnh hưởng logic glob tooling. | Không dùng matcher này cho authorization/path security của app; giữ tracked residual tới upstream update. |

## High đã vá trong phase này

[GHSA-cf2h-pxjq-68xw](https://github.com/advisories/GHSA-cf2h-pxjq-68xw):
compile wildcard-only path quadratic trong minimatch11.0.0–11.0.6.
CLI mới resolve11.0.9; regression resolve đúng dependency của CLI, compile
32.000 wildcard segments trong child process timeout5s và kiểm glob thường vẫn
khớp. Không chỉ assert version. Ba dependency security regression (Effect,
Mau TLS, CLI glob) đều PASS. Unit toàn bộ258, HTTP33, build/lint PASS.

## Ba high production và biện pháp giảm thiểu

deepmerge-ts, @prisma/config, prisma là **ba npm entries của cùng advisory gốc**.
Prisma CLI khai báo dev nhưng optional peer của client khiến audit omit-dev vẫn
đếm. Không đổi npm classification hoặc dùng omit-optional để tuyên bố0 high.
Phân tích reachability không thay thế kiểm artifact Render; chưa có bằng chứng
deployment đang Live đã loại tooling. Không cho input người dùng vào Prisma
configuration/build, không chạy tool CLI trong request handlers, giữ CI secrets
tách biệt. Muốn xóa high phải có task nâng Prisma/config với integration test
hoặc thiết kế artifact runtime loại tooling được kiểm thực tế; không tự nâng
major trong phase cập nhật tương thích này.

## Secrets, exception, RBAC và RLS

- Scan giá trị credentials local/cloud hiện có trên84 tracked files thay đổi:
  0 match; chỉ in số lượng, không in secrets. Đây là kiểm cụ thể, không phải
  chứng nhận secret scanning toàn lịch sử Git.
- Regression exception filter/HTTP xác minh lỗi không mong đợi giữ500 với body
  generic, không lộ SQL/connection string/private message. AI diagnostics dùng
  allowlist metadata, không key/prompt/raw SDK error. Logs riêng tư vẫn phải được
  che trước khi chia sẻ.
- HTTP guards/RBAC/JWT nằm trong33 HTTP tests; DB role changes không chỉ tin JWT
  role claims. Local Direct API31/31 cho ADMIN/MANAGER/STAFF.
- Production cross-owner read bypass vẫn tồn tại, đã chứng minh qua GET200.
  SQL004 chỉ chuẩn bị, chưa áp dụng; xem PRODUCTION-RLS-004-ROLLOUT.md.
- Flutter expired session action đã được Playwright kiểm lại; 403 không tự
  logout thành401, 503 AI không biến thành auth failure.

Không đánh dấu security/Production Ready PASS khi còn ba high production và
production RLS bypass chưa được xử lý/Owner chấp thuận residual risk.
