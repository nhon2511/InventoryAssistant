# TASK-06B2 — Gemini Live Business Integration

03/12/2026 (Asia/Saigon), `codex/production-validation-02`, baseline
`84fc29f`. **PASS cho tiêu chí nghiệp vụ kho đã chạy.** Các lượt kiểm
bổ sung metadata runtime có phần **FAIL** như mô tả bên dưới.

## Môi trường và phạm vi

Dùng stack `smartwms-business-e2e-01` đang chạy, kiểm guard về cấu hình,
container ID, volume, network, image và port trước khi kết nối. Do Docker
không publish thực tế các cổng Local dự kiến, dùng hai relay loopback tạm
đến đúng gateway/DB đã kiểm. Nest chạy trong tiến trình riêng, bind loopback,
dùng Auth/JWT và phân quyền DB thật. Readiness PostgreSQL đạt. Đóng Nest và
relay của task sau khi kiểm. Các fixture được tạo riêng qua Nest bằng dữ
liệu synthetic. Không dùng restore sandbox, không reset hoặc đổi schema.

Biên transport chỉ cho phép Gemini API trên đúng model cấu hình với key test,
còn Auth, Nest và PostgreSQL đều Local. AiAssistantService thật, không preload
SDK mock. Khi kiểm nghiệp vụ, chỉ gọi Gemini cho phân loại hoặc sinh câu trả
lời tồn. Luồng lưu phiếu dùng `/orders/draft` với thao tác xác nhận rõ ràng,
theo luồng form hiện hành. Không dùng endpoint legacy để mô phỏng việc lưu
từ Flutter.

## Kết quả live và đối soát PostgreSQL

| Tiêu chí | Kết quả đã quan sát |
|---|---|
| Hiểu tiếng Việt và structured intent | **PASS.** Phân loại hỏi tồn, nháp nhập, nháp xuất và câu thiếu thông tin đạt HTTP 200 ở lượt tương ứng. SKU, số lượng, vị trí, LOT và HSD của hai nháp khớp dữ liệu synthetic. Câu thiếu dữ liệu không sinh SKU hoặc số lượng. |
| Query-stock | **PASS.** HTTP 200, JSON item và câu trả lời có số tồn khả dụng 15, khớp PostgreSQL đã đối chiếu. SKU không tồn tại trả HTTP 200 với danh sách rỗng và thông báo tiếng Việt. |
| Nháp nhập/xuất | **PASS.** Gemini phân loại xong chưa tạo phiếu. Lưu form rõ ràng qua API tạo hai phiếu `PENDING`, mỗi phiếu có đúng owner, sản phẩm, vị trí, LOT/HSD, số lượng 4/3 và số lượng thực 0 theo PostgreSQL. |
| Quyền và duyệt | **PASS.** JWT thật xác nhận ADMIN/MANAGER/STAFF theo role DB; thiếu JWT 401. STAFF lưu nháp được và bị từ chối duyệt cả hai phiếu (403). MANAGER duyệt nhập và ADMIN duyệt xuất (201), `approved_by` khớp. |
| Tồn/ledger và hoàn tất | **PASS.** Preview và lưu nháp giữ tồn thực 15, giữ chỗ 0 và ledger 1 dòng từ fixture setup. Duyệt nhập chưa nhập tồn. Duyệt xuất tạo reservation 3, tồn thực và ledger giữ nguyên. Hủy xuất trả reservation về 0. Không gọi hoàn tất giao dịch. |
| Thiếu hoặc sai dữ liệu | **PASS.** SKU không tồn tại/thiếu dữ liệu không tạo nháp trong luồng đã kiểm. Endpoint cũ trả yêu cầu bổ sung khi chỉ có vị trí và số lượng, số lượng phiếu PostgreSQL giữ nguyên. |

Lượt query đạt 21/22 assertion (ca thiếu dữ liệu gặp 503). Lượt phiếu tiếp theo
đạt **42/42 assertion nghiệp vụ** và ca thiếu dữ liệu đã thành công. Assertion
thứ 43 về log runtime thất bại vì harness ghép context vào chuỗi JSON nên
không parse được event. Giữ các lần thất bại trong báo cáo. Trong các lượt
kiểm có tổng **12 request generation** thực đến Google, gồm 6 HTTP 200,
2 HTTP 503 và 4 lần chạm giới hạn chờ. Lượt cứu metadata sau khi chỉnh bộ thu
log vẫn timeout, vì vậy **modelVersion ở success log của B2 chưa xác nhận**.
Model cấu hình và URL gửi đi được kiểm trong guard, modelVersion thực đã được
chứng minh ở [B1](TASK-06B1-GEMINI-LIVE-CONFIGURATION.md) và không suy diễn
thành evidence mới. Không tăng retry, timeout hoặc gọi thêm.
Log được giữ trong bộ nhớ của runner; chỉ xuất nhãn kiểm tra, status, thời
gian và mã lỗi đã lọc. Không xuất key, token, prompt hay raw stock rows.

## Bản sửa và kiểm hồi quy

- `85820ea`: API nháp legacy từ chối thiếu sản phẩm hoặc số lượng không
  hợp lệ trước khi tra catalog. Trước đó, chỉ có vị trí có thể dẫn đến lọc
  sản phẩm rỗng, và `parseInt` có thể cắt cụt số lượng thập phân.
- `71b1933`: NLU giữ LOT/HSD có trong yêu cầu. Preview Flutter giữ hai trường
  này và nhận mã vị trí. Thiếu loại phiếu hoặc HSD sai bị chặn. Form xuất chỉ
  gợi ý dòng tồn nếu khớp LOT/HSD duy nhất và vẫn cho người dùng chọn trước
  khi lưu. Không lưu phiếu tự động.
- Backend build/lint và service tests **14/14**, Flutter analyze và targeted
  **13/13** đạt. Test UI dùng fixture để kiểm đường handoff và chọn LOT. Live
  E2E chạy ở biên HTTP Nest và PostgreSQL, không chạy Flutter UI với Gemini
  live. Các số test fixture không được tính vào số request live.

Dừng tại [checkpoint TASK-06B2](PROJECT-COMPLETION-CHECKPOINT.md).
