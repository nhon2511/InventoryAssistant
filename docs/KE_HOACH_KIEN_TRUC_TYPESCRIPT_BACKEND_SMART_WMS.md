# KẾ HOẠCH KIẾN TRÚC CHUYỂN ĐỔI TYPESCRIPT BACKEND (NestJS) — SMART WMS

---

## 1. Kiến trúc tổng thể: Flutter — NestJS — Supabase

Mô hình kiến trúc mới thiết lập **NestJS làm trung tâm xử lý nghiệp vụ (Business Logic Authority)**, đồng thời giữ nguyên **Flutter** làm client và **Supabase PostgreSQL** làm cơ sở dữ liệu cùng các dịch vụ hạ tầng chuyên biệt (Auth, Realtime, Storage).

```mermaid
flowchart TB
    subgraph Client_Layer ["Client Layer (Flutter Client)"]
        FlutterApp["Flutter Mobile App & Web Admin\n(Riverpod + Clean Architecture)"]
    end

    subgraph API_Gateway ["Backend Layer (NestJS TypeScript)"]
        NestJS["NestJS API Gateway & Domain Services\n- Global ValidationPipe & ExceptionFilter\n- Supabase JWT Guard & RBAC Guard\n- ACID Transaction Managers\n- Cache & Rate Limiting"]
    end

    subgraph Supabase_Infra ["Supabase Cloud / PostgreSQL Infrastructure"]
        SupabaseAuth["Supabase Auth\n(GoTrue Identity Provider)"]
        SupabaseDB[("PostgreSQL Database\n- Public Schema (Tables & Constraints)\n- pgvector Semantic Search\n- Supavisor Connection Pool")]
        SupabaseRealtime["Supabase Realtime Engine\n(PostgreSQL WAL Change Stream)"]
        SupabaseStorage["Supabase Storage\n(S3-compatible Object Store)"]
    end

    subgraph External_AI ["External AI Services"]
        LLM["Google Gemini 1.5 / OpenAI GPT-4o-mini"]
    end

    %% Client Interactions
    FlutterApp -->|"1. Auth Sign In / Refresh"| SupabaseAuth
    FlutterApp -->|"2. REST API (Bearer JWT)"| NestJS
    FlutterApp -->|"3. WSS Realtime (Stock Stream)"| SupabaseRealtime
    FlutterApp -->|"4. Direct Upload (Images / Documents)"| SupabaseStorage

    %% Backend Interactions
    NestJS -->|"Verify JWT & Claims"| SupabaseAuth
    NestJS -->|"ACID Queries & Row Locks (Supavisor: 6543)"| SupabaseDB
    NestJS -->|"AI Function Calling & Vector Query"| LLM
    LLM -->|"Structured JSON Result"| NestJS

    %% DB to Realtime
    SupabaseDB -.->|"Postgres Changes (WAL)"| SupabaseRealtime
```

### Nguyên tắc bảo toàn Frontend Flutter:
- **Clean Architecture của Flutter không bị phá vỡ**: Toàn bộ UI (`presentation/`), Controllers (`presentation/controllers/`), Domain Entities (`domain/entities/`), và Repository Contracts (`domain/repositories/`) **giữ nguyên 100%**.
- **Chỉ thay đổi tầng Data Adapter**: Thay vì dùng `SupabaseRemoteDataSource` giao tiếp trực tiếp với PostgREST qua Supabase Flutter SDK, Flutter bổ sung `NestRestDataSource` (dùng `http` hoặc `dio`) để gọi API NestJS và chuyển kết quả thành các Model hiện có.
- Hai repository đang ở trạng thái Pending (`PendingInventoryMaintenanceRepository` và `PendingOrderWorkflowRepository`) sẽ được chuyển sang implementation thật gọi NestJS API mà không thay đổi bất kỳ logic màn hình nào.

---

## 2. Sơ đồ luồng dữ liệu và Authentication

### 2.1. Luồng Xác thực (Authentication) & RBAC Verification

Hệ thống tận dụng **Supabase Auth** để quản lý Identity, User Lifecycle và cấp phát JWT. NestJS xác thực tính toàn vẹn của token mà không cần lưu mật khẩu người dùng.

