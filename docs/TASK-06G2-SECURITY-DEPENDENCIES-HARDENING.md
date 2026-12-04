# TASK-06G2 — Security Dependencies Hardening

03/12/2026 (Asia/Saigon), branch `codex/production-validation-02`. Baseline
`4120a1a`. Đối chiếu với [Security finalization](SECURITY-FINALIZATION-04.md)
và [Security hardening 03](SECURITY-HARDENING-03.md).

## npm audit

Audit registry trên `backend/package-lock.json`, Node 26.13.1, npm 12.2.3.
Đếm theo npm entries, gồm package cha có advisory bắc cầu.

| Phạm vi | Baseline | Sau khi bỏ Jest | Sau khi cập nhật lint |
|---|---:|---:|---:|
| Full, tổng | 33 | 16 | **7** |
| Full, high | 4 | 4 | **4** |
| Full, moderate | 26 | 9 | **0** |
| Full, low | 3 | 3 | **3** |
| Full, critical | 0 | 0 | **0** |
| `--omit=dev`, tổng và high | 3 | — | **3** |

Hai chế độ audit cuối vẫn báo exit 1 vì còn advisory. Không dùng force, không
thêm override hoặc đổi major của dependency trực tiếp.

## Advisory đã xử lý

| Advisory | Đường phụ thuộc ở baseline | Bản vá upstream và kết quả trong repo |
|---|---|---|
| [CVE-2026-118773](https://github.com/advisories/GHSA-3g3m-2fjr-6pw4) · moderate | Jest → transform → babel-plugin-istanbul → test-exclude 7.0.2 → glob 10.5.0 | Glob 13.0.7 hoặc 14.0.2 theo nhánh. Bỏ graph Jest không dùng ở `0468956`. |
| [CVE-2026-137196](https://github.com/advisories/GHSA-qxr8-q827-836c) · moderate | Jest → jest-config/@jest/reporters → glob 13.0.7 | Glob 14.0.6. Cùng graph đã được bỏ. |
| [CVE-2026-118764](https://github.com/advisories/GHSA-g3hv-75wg-m249) · moderate | ESLint/config-array, typescript-eslint/typescript-estree và các nhánh glob/test-exclude → minimatch 9.0.9/10.2.6 | Minimatch 11.0.1. Bỏ Jest và nâng ESLint 10.14.0 → 10.16.0, typescript-eslint 8.72.2 → 8.74.0. |
| [CVE-2026-140006](https://github.com/advisories/GHSA-c859-jr93-m5j4) · moderate | Cùng các consumer minimatch ở trên | Minimatch 11.0.8. Các phiên bản lint mới khai báo range upstream cho 11.x và resolve 11.0.9, xác nhận bằng `npm ls`. Commit `f662231`. |

Các glob và matcher bị ảnh hưởng chạy trong tooling lint/test. Không tìm thấy
HTTP route nhận pattern cho các consumer đó. Giới hạn tài nguyên trên CI và
dùng pattern từ cấu hình đã review vẫn phù hợp. Repo dùng Vitest cho unit,
coverage và HTTP E2E. Xóa `jest`, `ts-jest` và `@types/jest` loại đường
phụ thuộc mà không đổi test runner. So sánh lockfile không thấy phiên bản
package mới ở commit xóa Jest.

## Advisory còn lại và phạm vi ảnh hưởng

| Advisory | Đường phụ thuộc và bản vá | Đánh giá và mitigation |
|---|---|---|
| [CVE-2026-40345](https://github.com/advisories/GHSA-ggr8-5vv4-36mx) · high | Optional peer từ @prisma/client 6.19.3 → prisma 6.19.3 → @prisma/config 6.19.3 → deepmerge-ts 7.1.5. Deepmerge-ts 8.0.0 đã vá, npm đề xuất Prisma 7.10.1. Không có bản vá Prisma 6 trong range hiện tại. | Rủi ro cạn stack khi CLI/config merge object graph đệ quy. Rà source không thấy API gọi config merger hoặc đưa body HTTP vào Prisma config. Chạy Prisma tooling với config do repo kiểm soát, giữ đường build tách khỏi request. Cần đánh giá nâng major riêng hoặc kiểm thành phần artifact runtime thực tế. Audit vẫn ghi ba high vì tính cả hai package cha. |
| [CVE-2026-44705](https://github.com/advisories/GHSA-ph9p-34f9-6g65) · high | @nestjs/mau 0.2.9 → inquirer 8.2.6 → external-editor 3.1.0 → tmp 0.0.33. Bản vá tmp 0.2.6 nằm ngoài range `^0.0.33`. | Rủi ro ghi file ngoài thư mục dự kiến trong tooling tương tác với tùy chọn temp không tin cậy. Không thấy đường qua HTTP. Duy trì lệnh deploy hiện hữu, chỉ chạy tooling với input tin cậy trong môi trường operator/CI cô lập. Chờ consumer tương thích thay vì ép override. |
| [CVE-2025-54798](https://github.com/advisories/GHSA-52f5-9888-hmc6) · low | Cùng đường tmp. Bản vá 0.2.4, cũng ngoài range của external-editor. | Cần điều kiện cục bộ liên quan đến đường dẫn temp và symlink. Dùng thư mục temp riêng, tránh môi trường ghi dùng chung với user không tin cậy. Ba low npm entries còn lại là các package cha trong graph này. |

Đánh giá reachability dựa trên source/repo và graph đã resolve. Chưa kiểm
thành phần deployment production hiện đang chạy. Không có kết luận rằng các
rủi ro còn lại đã được loại khỏi artifact live.

## Kiểm thử hồi quy

- Bỏ Jest: build đạt, Vitest coverage 34/34, HTTP E2E fixture 17/17.
- Cập nhật lint: lint, build, Vitest env/CORS 17/17 và kiểm graph bằng
  `npm ls eslint typescript-eslint minimatch --all` đều đạt.

## Android ML Kit

Chỉ kiểm dependencies của H2. [OSV](https://osv.dev/) query theo Maven
coordinates/versions trả 0 advisory cho Latin, Chinese, Devanagari, Japanese
và Korean 16.0.1 cùng bundled-common 17.0.0. Đây là kiểm theo sáu tọa độ,
không phải audit toàn bộ dependency graph Gradle hoặc APK. Dùng lại phiên bản
đã resolve trong [H2](TASK-06H2-ANDROID-RELEASE-R8-ML-KIT.md). Android không
có thay đổi trong G2.

[Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
