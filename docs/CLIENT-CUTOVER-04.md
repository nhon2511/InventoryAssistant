# FINAL-RELEASE-04 — Client cutover Web/Mobile

## Kiểm kê source và composition

Kiểm bằng rg trên toàn lib, loại generated files và các List/Map.from không
phải network. Không tuyên bố đã loại mọi Supabase Direct API: Auth/self-profile
và các SELECT được RLS cho phép vẫn hợp lệ.

| File/nhóm | Direct access | Reachability và quyết định |
|---|---|---|
| bootstrap, core/network/supabase_client_provider | Khởi tạo SDK/public Auth config | Hợp lệ; service-role/Gemini key không vào Flutter. |
| auth_remote_datasource | signIn/signUp/signOut/session events; profiles SELECT id=self | Giữ Auth. Nest auth/me/role quyết định role, không tin profiles.role của client. SQL004 giữ self SELECT. |
| inventory_remote_datasource | Products/locations/stock SELECT, stock stream | Legacy read/realtime adapter. Composition hiện tại truyền NestCatalogDataSource và NestStockDataSource cho mọi đọc nghiệp vụ chính. Không fallback khi Nest lỗi. Stream là read-only, không dùng làm quyền ghi. |
| inbound_remote_datasource | orders/order items SELECT | Legacy controller/read contract; create/add/confirm trực tiếp đã throw trước network. Routed inbound screens dùng OrderList/Detail/Form chung và Nest workflow. |
| outbound_remote_datasource | orders SELECT | Legacy read contract; create/confirm trực tiếp bị tắt. Routed outbound dùng Nest workflow. |
| reports_remote_datasource | products/inventory/locations SELECT để aggregate | Legacy ReportsController. Route reports hiện dùng LoadWarehouseReportUseCase qua inventory/orders Nest providers; export Excel/PDF local. |
| ai_remote_datasource | Ba legacy Edge functions, gồm create draft | Implementation cũ còn trong source, không được DI chọn. aiRemoteDataSourceProvider luôn NestAiRemoteDataSource; không fallback Edge. Không coi source cũ là deployment đã xác minh. |
| inventory/order workspace, stocktake, dashboard/report providers | HTTP Nest | CRUD, stock, drafts, review/confirm/cancel, count/ledger/report/dashboard đi Nest. |

Không có transport nghiệp vụ riêng theo kIsWeb trong composition trên. Web và
Android/iOS dùng cùng main.dart, providers, repositories và JWT reader. Android
debug có INTERNET/cleartext để gọi test loopback; release Nest URL phải HTTPS.

## Regression thực tế

- 5 Flutter tests mới: shared composition chọn Nest cho AI/orders/maintenance/
  stocktake; catalog/stock200 và401/403/503 vẫn không gọi Direct inventory adapter.
- Auth Local15 assertions: ADMIN/MANAGER/STAFF password login → refresh → Nest
  trusted role200 → logout204 → refresh đã thu hồi400. Không khẳng định logout
  làm JWT access cũ mất hiệu lực ngay; token tự chứa có thể còn hợp lệ tới expiry.
- Playwright29/29: workflows manual+FEFO, session hết hạn, logout, ba role;
  chặn/phát hiện protected business DML qua REST hoặc legacy Edge calls,0 vi phạm.
  Auth endpoints/self-profile không bị chặn. Không ghi query/token/body vào log.
- Android debug APK build PASS. Sau inventory tìm được AVD Medium Phone;
  đã chạy hidden/read-only/no-snapshot-save,1 integration scenario PASS cho cả
  ADMIN/MANAGER/STAFF: login, role UI, SDK refresh, catalog/controls, logout.
  Đã stop đúng AVD khởi động. Camera/OCR/voice thiết bị thật và iOS chưa nghiệm
  thu; responsive widget tests không thay native/hardware evidence.
- Supabase Realtime/Storage không bật trên stack test; không tuyên bố đã nghiệm
  thu channel realtime hoặc Storage. Core dashboard có snapshot/reload qua Nest.

## Kế hoạch cutover

1. Owner merge/deploy backend được duyệt, ghi SHA Live và kiểm read-only smoke.
2. Build client với HTTPS Nest URL, Auth URL/public anon key đúng project;
   không nhúng database URL/service-role/Gemini key. Không đổi Render env tự động.
3. Kiểm Web login/refresh/logout và nghiệp vụ trên test; native test trên thiết
   bị riêng trước khi nghiệm thu Mobile. Dành maintenance cho bản cũ nếu cần.
4. Owner kiểm kê bản Web đang host, tab/cache cũ, APK/device bản cũ và integrations
   ngoài repo. Repo không thể chứng minh tất cả client đang cài đã cập nhật.
5. Cập nhật/đóng các client Direct DML/legacy RPC trước SQL004. Nếu không thể
   đảm bảo, Owner chấp thuận maintenance: SQL004 sẽ chặn các đường cũ, không
   được mở lại broad grants để tránh lỗi UI.
6. Duyệt SQL004 riêng và post-migration catalog/GET verification. Auth vẫn ở
   Supabase, business writes vẫn Nest; theo dõi401/403/503 riêng biệt.

Rollback client chỉ về bản dùng Nest writes tương thích với backend/PENDING.
Không downgrade về client Direct DML sau SQL004. Runtime Gemini model chỉ xác
minh sau backend deployment được duyệt bằng logs an toàn.
