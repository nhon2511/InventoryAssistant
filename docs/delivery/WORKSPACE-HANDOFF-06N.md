# TASK-06N — Bàn giao workspace phát triển

Owner chọn `InventoryAssistant-integration-06N` trên `codex/final-integration-06n` làm workspace phát triển chính. Mốc source đã duyệt là `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Quyết định cuối cho 24 file nằm trong [review ba phía](../TASK-06N-INTEGRATION-REVIEW.md).

## Mở workspace trên Windows

Chọn lệnh theo công cụ cần mở. Trong Codex Desktop, chọn **Open folder** và dùng cùng đường dẫn.

```powershell
$Workspace = 'D:\HOC_2026_2027\AIPRODUCT\InventoryAssistant-integration-06N'
code --new-window "$Workspace"
codex --cd "$Workspace"
```

## Cấu hình Local

1. Mở Docker Desktop Linux Engine và kiểm bằng `docker info`. Worktree có Flutter, npm và Docker CLI. Tại thời điểm bàn giao, Engine chưa sẵn sàng, chưa có profile runtime của stack trong worktree và `.env` chưa có bộ Local Auth dùng được. Chạy stack và đăng nhập Local ở lượt này **NOT TESTED**.
2. Dùng [SETUP](SETUP.md) và `npm ci --prefix test-environment/tooling` cho Supabase CLI đã pin. Kiểm identity và cổng trước khi gọi `node scripts/test-environment/control.mjs start`. Nếu stack cùng ID thuộc worktree khác, giữ nguyên tài nguyên đó và sử dụng theo quy trình của worktree sở hữu. Nếu stack mới cần bootstrap/seed/SQL, làm theo các phê duyệt Local trong hướng dẫn.
3. Đối chiếu `.env.test.example` với `test-environment/runtime/.env.test` do bộ tooling sinh. Dùng Postgres loopback cổng `55422` cho cả `DATABASE_URL` và `DIRECT_URL`, Auth `http://127.0.0.1:55421`, Nest cổng `3301`, prefix `/api/v1` và CORS đúng origin `http://127.0.0.1:8181`. Để `PRISMA_SKIP_CONNECT=false` khi chạy nghiệp vụ. Với launcher Local, các giá trị đến từ runtime test. `backend/.env.example` là danh mục tham chiếu nếu khởi động Nest riêng. Thay toàn bộ placeholder bằng giá trị Local và kiểm startup từ đúng cwd. Chỉ giữ service-role ở phía server. Để trống Gemini key nếu chưa dùng key test riêng.
4. Dùng `.env.example` để điền hai biến trong `.env` Flutter bằng URL Auth Local và anon/publishable key của đúng stack. `.env`, `backend/.env` và `.env.test` bị Git ignore. HTTP loopback dành cho debug. Android debug trên `medium_phone` dùng `adb reverse` theo [SETUP](SETUP.md). Profile/release cần HTTPS phù hợp. Dùng cấu hình Local và dữ liệu synthetic.

Sau khi stack và fixture Local sẵn sàng, build Nest và khởi động từ root. Mở terminal thứ hai để kiểm health và chạy Web debug.

```powershell
npm --prefix backend run build
node scripts/test-environment/control.mjs backend

# Terminal thứ hai
node scripts/test-environment/control.mjs health
flutter pub get
flutter run -d chrome --web-hostname=127.0.0.1 --web-port=8181 --dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301/api/v1
```

## Evidence và phạm vi nghiệm thu

- **Local PASS tại 66c044f** · Flutter analyze, 31/31 targeted Flutter, 230/230 Flutter tổng, backend build và 271/271 Vitest. Commit chốt bàn giao chỉ đổi Markdown.
- **GitHub Actions** · [Flutter CI trên 66c044f](https://github.com/nhon2511/InventoryAssistant/actions/runs/47600063829) PASS. [Flutter CI trên 0db0dcc](https://github.com/nhon2511/InventoryAssistant/actions/runs/47600234186) PASS. Workflow trên commit bàn giao được theo dõi riêng theo SHA. Backend CI và Business Database Integration có bộ lọc đường dẫn và không được kích hoạt bởi các diff test Flutter/Markdown trên nhánh tích hợp. [Actions của nhánh](https://github.com/nhon2511/InventoryAssistant/actions?query=branch%3Acodex%2Ffinal-integration-06n)
- **Development PASS** · Nhánh tích hợp đã nghiệm thu. **Internal Testing GO kỹ thuật** với hai artifact 06K trong phạm vi đã duyệt. **Demo GO có giới hạn** với dữ liệu synthetic, Web/emulator và nhập tay dự phòng. **Public Production NO-GO**. Pilot người dùng thật tiếp tục đóng.
- **Production evidence** · SQL004 đã COMMIT một lần. 06M đóng P0 cho Direct API trên phiếu và dòng phiếu trong phạm vi đã kiểm. Cleanup hai phiếu synthetic đã PASS qua NestJS. [Checkpoint trước tích hợp](https://github.com/nhon2511/InventoryAssistant/blob/11c8895/docs/TASK-06N-FINAL-ACCEPTANCE.md)

## Backlog và điều kiện Public Production

- **DEFERRED** · DB-04E Gate 1/5. Kiểm camera, barcode, OCR và Voice cần Android thật ở trạng thái **DEFERRED — PHYSICAL DEVICE TEST**. [Checklist thiết bị](../PHYSICAL-DEVICE-TEST-CHECKLIST.md)
- **NOT TESTED** · GraphQL runtime, Android HTTP trace và replay archive Production mới. RTO full restore chưa xác minh. Supabase Free không có managed backup/PITR trong phương án đã duyệt.
- **P1 còn lại** · `deepmerge-ts` được Owner chấp nhận tạm trong phạm vi hiện tại, rà chậm nhất 04/01/2027 hoặc khi có bản vá tương thích. Route pick verify riêng chỉ cần nghiệm thu bổ sung nếu đưa vào bản public.
- **P2** · Báo cáo theo kỳ và số dư, phân trang ledger, realtime liên phiên, độ đầy đủ Voice tiếng Việt, deep link sau restore, JWT thật hết hạn và AI intent `report`.
- **Điều kiện public** · Owner duyệt kênh Web HTTPS và APK production-signed theo phạm vi phân phối, kiểm thiết bị thật cho tính năng phần cứng đưa vào bản public. Nghiệm thu thao tác ghi bằng artifact release trên staging nếu phát hành luồng ghi. Chốt rollout, recovery và residual risk trước khi mở public.