```mermaid
sequenceDiagram
    autonumber
    actor User as Người dùng (Admin / Manager / Staff)
    participant Client as Flutter App
    participant Auth as Supabase Auth (GoTrue)
    participant Nest as NestJS Backend
    participant DB as Supabase PostgreSQL

    User->>Client: Nhập Email & Password
    Client->>Auth: signInWithPassword(email, password)
    Auth-->>Client: Session { access_token (JWT), refresh_token, user }
    Note over Client: Lưu access_token vào Secure Storage

    User->>Client: Thực hiện thao tác nghiệp vụ (VD: Duyệt phiếu xuất)
    Client->>Nest: HTTP POST /api/v1/orders/:id/review (Headers: Bearer <access_token>)
    Note over Nest: 1. JwtAuthGuard trích xuất Bearer Token<br/>2. Xác thực chữ ký JWT bằng Supabase JWT Secret / JWKS<br/>3. Trích xuất sub (user_id)
    Nest->>DB: Query bảng profiles (hoặc Redis Cache) theo user_id
    DB-->>Nest: Trả về Profile { id, full_name, role: 'MANAGER' }
    Note over Nest: 4. RolesGuard kiểm tra: Role 'MANAGER' có khớp @Roles('ADMIN', 'MANAGER')?
    alt Quyền hợp lệ
        Nest->>Nest: Thực thi Transaction nghiệp vụ
        Nest-->>Client: HTTP 200 OK { success: true, data: WarehouseOrder }
    else Không đủ quyền (Role = STAFF)
        Nest-->>Client: HTTP 403 Forbidden { errorCode: 'FORBIDDEN_RESOURCE' }
    end
```

### 2.2. Luồng Xử lý Nghiệp vụ Nhập/Xuất & Cập nhật Realtime

```mermaid
sequenceDiagram
    autonumber
    actor Staff as Thủ kho (Mobile)
    participant App as Flutter App
    participant Nest as NestJS API
    participant DB as PostgreSQL
    participant Realtime as Supabase Realtime
    actor Manager as Quản lý (Web Dashboard)

    Manager->>Realtime: WSS Subscribe channel `inventory_items`
    Staff->>App: Quét mã hoàn tất đơn hàng nhập kho
    App->>Nest: POST /api/v1/orders/:id/confirm (Idempotency-Key: UUID)
    Note over Nest: Bắt đầu Transaction (READ COMMITTED)<br/>- Khóa dòng phiếu warehouse_orders FOR UPDATE<br/>- Khóa dòng inventory_items FOR UPDATE<br/>- Tăng quantity_on_hand<br/>- Ghi nhật ký vào stock_ledger<br/>- Đổi status = COMPLETED
    Nest->>DB: COMMIT TRANSACTION
    DB-->>Nest: Transaction thành công
    DB-)Realtime: PostgreSQL WAL kích hoạt trigger phát sự kiện UPDATE
    Realtime-)Manager: Broadcast payload { table: 'inventory_items', new: {...} }
    Note over Manager: Dashboard tự động cập nhật số liệu không cần reload
    Nest-->>App: HTTP 200 { success: true, message: 'Đã hoàn tất nhập kho' }
```

---

## 3. Cấu trúc thư mục Backend NestJS

Cấu trúc dự án tuân thủ module-based của NestJS, phân tách rõ ràng giữa Core, Common và Feature modules:

