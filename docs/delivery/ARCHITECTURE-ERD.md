# Kiến trúc và ERD — v1.0.0 candidate

## Thành phần

```mermaid
flowchart LR
  User[ADMIN / MANAGER / STAFF] --> Flutter[Flutter Web / Mobile]
  Flutter --> Riverpod[Riverpod use cases / repositories]
  Riverpod --> Auth[Supabase Auth session / refresh]
  Riverpod -->|Bearer JWT| Nest[NestJS REST]
  Auth -->|JWKS signature / issuer| Nest
  Nest --> Trusted[Trusted role registry]
  Nest --> Prisma[Prisma transactions]
  Prisma --> DB[(Supabase PostgreSQL)]
  Trusted --> DB
  Nest -->|bounded read generation| Gemini[Gemini]
  Flutter -->|self-profile / permitted read only| RLS[Supabase Direct API / RLS]
  RLS --> DB
```

Presentation → domain ← data, DI qua Riverpod; GoRouter giữ navigation. Widgets
không gọi Supabase trực tiếp. Auth cấp session nhưng role đáng tin cậy đọc DB
qua Nest; profiles.role không phải nguồn cấp quyền. Business writes đi Nest,
không Edge Function/RPC legacy. SQL004 thu hồi client DML và scope order reads.

## Transaction nhập/xuất

```mermaid
sequenceDiagram
  participant S as Người tạo
  participant N as Nest
  participant D as PostgreSQL
  participant M as MANAGER/ADMIN
  S->>N: draft(requestId, items, optional FEFO)
  N->>D: validate / lock / allocate concrete LOT / persist PENDING
  Note over D: Draft chưa thay tồn, chưa reserve
  M->>N: review(approve, idempotencyKey)
  N->>D: lock order/stock, check expiry/available, reserve outbound
  D-->>N: CONFIRMED
  S->>N: confirm(lines, idempotencyKey)
  N->>D: atomic stock + reservation + ledger + order + replay response
  D-->>N: COMPLETED
```

Người tạo xác nhận; ADMIN override cần lý do và audit. Review/cancel cần manager
trở lên. Serialization/stale conflict409, không tự retry mutation thiếu contract.
AI chỉ tạo nháp PENDING; không tự approve hoặc cập nhật tồn. FEFO snapshot trong
draft, review kiểm lại; expiry theo ngày kho UTC+7, không HSD xếp cuối.

## ERD theo Prisma và catalog FK của backup production đã restore

Đối chiếu schema.prisma với pg_constraint trên offline restore 02/12/2026.
Đường dưới đây là FK vật lý thực; không tự suy ra FK từ field UUID. Chỉ nêu
fields chính;12 public models, auth.users do Supabase quản lý. Public your_table
legacy không thuộc Prisma/workflow, không được xóa trong release này.

```mermaid
erDiagram
  auth_users ||--o| profiles : id
  auth_users ||--o| trusted_user_roles : user_id
  auth_users o|--o{ warehouse_orders : created_approved_completed_by
  products ||--o{ inventory_items : product_id
  locations ||--o{ inventory_items : location_id
  warehouse_orders ||--o{ warehouse_order_items : order_id
  products ||--o{ warehouse_order_items : product_id
  locations o|--o{ warehouse_order_items : location_id
  warehouse_order_items ||--o| order_inventory_reservations : order_item_id
  inventory_items ||--o{ order_inventory_reservations : inventory_item_id
  warehouse_orders ||--o{ order_admin_override_audit : order_id
  inventory_items ||--o{ stock_ledger : inventory_item_id
  products ||--o{ stock_ledger : product_id
  locations ||--o{ stock_ledger : location_id
  warehouse_orders o|--o{ stock_ledger : order_id
  warehouse_order_items o|--o{ stock_ledger : order_item_id
  products {
    uuid id PK
    string sku UK
    string barcode UK
    int min_safety_stock
  }
  locations {
    uuid id PK
    string location_barcode UK
  }
  inventory_items {
    uuid id PK
    uuid product_id FK
    uuid location_id FK
    string lot_number
    date expiry_date
    int quantity_on_hand
    int quantity_reserved
  }
  warehouse_orders {
    uuid id PK
    string order_code UK
    string type
    string status
    uuid created_by FK
    uuid approved_by FK
    uuid completed_by FK
  }
  warehouse_order_items {
    uuid id PK
    uuid order_id FK
    uuid product_id FK
    uuid location_id FK
    int expected_quantity
    int actual_quantity
  }
  order_inventory_reservations {
    uuid order_item_id PK,FK
    uuid inventory_item_id FK
    int quantity
    string status
  }
  stock_ledger {
    uuid id PK
    uuid inventory_item_id FK
    int delta
    int balance
    uuid created_by
  }
  profiles {
    uuid id PK,FK
    string full_name
    string role
  }
  trusted_user_roles {
    uuid user_id PK,FK
    string role
    string assignment_source
  }
  trusted_role_change_audit {
    uuid id PK
    uuid target_user_id
    uuid actor_id
    string old_role
    string new_role
  }
  order_admin_override_audit {
    uuid id PK
    uuid order_id FK
    uuid actor_id
    string reason
  }
  idempotency_keys {
    uuid scope_id PK
    string key PK
    string request_hash
    string processing_status
    json response
  }
```

trusted_role_change_audit actor/target, trusted_user_roles.granted_by, ledger
created_by, override actor và idempotency scope giữ UUID/audit snapshot nhưng
không có FK trong catalog được kiểm. Không vẽ quan hệ vật lý giả cho chúng.
Composite UNIQUE inventory(product,location,lot) cần chú ý null LOT có thể mơ
hồ; FEFO fail closed khi identity không duy nhất, không tự sửa schema.

## Integrity và trust boundaries

Ledger append-only/no-truncate triggers, signup provisioning, reservations và
idempotency được kiểm bằng DB integration. Stock invariant: on_hand>=reserved>=0.
Một reserved_limit CHECK ở production snapshot vẫn NOT VALID,0 vi phạm khi
restore; không tự validate hoặc thay đổi schema. Backend owner có thể bypass
RLS nên server RBAC/ownership vẫn bắt buộc. RLS bảo vệ Direct API, không thay
thế guards của Nest. Secrets chỉ server/private config, không đưa vào diagrams.

