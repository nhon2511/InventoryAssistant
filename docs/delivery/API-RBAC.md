# API và phân quyền — v1.0.0 candidate

Danh sách đối chiếu32 operations từ OpenAPI /docs-json của Local Nest, cùng
controller decorators/domain guards. Prefix /api/v1, Swagger /docs. A=ADMIN,
M=MANAGER, S=STAFF. JWT lấy từ Supabase Auth, role đọc trusted_user_roles.

## API inventory

| Method | Path sau /api/v1 | Quyền / hành vi |
|---|---|---|
| GET | / | Public application root |
| GET | /health | Public health |
| GET | /health/liveness | Public, process liveness200 |
| GET | /health/readiness | Public, database/dependency200 hoặc503 |
| GET | /auth/me/role | JWT, role server-resolved |
| PUT | /admin/users/{userId}/role | Server ROLE_PROVISIONER_ADMIN_IDS allowlist; role flag ADMIN đơn lẻ chưa đủ |
| GET | /products | A/M/S đọc catalog |
| GET | /products/{id} | A/M/S, UUID hoặc barcode |
| POST | /products | A/M tạo |
| PUT | /products/{id} | A/M sửa |
| DELETE | /products/{id} | A; có tham chiếu bị409 |
| GET | /locations | A/M/S |
| GET | /locations/{id} | A/M/S |
| POST | /locations | A/M |
| PUT | /locations/{id} | A/M |
| DELETE | /locations/{id} | A; có tham chiếu bị409 |
| GET | /inventory/stock | A/M/S, filter productId/locationId |
| POST | /inventory/receive | A/M/S theo contract hiện tại; idempotency/transaction |
| POST | /inventory/ship | A/M/S theo contract hiện tại; available/không âm/idempotency |
| GET | /orders | A/M xem theo filter; S scope người tạo |
| GET | /orders/{id} | A/M; S phiếu mình, khác owner404 |
| POST | /orders/draft | A/M/S; actor từ JWT, requestId stable |
| POST | /orders/{id}/review | A/M; approve/reject PENDING, outbound reserve |
| POST | /orders/{id}/cancel | A/M; cancel CONFIRMED outbound và release reservations |
| POST | /orders/{orderId}/confirm | Người tạo hoặc A override có lý do; phải CONFIRMED |
| POST | /warehouse/counts | A/M; reason, expectedOnHand, countedQuantity, idempotencyKey |
| GET | /warehouse/ledger | A/M/S đọc history, không mutation ledger |
| GET | /warehouse/reports | A/M/S đọc tổng hợp inventory hiện tại |
| GET | /warehouse/dashboard | A/M/S đọc snapshot |
| POST | /ai/parse-intent | A/M/S; read generation, không tạo giao dịch |
| POST | /ai/query-stock | A/M/S; DB read + generation |
| POST | /ai/create-draft | A/M/S; chỉ nháp PENDING có actor, không auto approve/complete |

Stock/ledger/report toàn kho là quyền đọc theo contract hiện tại; ownership scope
áp dụng orders, không tự suy rằng mọi resource đều scope theo creator. Route
receive/ship trực tiếp qua Nest vẫn tồn tại cho ba role; không phải legacy
Supabase RPC. Không thay đổi quyền này ngoài scope release.

## HTTP và idempotency

GET/confirm/cancel/count thành công thường200; create/draft/review POST trong
business tests có201. Không dùng Swagger response description thay bằng chứng
runtime. Body Nest được envelope success/data hoặc success=false/statusCode/
message. API examples/model fields đầy đủ xem Swagger/DTO source.

| HTTP | Nghĩa và xử lý client |
|---|---|
| 400 | DTO/format/extra field không hợp lệ |
| 401 | Token thiếu/không hợp lệ/hết hạn; đăng nhập lại hoặc SDK refresh |
| 403 | Role/ownership action bị từ chối, không coi là session hết hạn |
| 404 | Resource không tồn tại hoặc order ngoài STAFF scope |
| 409 | Stale state, thiếu stock, expired LOT, unique/idempotency mismatch hoặc concurrent conflict |
| 422 | Invariant/domain state không hợp lệ theo endpoint |
| 500 | Unexpected failure, response generic, không raw SQL/credentials |
| 503 | Auth/DB/AI dependency hoặc cấu hình chưa sẵn sàng, không tự logout |

Mutation keys giữ nguyên khi retry cùng một ý định; payload khác phải dùng key
mới. FEFO draft có requestId fingerprint gốc dù server split nhiều LOT. Không
tự retry AI draft, không tạo key mới để che một response bị mất. Completion
update stock/reservation/ledger/order/replay trong cùng transaction.

## SQL004 và Direct API

Auth login/signup/refresh/logout vẫn hợp lệ. Self-profile SELECT và UPDATE chỉ
full_name/phone_number được giữ; không cho đổi role/id. Authenticated đọc
catalog/stock, orders scoped self hoặc trusted manager helper. Business DML và
legacy confirm_outbound_order bị thu hồi. Không đưa service-role vào frontend.

Local31/31 RLS/JWT đã kiểm negative Direct API cho ba role. Production trước
SQL004 vẫn có broad policies và cross-owner STAFF GET200; không suy production
an toàn từ guards Nest. Post-migration production probes ưu tiên catalog/GET,
không tự negative-write hoặc gọi legacy RPC trên dữ liệu thật.

Role administration, ADMIN completion override, inventory ledger và role-change
audits đều phải giữ actor/reason theo contract. Audit UUID không mặc nhiên là
physical FK; xem [ERD](ARCHITECTURE-ERD.md).