```text
backend/
├── dist/
├── node_modules/
├── prisma/                          # hoặc src/database/ (tùy ORM)
│   ├── schema.prisma                # Schema định nghĩa khớp với Supabase PostgreSQL
│   └── migrations/                  # Migration history
├── src/
│   ├── common/                      # Dùng chung toàn hệ thống
│   │   ├── constants/               # Error codes, pagination limits, order prefixes
│   │   ├── decorators/              # @CurrentUser(), @Roles(), @IdempotencyKey()
│   │   ├── filters/                 # AllExceptionsFilter, PrismaClientExceptionFilter
│   │   ├── guards/                  # JwtAuthGuard, RolesGuard
│   │   ├── interceptors/            # TransformResponseInterceptor, LoggingInterceptor
│   │   ├── pipes/                   # Custom ValidationPipe, ParseUUIDPipe
│   │   └── utils/                   # Code generator, date formatters
│   ├── config/                      # NestJS ConfigModule (env validation với Joi/Zod)
│   │   ├── app.config.ts
│   │   ├── supabase.config.ts
│   │   └── database.config.ts
│   ├── core/                        # Core providers
│   │   ├── database/                # PrismaModule / TypeOrmModule + Supavisor pool
│   │   └── logger/                  # Pino hoặc Winston structured logger
│   ├── modules/                     # Business Feature Modules
│   │   ├── auth/                    # Supabase JWT passport strategy, Profile cache
│   │   │   ├── auth.module.ts
│   │   │   ├── auth.controller.ts
│   │   │   ├── auth.service.ts
│   │   │   ├── strategies/jwt.strategy.ts
│   │   │   └── dto/
│   │   ├── products/                # Quản lý danh mục & thông tin sản phẩm
│   │   │   ├── products.module.ts
│   │   │   ├── products.controller.ts
│   │   │   ├── products.service.ts
│   │   │   └── dto/create-product.dto.ts, update-product.dto.ts
│   │   ├── locations/               # Quản lý vị trí kệ/bin & barcode vị trí
│   │   │   ├── locations.module.ts
│   │   │   ├── locations.controller.ts
│   │   │   ├── locations.service.ts
│   │   │   └── dto/
│   │   ├── inventory/               # Tra cứu tồn kho, safety stock, real-time snapshot
│   │   │   ├── inventory.module.ts
│   │   │   ├── inventory.controller.ts
│   │   │   ├── inventory.service.ts
│   │   │   └── dto/
│   │   ├── orders/                  # Workflow phiếu xuất/nhập, draft atomic, review
│   │   │   ├── orders.module.ts
│   │   │   ├── orders.controller.ts
│   │   │   ├── orders.service.ts
│   │   │   ├── order-workflow.service.ts
│   │   │   └── dto/create-order-draft.dto.ts, review-order.dto.ts
│   │   ├── stock-transactions/      # Engine giao dịch kho & Sổ cái (Stock Ledger)
│   │   │   ├── stock-transactions.module.ts
│   │   │   ├── stock-transactions.service.ts
│   │   │   └── entities/stock-ledger.entity.ts
│   │   ├── reports/                 # Server-side Aggregation, Xuất file Excel/PDF
│   │   │   ├── reports.module.ts
│   │   │   ├── reports.controller.ts
│   │   │   ├── reports.service.ts
│   │   │   └── builders/excel.builder.ts, pdf.builder.ts
│   │   └── ai-assistant/            # NLU, LLM Integration, pgvector semantic search
│   │       ├── ai-assistant.module.ts
│   │       ├── ai-assistant.controller.ts
│   │       ├── ai-assistant.service.ts
│   │       └── prompts/
│   ├── app.module.ts
│   └── main.ts                      # Bootstrap: CORS, Swagger, Global Pipes
├── test/                            # E2E & Integration tests
│   ├── app.e2e-spec.ts
│   ├── orders.e2e-spec.ts
│   └── jest-e2e.json
├── .env.example
├── .eslintrc.js
├── docker-compose.yml
├── Dockerfile
├── nest-cli.json
├── package.json
└── tsconfig.json
```

---

## 4. Danh sách REST API Endpoints

Chuẩn hóa toàn bộ REST API theo prefix `/api/v1`, định dạng JSON thống nhất:
- Response chuẩn: `{ "success": true, "data": ..., "meta": { ... } }`
- Error chuẩn: `{ "success": false, "statusCode": 400, "errorCode": "INVALID_BARCODE", "message": "...", "timestamp": "..." }`

### 4.1. Authentication & Profile Module (`/api/v1/auth`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/auth/sync-profile` | Authenticated | Đồng bộ/tạo record profile sau khi đăng ký qua Supabase Auth |
| `GET` | `/api/v1/auth/me` | Authenticated | Lấy thông tin người dùng hiện tại & quyền (Role) |
| `PATCH`| `/api/v1/auth/me` | Authenticated | Cập nhật thông tin cá nhân (Full name, phone) |

### 4.2. Products Module (`/api/v1/products`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/products` | All Roles | Danh sách sản phẩm (có query: `search`, `page`, `limit`) |
| `GET` | `/api/v1/products/:id` | All Roles | Chi tiết sản phẩm theo UUID |
| `GET` | `/api/v1/products/barcode/:barcode` | All Roles | Tra cứu sản phẩm theo mã Barcode |
| `POST` | `/api/v1/products` | ADMIN | Thêm sản phẩm mới (Mở khóa `PendingInventoryMaintenanceRepository`) |
| `PUT` | `/api/v1/products/:id` | ADMIN | Sửa thông tin sản phẩm |
| `DELETE`| `/api/v1/products/:id` | ADMIN | Xóa sản phẩm (Kiểm tra chặn nếu đã có giao dịch/tồn kho) |

### 4.3. Locations Module (`/api/v1/locations`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/locations` | All Roles | Danh sách vị trí kệ hàng |
| `GET` | `/api/v1/locations/barcode/:barcode` | All Roles | Tìm vị trí theo barcode (VD: `A-01-R1-B01`) |
| `POST` | `/api/v1/locations` | ADMIN | Thêm vị trí mới |
| `PUT` | `/api/v1/locations/:id` | ADMIN | Cập nhật thông tin vị trí / tải trọng tối đa |
| `DELETE`| `/api/v1/locations/:id` | ADMIN | Xóa vị trí (Chặn nếu đang có hàng tồn) |

### 4.4. Inventory Module (`/api/v1/inventory`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/inventory` | All Roles | Danh sách tồn kho theo vị trí (phân trang) |
| `GET` | `/api/v1/inventory/by-product/:productId` | All Roles | Danh sách vị trí lưu trữ và số lượng của 1 SKU |
| `GET` | `/api/v1/inventory/alerts/low-stock` | All Roles | Danh sách sản phẩm có tồn kho thấp hơn `min_safety_stock` |

