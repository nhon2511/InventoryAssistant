# SECURITY-HARDENING-02 — Dependency assessment, 01/12/2026

## Audit mới và bản vá tương thích

Audit chạy thực tế trên backend worktree lúc khoảng 20:44–20:46,
Asia/Saigon; không truy cập production hoặc thay Render Environment.

| Phạm vi | Trước | Sau scoped override |
|---|---|---|
| npm audit toàn backend | 34: 2 low, 27 moderate, 5 high | 33: 3 low, 26 moderate, 4 high |
| npm audit --omit=dev | 3 high | 3 high |
| Critical | 0 | 0 |

Đã đổi **undici 6.20.1 → 6.29.1**, chỉ trong dependency tree của
`@nestjs/mau`, bằng override có phạm vi. Giữ nguyên mau 0.2.9 và Prisma6.19.3.
Đây là nâng minor cùng major của undici, thay pin upstream có chủ đích; lockfile
chỉ thay một package. Không dùng npm audit fix --force, không tự nâng Prisma
major hoặc ép deepmerge8/tmp0.2 vào consumer yêu cầu major khác.

[Advisory TLS](https://github.com/advisories/GHSA-2m5v-pch6-74hx) xác nhận bản
vá 6.29.1. Lỗi làm Agent mất callback TLS verification khi clone options;
các đường WebSocket và EventSource khác trong audit cũng hết advisory khi
chuyển sang 6.29.1. Số low/moderate mới lấy trực tiếp từ npm audit, không suy
diễn rằng mọi nhóm severity đều phải giảm sau một dependency update.

Regression mới resolve đúng dependency thực tế của mau, dùng Agent + MockAgent
không truy cập mạng: response body vẫn đọc được bằng JSON, callback
checkServerIdentity được giữ nguyên đến origin factory và giữ kết quả từ chối.
Test này kiểm hành vi lỗi cụ thể, không chỉ so sánh số version. Mock không
chứng minh đầy đủ TLS handshake trên production.

## Ba high thuộc phân loại production

Các entries là `deepmerge-ts`, `@prisma/config` và `prisma`, cùng phát sinh từ
một advisory gốc. Cây hiện tại:

```text
@prisma/client 6.19.3 --optional peer--> prisma 6.19.3
  -> @prisma/config 6.19.3 -> deepmerge-ts 7.1.5
```

Prisma CLI được khai báo devDependency, nhưng npm vẫn tính qua optional peer
của client trong audit omit-dev. Không dùng omit-optional để tuyên bố đã sửa.
`@prisma/config/dist/index.js` thực sự import deepmerge-ts khi load config;
vì vậy build/CLI code có dependency bị ảnh hưởng. Source và dist ứng dụng
Nest đã rà không import Prisma CLI/config/deepmerge trên HTTP request path.

[Deepmerge advisory](https://github.com/advisories/GHSA-ggr8-5vv4-36mx) yêu cầu
hai object graphs có vòng tham chiếu; JSON request thuần không tự tạo được
điều kiện đó. Chưa thấy đường truyền input HTTP vào merger của Prisma config.
Đây là đánh giá reachability bằng source, không phải bằng chứng artifact
Render đã loại CLI hoặc không có đường khai thác nào.

Bản vá upstream cần deepmerge-ts8.0.0 (major mới); npm đề xuất Prisma7.10.1
(major mới). Không ép override major trong giai đoạn tương thích này. Cần
micro-task nâng Prisma có kiểm schema/generator/engine/config và artifact
runtime, hoặc thiết kế artifact build loại tooling sau generate được kiểm
riêng. Ba high này **vẫn còn**, không đánh dấu PASS bảo mật production.

## High tooling còn lại: tmp

```text
@nestjs/mau 0.2.9 -> inquirer 8.2.6 -> external-editor 3.1.0 -> tmp 0.0.33
```

[Advisory tmp](https://github.com/advisories/GHSA-ph9p-34f9-6g65) cần untrusted
prefix/postfix để tạo file ngoài thư mục dự kiến; audit còn advisory symlink.
`external-editor` dùng tmp cho file khi mở editor. Đây là CLI interactive
tooling, chưa thấy được import/call từ Nest request handlers. Mau còn dùng
undici cho các request deployment management; không chạy deploy trong task.

tmp0.2.6 là bản vá, nhưng external-editor yêu cầu `^0.0.33`; thay sang0.2 là
ngoài range và có thể đổi contract ở package trước1.0. Không ép nâng hoặc
downgrade mau theo gợi ý audit để giảm số cảnh báo. Cần nâng/loại tooling trong
micro-task có kiểm tương thích riêng. tmp vẫn là high thứ tư của audit toàn
backend, không nằm trong omit-dev.

## Kiểm thử và giới hạn

- Focused dependency regression: 2/2 PASS (Effect ReDoS cũ và TLS callback mới).
- Backend unit: 39 files, 215 tests PASS tại lần chạy của micro-task này.
- HTTP E2E: 2 files, 28 tests PASS.
- Nest build và ESLint PASS; git diff --check sạch.
- Prisma generate đã thử, bị EPERM khi rename query_engine-windows.dll.node
  đang được backend local dùng trên Windows. Không dừng process của công việc
  khác. Prisma version/schema không đổi; đây là giới hạn kiểm generate lần
  này, không được ghi là generate PASS. Có thể chạy lại sau khi dừng đúng
  backend test trong final regression.
- Không kiểm mã TLS của Node built-in fetch thông qua npm audit package
  undici; hai runtime không được coi là cùng artifact chỉ vì cùng tên thư viện.
- Không thay SQL/schema/RLS/roles, không sử dụng cloud credentials, không
  access production hoặc chạy exploit ngoài test mock cô lập.

Exception leakage, secrets, RBAC và session-expiry UX được xử lý ở các
micro-task ứng dụng riêng; báo cáo dependency này không tự kết luận chúng PASS.
Các bản vá chưa được xác minh trên Render và không được tự deploy.

## Acceptance criteria của micro-task

1. Audit trước/sau có số thực, giữ residual vulnerabilities: đạt.
2. Không force fix/major override mất tương thích: đạt trong phạm vi undici6.
3. Regression bảo vệ TLS callback và request API shape: đạt.
4. Build/lint/unit/HTTP E2E không hồi quy: đạt tại snapshot đã chạy.
5. Production dependencies không còn high: **chưa đạt**, còn3 entries.

Đề nghị Conventional Commit cho thay đổi code/package/tests:
`fix(deps): preserve TLS verification with patched Mau HTTP client`.
Tài liệu evidence có thể được commit riêng sau khi đối chiếu final regression.

## Đối chiếu regression cuối

Sau khi dừng đúng backend test của task để nhả Windows DLL lock, Prisma
generate6.19.3 và validate đã PASS. Full backend mới gồm AI/Auth bổ sung:
41 files / 241 unit tests và 28 HTTP E2E PASS; build/lint PASS. Flutter analyze
sạch, 170 tests và Web builds PASS. Audit cuối vẫn all33/4high, omit-dev3high.
Các kết quả ứng dụng/RLS/session được ghi riêng trong BUSINESS-E2E-01, không
dùng việc dependency patch PASS để bỏ qua high còn lại hoặc xác nhận Render.
