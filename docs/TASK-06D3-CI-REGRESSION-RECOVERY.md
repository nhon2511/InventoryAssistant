# TASK-06D3 — CI Regression Recovery

04/12/2026 (Asia/Saigon). Baseline `e275f5f`, branch
`codex/production-validation-02`, draft PR #25.

## Ba test lỗi

Cả ba ca nằm ở bước `Test` trong job `Analyze and test` của
`Flutter CI` (`.github/workflows/flutter-ci.yml`). Tái hiện 0/3
trên baseline với Flutter 3.47.1 và biến build giống CI.

| Test | Lỗi baseline | Nguyên nhân và bản sửa |
| --- | --- | --- |
| `saving shows loading and disables repeated submission` | `representative_design_test.dart:225` tìm 0 widget `Xác nhận lưu nháp` sau phản hồi lỗi. | Fixture `ServerFailure` thiếu HTTP status. Từ `aee55ae`, lỗi thiếu status được xem là kết quả lưu chưa xác minh. `fd3c80b` dùng HTTP 400 cho lần từ chối đã xác nhận và kiểm thêm thao tác nhấn lặp khi nút đang tắt. |
| `failed save keeps draft and does not show success` | `representative_design_test.dart:275` báo `Bad state: No element` khi tìm thông báo từ chối. | Fixture thiếu status cũng đi vào luồng thử lại cùng yêu cầu. `fd3c80b` mô phỏng HTTP 400, kiểm thông báo nhìn thấy được, số lần gọi, dữ liệu nháp và kết quả chưa lưu. |
| `form imports scanned counts for matching products` | `scanner_navigation_test.dart:188` báo `Bad state: No element` khi tìm `Dòng 2`. | Từ `49d43bb`, Barcode điền sản phẩm vào dòng trống đầu tiên. `e558d12` kiểm `Dòng 1`, đúng sản phẩm, đúng số lượng 2, vị trí còn trống và không có dòng thừa. |

Hai ca lưu nháp đạt ở [run trước bản replay](https://github.com/nhon2511/InventoryAssistant/actions/runs/47153478377)
và lỗi từ [run của aee55ae](https://github.com/nhon2511/InventoryAssistant/actions/runs/47156449668).
Ca Barcode chưa lỗi ở [run của 3dae881](https://github.com/nhon2511/InventoryAssistant/actions/runs/47262207143)
và bắt đầu lỗi tại [run của 49d43bb](https://github.com/nhon2511/InventoryAssistant/actions/runs/47262278535).
Cả ba vẫn xuất hiện ở [baseline trước TASK-06D2](https://github.com/nhon2511/InventoryAssistant/actions/runs/47265037831)
và [sau khi pin SDK](https://github.com/nhon2511/InventoryAssistant/actions/runs/47265576553).

## Kiểm tra local

- **PASS 3/3** Hai test lưu nháp và ca hiện có kiểm giữ dữ liệu/replay
  cùng request sau khi mất phản hồi.
- **PASS 17/17** Test điều hướng scanner và điền số đếm theo dòng phiếu,
  gồm test Barcode đã lỗi.
- **PASS** Analyze hai file test đã sửa. Các thay đổi chỉ nằm ở fixture,
  assertion và tài liệu.

## GitHub Actions tại HEAD sửa test `e558d12`

| Workflow | Kết quả |
| --- | --- |
| Flutter CI, push | **PASS** Analyze, Test và build Web release. [Run](https://github.com/nhon2511/InventoryAssistant/actions/runs/47267139802) |
| Flutter CI, pull_request | **PASS** Log xác nhận cả ba test đã đạt. Build Web release đạt. [Run](https://github.com/nhon2511/InventoryAssistant/actions/runs/47267149907) |
| Backend CI | **PASS** [Run](https://github.com/nhon2511/InventoryAssistant/actions/runs/47267149633) |
| Business Database Integration | **PASS** [Run](https://github.com/nhon2511/InventoryAssistant/actions/runs/47267149614) |
| Supabase Preview | **SKIPPED** Theo trạng thái check trên draft PR #25. |

Không còn blocker CI từ ba ca trong phạm vi. Dừng tại TASK-06D3.