### 4.5. Orders & Workflow Module (`/api/v1/orders`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/orders` | All Roles | Danh sách phiếu kho (query: `type=INBOUND\|OUTBOUND`, `status`, `page`) |
| `GET` | `/api/v1/orders/:id` | All Roles | Chi tiết phiếu kho kèm line items |
| `POST` | `/api/v1/orders/draft` | All Roles | **Lưu nháp nguyên tử (Atomic Draft)** đa dòng + Idempotency (thay thế `PendingOrderWorkflowRepository.saveDraft`) |
| `POST` | `/api/v1/orders/:id/review` | ADMIN, MANAGER | **Duyệt hoặc từ chối phiếu** (Compare-and-set trạng thái `DRAFT` $\to$ `CONFIRMED` hoặc `CANCELLED`) |
| `POST` | `/api/v1/orders/:id/process` | STAFF, MANAGER | Chuyển đơn sang trạng thái `PROCESSING` để tiến hành quét Pick/Receive |
| `POST` | `/api/v1/orders/:id/confirm` | All Roles | **Xác nhận hoàn tất (Chạy Transaction trừ/cộng tồn kho & ghi Ledger)** |

### 4.6. Reports Module (`/api/v1/reports`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/reports/inventory-summary` | MANAGER, ADMIN | Server-side aggregate báo cáo tồn kho (thay thế join in-memory ở Flutter) |
| `GET` | `/api/v1/reports/export/excel` | MANAGER, ADMIN | Xuất file Excel `.xlsx` trực tiếp từ máy chủ |
| `GET` | `/api/v1/reports/export/pdf` | MANAGER, ADMIN | Xuất file PDF bảng tổng hợp |

### 4.7. AI Assistant Module (`/api/v1/ai`)
| Method | Endpoint | Quyền hạn | Mô tả |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/ai/parse-intent` | All Roles | Trích xuất ý định và thực thể từ chuỗi văn bản/giọng nói |
| `POST` | `/api/v1/ai/query-stock` | All Roles | Hỏi đáp ngôn ngữ tự nhiên về thông tin tồn kho |
| `POST` | `/api/v1/ai/draft-order` | All Roles | Tự động tạo bản nháp phiếu từ thông tin AI bóc tách |

---

## 5. Database Transaction Strategy (PostgreSQL Isolation & Concurrency)

Vấn đề cốt lõi hiện tại ở Flutter là `confirmInbound` chỉ sửa `status = COMPLETED` mà không tăng tồn kho, còn `confirmOutbound` gọi trực tiếp RPC không có cơ chế quản lý idempotent request.

NestJS sẽ quản lý giao dịch ở mức **Database Transaction** với Isolation Level và Pessimistic Locking rõ ràng:

### 5.1. Bảng bổ sung: Sổ cái kho (`stock_ledger`)
Để tính toán được tồn đầu kỳ, tồn cuối kỳ và lịch sử biến động, cần bổ sung bảng `stock_ledger` (Read-only, Append-only):
```sql
CREATE TABLE public.stock_ledger (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID REFERENCES public.warehouse_orders(id),
    product_id UUID NOT NULL REFERENCES public.products(id),
    location_id UUID NOT NULL REFERENCES public.locations(id),
    lot_number TEXT,
    quantity_delta INT NOT NULL, -- Số dương khi nhập (+), số âm khi xuất (-)
    balance_after INT NOT NULL,  -- Tồn tức thời sau giao dịch
    transaction_type order_type NOT NULL,
    performed_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

### 5.2. Transaction Nhập Kho (Inbound Confirmation)
- **Isolation Level**: `READ COMMITTED`.
- **Logic thực thi trong Transaction**:
  1. Khóa dòng phiếu: `SELECT status FROM warehouse_orders WHERE id = $1 FOR UPDATE`. Kiểm tra `status == 'PROCESSING'`.
  2. Duyệt qua từng dòng `warehouse_order_items`:
     - Khóa dòng hoặc UPSERT vào `inventory_items`:
       ```sql
       INSERT INTO public.inventory_items (product_id, location_id, lot_number, quantity_on_hand, updated_at)
       VALUES ($product_id, $location_id, $lot_number, $actual_qty, NOW())
       ON CONFLICT (product_id, location_id, lot_number)
       DO UPDATE SET
           quantity_on_hand = inventory_items.quantity_on_hand + EXCLUDED.quantity_on_hand,
           updated_at = NOW()
       RETURNING quantity_on_hand;
       ```
     - Thêm dòng vào `stock_ledger` với `quantity_delta = +actual_qty`.
  3. Cập nhật trạng thái phiếu: `UPDATE warehouse_orders SET status = 'COMPLETED', updated_at = NOW() WHERE id = $1`.

### 5.3. Transaction Xuất Kho (Outbound Picking & Confirmation)
- **Isolation Level**: `REPEATABLE READ` (hoặc `READ COMMITTED` kết hợp `SELECT ... FOR UPDATE`).
- **Phòng chống Race Condition (Tranh chấp tồn kho)**:
  1. Khóa dòng phiếu `warehouse_orders` bằng `FOR UPDATE`.
  2. Với từng mặt hàng xuất:
     ```sql
     SELECT id, quantity_on_hand, quantity_reserved
     FROM public.inventory_items
     WHERE product_id = $product_id AND location_id = $location_id AND (lot_number = $lot_number OR lot_number IS NULL)
     FOR UPDATE;
     ```
  3. **Kiểm tra nghiệp vụ (Invariants)**:
     - Nếu không tìm thấy dòng kho $\to$ Rollback với lỗi `ITEM_NOT_FOUND_IN_LOCATION`.
     - Nếu `(quantity_on_hand - actual_qty) < 0` $\to$ Rollback với lỗi `INSUFFICIENT_STOCK`.
  4. Trừ số lượng:
     ```sql
     UPDATE public.inventory_items
     SET quantity_on_hand = quantity_on_hand - $actual_qty,
         updated_at = NOW()
     WHERE id = $item_id
     RETURNING quantity_on_hand;
     ```
  5. Ghi vào `stock_ledger` với `quantity_delta = -$actual_qty`.
  6. Chuyển trạng thái đơn thành `COMPLETED`.

### 5.4. Cơ chế chống trùng lặp yêu cầu (Idempotency Key)
- Client truyền header: `Idempotency-Key: <UUID>`.
- NestJS kiểm tra bảng `idempotency_keys` (hoặc Redis). Nếu key đã xử lý thành công, trả về ngay response đã lưu, không thực thi lại transaction.

---

## 6. Đề xuất phương án ORM/Query với Schema hiện tại

| Tiêu chí | **Prisma ORM (Khuyên dùng chính)** | **TypeORM** | **Kysely / Drizzle (Query Builder)** |
| :--- | :--- | :--- | :--- |
| **Độ khớp Schema** | `npx prisma db pull` tự động đọc chính xác cấu trúc PostgreSQL của Supabase | Cần viết class Entity TypeScript bằng tay, dễ lệch kiểu dữ liệu | Cần sinh schema type tự động từ DB |
| **Type-Safety** | Sinh 100% Client type-safe từ database schema | Type-safety mức trung bình | Type-safety cao |
| **Transaction & Locking** | Hỗ trợ `$transaction` tương tác; hỗ trợ `$queryRaw` khi cần khóa dòng `FOR UPDATE` | Hỗ trợ `QueryRunner` và pessimistic lock native | Hỗ trợ tốt các câu SQL phức tạp |
| **Bảo trì** | Cú pháp gọn, tài liệu phong phú, tích hợp NestJS rất mượt | ORM lâu đời trong NestJS nhưng cấu hình migration rườm rà | Phù hợp dự án đòi hỏi tối ưu truy vấn thủ công |

**Quyết định đề xuất**:
- Sử dụng **Prisma ORM** làm lớp truy cập dữ liệu chính (`PrismaService` trong NestJS).
- Đối với các transaction đòi hỏi khóa dòng phức tạp (`SELECT ... FOR UPDATE`), sử dụng Prisma Interactive Transactions kết hợp `prisma.$queryRaw` để đảm bảo tính an toàn tuyệt đối của nghiệp vụ kho.
- Kết nối tới Supabase thông qua **Supavisor Connection Pool** (Port `6543`, Transaction mode).

---

## 7. Chiến lược kết hợp Supabase Realtime và NestJS

Một ưu điểm lớn của kiến trúc này là **không cần loại bỏ Supabase Realtime**:

1. **Flutter tiếp tục nghe trực tiếp từ Supabase Realtime**:
   - Khi NestJS thực thi các câu lệnh `UPDATE` hoặc `INSERT` trên PostgreSQL, cơ chế **Logical Replication / Write-Ahead Log (WAL)** của PostgreSQL tự động kích hoạt publication `supabase_realtime`.
   - Supabase Realtime Server tự động broadcast thay đổi xuống các Flutter client đang lắng nghe (đặc biệt là Web Admin Dashboard và màn hình Danh sách Tồn kho).
   - **Lợi ích**: Giữ nguyên toàn bộ code `subscribeInventoryRealtime()` hiện tại của Flutter!
2. **NestJS đóng vai trò Broadcast Event nâng cao (khi cần)**:
   - Sử dụng `@supabase/supabase-js` từ NestJS Service để broadcast các custom notification (ví dụ: thông báo có phiếu mới cần duyệt) qua Realtime Broadcast channels nếu không muốn can thiệp database trigger.

---

## 8. Môi trường Development, Staging và Production

```mermaid
flowchart LR
    subgraph Local_Dev ["1. Development (Local)"]
        FlutterLocal["Flutter (Chrome / Emulators)"]
        NestLocal["NestJS (localhost:3000)"]
        SupabaseCLI["Supabase Local CLI (Docker)\n- Local Postgres:54322\n- Local Auth:54321"]
        FlutterLocal --> NestLocal --> SupabaseCLI
    end

    subgraph Staging_Env ["2. Staging (Cloud)"]
        FlutterStaging["Flutter Preview Web\n(Vercel / Firebase Hosting)"]
        NestStaging["NestJS Staging App\n(Render / Railway / AWS ECS)"]
        SupabaseStaging["Supabase Staging Project\n(Cloud Free / Pro Tier)"]
        FlutterStaging --> NestStaging --> SupabaseStaging
    end

    subgraph Prod_Env ["3. Production (Cloud)"]
        FlutterProd["Mobile App (Store) & Web Admin"]
        NestProd["NestJS Production Cluster\n(Docker + Auto Scaling)"]
        SupabaseProd["Supabase Production Project\n(Supavisor Pooling: 6543)"]
        FlutterProd --> NestProd --> SupabaseProd
    end
```

### Quản lý biến môi trường:
- `development`: `.env.development` (kết nối Supabase Local CLI hoặc Staging Sandbox).
- `staging`: `.env.staging` (chạy kiểm thử E2E tích hợp giữa Flutter Web Preview và NestJS Staging).
- `production`: Cấu hình qua Cloud Environment Variables (không commit lên Git).

---

## 9. Cập nhật Roadmap P4–P9 (TypeScript Backend Transition)

Roadmap tổng thể được điều chỉnh để phản ánh giai đoạn xây dựng backend TypeScript:

- **P1 – P3 (Hoàn tất)**:
  - *P1*: Thiết lập Clean Architecture, Riverpod, GoRouter, Auth UI & Base Tokens.
  - *P2*: Sản phẩm, Vị trí, Tồn kho UI & Preview Fixtures.
  - *P3*: Phiếu Nhập/Xuất nhiều dòng, Scanner UI, AI Chat UI & Mock Preview Handover.
- **P4: NestJS Foundation & Supabase Auth RBAC (Tuần 1)**:
  - Khởi tạo repo backend NestJS, cấu hình TypeScript, Linter, Dockerfile.
  - Kết nối Supabase PostgreSQL qua Prisma.
  - Cài đặt `JwtAuthGuard`, `RolesGuard` xác thực JWT từ Supabase Auth.
- **P5: Master Data & Maintenance APIs (Tuần 2)**:
  - Xây dựng Module Sản phẩm (CRUD, unique SKU/barcode, validation).
  - Xây dựng Module Vị trí kệ (Zone-Aisle-Rack-Bin, location barcode).
  - Cung cấp API thay thế `PendingInventoryMaintenanceRepository` của Flutter.
- **P6: Core Warehouse Workflow & Stock Ledger Engine (Tuần 3)**:
  - Module Orders: Tạo phiếu nháp đa dòng nguyên tử (`saveDraft` idempotent).
  - Review phiếu (Compare-and-set: `reviewOrder`).
  - Giao dịch hoàn tất nhập/xuất kho (ACID Transactions, `SELECT FOR UPDATE`, `stock_ledger`).
  - Cung cấp API thay thế `PendingOrderWorkflowRepository`.
- **P7: AI Assistant Service & Semantic Search (Tuần 4)**:
  - Chuyển đổi logic từ Deno Edge Functions sang NestJS Service.
  - Tích hợp LangChain / OpenAI / Gemini SDK với JSON Schema chuẩn.
  - Tích hợp `pgvector` trên Supabase PostgreSQL để tra cứu SKU thông minh theo ngôn ngữ tự nhiên.
- **P8: Server-side Aggregated Reports & Realtime Verification (Tuần 5)**:
  - Viết truy vấn SQL tổng hợp tồn kho, loại bỏ việc Flutter kéo 3 bảng về client.
  - API xuất báo cáo Excel (`exceljs`) và PDF (`pdfkit`/`puppeteer`).
  - Kiểm thử khả năng đồng bộ Realtime giữa database write của NestJS và subscriber của Flutter.
- **P9: Flutter E2E Integration, Acceptance & Deployment (Tuần 6)**:
  - Bổ sung `NestRestDataSource` trong Flutter để kết nối API thật.
  - Chạy toàn bộ 103 widget tests hiện có của Flutter với mock adapter.
  - Kiểm thử liên thông 17 User Stories trên thiết bị thật.
  - Triển khai NestJS lên môi trường Staging/Production.

---

## 10. Micro-Task Backlog chi tiết

| Task ID | Tiêu đề Task | Dependencies | Tiêu chí nghiệm thu (Acceptance Criteria) | Kế hoạch Test |
| :--- | :--- | :--- | :--- | :--- |
| **TASK-P4-01** | Setup NestJS Scaffolding & Prisma Config | Không | Khởi tạo source NestJS, kết nối thành công Supabase DB qua Prisma, script test kết nối xanh. | Unit test DB Connection |
| **TASK-P4-02** | Supabase JWT Passport Strategy & RBAC Guard | TASK-P4-01 | Giải mã hợp lệ Supabase JWT; chặn request không token (401); chặn sai Role (403). | Unit test Guard, E2E test Auth |
| **TASK-P5-01** | Product Management CRUD Module | TASK-P4-02 | CRUD sản phẩm; check trùng SKU/Barcode; validate dữ liệu đầu vào. | E2E Product Controller test |
| **TASK-P5-02** | Location Hierarchy & Barcode Module | TASK-P4-02 | Tạo vị trí chuẩn Zone-Aisle-Rack-Bin; sinh barcode duy nhất; validate tải trọng. | E2E Location Controller test |
| **TASK-P6-01** | Atomic Draft Order Creation API | TASK-P5-01, P5-02 | Lưu nguyên tử header + line items trong 1 transaction; kiểm tra Idempotency-Key. | Concurrency & Idempotency test |
| **TASK-P6-02** | Order Review Compare-and-Set API | TASK-P6-01 | Admin/Manager duyệt hoặc từ chối phiếu; trạng thái chuyển DRAFT $\to$ CONFIRMED / CANCELLED. | State machine transition test |
| **TASK-P6-03** | Inbound Transaction & Stock Ledger | TASK-P6-02 | Khóa dòng; tăng tồn kho; tự động ghi lịch sử `stock_ledger`; trạng thái $\to$ COMPLETED. | ACID Transaction test |
| **TASK-P6-04** | Outbound Transaction with Row Locking | TASK-P6-02 | `SELECT ... FOR UPDATE`; chặn xuất vượt tồn; trừ tồn kho; ghi `stock_ledger`. | Concurrency Over-pick test |
| **TASK-P7-01** | AI NLU & Structured Intent Parsing | TASK-P4-02 | Trích xuất đúng 4 thực thể (Action, SKU, Qty, Location); JSON schema strict mode. | Intent benchmark test (100 câu) |
| **TASK-P7-02** | Semantic Stock Query (pgvector) | TASK-P7-01, P5-01 | Tìm kiếm sản phẩm bằng ngôn ngữ tự nhiên sử dụng vector embeddings. | Vector search accuracy test |
| **TASK-P8-01** | Server-side Inventory Aggregation API | TASK-P6-03, P6-04 | Query SQL gom nhóm tồn theo sản phẩm & vị trí trong $< 100\text{ms}$; phân trang chuẩn. | Performance & Query plan test |
| **TASK-P8-02** | Server-side Excel & PDF Export Engine | TASK-P8-01 | Sinh file Excel `.xlsx` và PDF trong $< 2.0\text{s}$ cho 5,000 bản ghi. | Benchmark xuất file |
| **TASK-P9-01** | Flutter REST Datasource Implementation | TASK-P5 to P8 | Viết DataSources trong Flutter gọi NestJS API; implement hoàn thiện 2 Pending Repositories. | Flutter Unit & Widget tests |
| **TASK-P9-02** | E2E Integration & 17 User Stories QA | TASK-P9-01 | Toàn bộ luồng từ Mobile $\to$ NestJS $\to$ DB $\to$ Realtime Dashboard chạy thông suốt. | E2E Regression QA checklist |

---

## 11. Git Branching và Atomic Commit Strategy

### 11.1. Chiến lược phân nhánh (Branching Strategy)
- Nhánh `main`: Chỉ chứa mã nguồn đã nghiệm thu, bảo vệ bằng branch protection rule (không push trực tiếp, bắt buộc PR có review).
- Nhánh `feature/frontend-web`: Nhánh lưu trữ trạng thái hiện tại của Flutter Frontend.
- Nhánh `feature/backend-nestjs`: Nhánh gốc để phát triển backend TypeScript.
- Các sub-feature branches: Tạo từ `feature/backend-nestjs`:
  - `feat/p4-nestjs-scaffolding-auth`
  - `feat/p5-products-locations-crud`
  - `feat/p6-orders-transaction-ledger`
  - `feat/p7-ai-assistant-service`
  - `feat/p8-reports-realtime-engine`
  - `feat/p9-flutter-rest-adapter`

### 11.2. Chuỗi Atomic Commits đề xuất (Conventional Commits)
Mỗi commit đại diện cho một thay đổi logic hoàn chỉnh, độc lập và có thể kiểm thử:

1. `build(backend): scaffold NestJS project with TypeScript, ESLint, and Dockerfile`
2. `feat(config): add environment configuration and validation schema`
3. `feat(database): configure Prisma ORM with Supabase PostgreSQL connection pool`
4. `feat(auth): implement Supabase JWT verification strategy and passport module`
5. `feat(auth): implement RolesGuard for ADMIN, MANAGER, and STAFF authorization`
6. `feat(products): create product CRUD endpoints with unique barcode validation`
7. `feat(locations): create location hierarchy endpoints and barcode generator`
8. `feat(orders): implement atomic draft order creation with idempotency support`
9. `feat(orders): implement order review endpoint with compare-and-set state lock`
10. `feat(inventory): implement inbound confirmation transaction with stock ledger recording`
11. `feat(inventory): implement outbound confirmation transaction with pessimistic row lock`
12. `feat(ai): integrate Gemini LLM gateway with structured JSON schema intent parsing`
13. `feat(reports): implement server-side inventory aggregation query and Excel export`
14. `test(e2e): add end-to-end integration test suite for warehouse order lifecycle`
15. `feat(flutter): introduce NestRestDataSource for inventory maintenance adapter`
16. `feat(flutter): introduce NestRestDataSource for order workflow adapter`

---

## 12. Phân tích Rủi ro Kỹ thuật và Biện pháp Giảm thiểu

| Rủi ro Kỹ thuật | Xác suất | Tác động | Biện pháp giảm thiểu (Mitigation) |
| :--- | :--- | :--- | :--- |
| **Cạn kiệt Connection Pool tới Supabase PostgreSQL** do NestJS tạo quá nhiều kết nối | Cao | Nghiêm trọng | Bắt buộc kết nối qua **Supavisor** (Port `6543`, transaction mode) thay vì direct port `5432`. Cấu hình connection pool size hợp lý trong Prisma/TypeORM. |
| **Sai lệch tồn kho (Race Condition)** khi nhiều nhân viên cùng quét xuất 1 SKU tại 1 vị trí | Trung bình | Nghiêm trọng | Bắt buộc dùng `SELECT ... FOR UPDATE` và ràng buộc cứng `CHECK (quantity_on_hand >= 0)` ở DB. Giao dịch phải rollback toàn bộ nếu thiếu hàng. |
| **Xung đột RLS Policy cũ của Supabase** khi NestJS thao tác vào database | Trung bình | Trung bình | NestJS service kết nối bằng `service_role` key (được mã hóa nghiêm ngặt ở server) để thực thi business transactions, đồng thời NestJS đảm nhiệm kiểm tra RBAC qua RolesGuard trước khi chạm vào DB. |
| **Cold start hoặc Timeout khi gọi LLM** trong luồng xử lý AI | Trung bình | Thấp | Cấu hình timeout 15s cho request AI, thiết lập fallback trả về form tìm kiếm thủ công nếu AI không phản hồi kịp hoặc confidence score $< 0.7$. |
| **Làm hỏng các test hiện có của Flutter** khi bổ sung backend adapter | Thấp | Nghiêm trọng | Giữ nguyên các abstract classes và mock repositories. Viết adapter mới độc lập, chỉ hoán đổi dependency ở composition root (`lib/core/di/`). |

---

## 13. Kế hoạch Triển khai An toàn (Zero Breakage Policy)

Để đảm bảo **không làm gián đoạn mã nguồn Flutter và không gây lỗi cơ sở dữ liệu**:

1. **Khởi tạo thư mục Backend độc lập**:
   - Khởi tạo thư mục `backend/` tại root repository hoặc tách riêng repo backend.
   - Toàn bộ source Flutter trong `lib/` giữ nguyên trạng thái 100%.
2. **Không chạy DDL/Migration phá vỡ trên Production**:
   - Sử dụng Supabase Branching hoặc Local Supabase CLI để chạy thử migration cho bảng `stock_ledger` và `idempotency_keys`.
   - Các bảng cũ (`products`, `locations`, `inventory_items`, `warehouse_orders`, `warehouse_order_items`, `profiles`) giữ nguyên tên và kiểu dữ liệu.
3. **Chiến lược chuyển tiếp Adapter trên Flutter**:
   - Giữ nguyên `PendingInventoryMaintenanceRepository` và `PendingOrderWorkflowRepository`.
   - Tạo class mới `NestInventoryMaintenanceRepository` và `NestOrderWorkflowRepository`.
   - Dùng cờ cấu hình (Feature Flag qua `.env`: `USE_NESTJS_BACKEND=true/false`) tại `lib/core/di/` để chuyển đổi mượt mà giữa Pending, Mock Preview và NestJS Production Adapter.
