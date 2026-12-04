# Delta RLS cần duyệt — chỉ Supabase Local mới

BUSINESS-E2E chạy thực tế có 82/84 assertion đạt. Một failure là STAFF gọi
Nest POST products nhận403 nhưng gọi Supabase REST products nhận201 do baseline
authenticated write-all. Gap còn lại là auto FEFO chưa triển khai, không thuộc SQL này.

SQL review: `backend/sql/test-environment/004_direct_api_hardening.review.sql`.
SHA256 working-copy bytes:
`0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
**Chưa áp dụng.** Không tự thêm delta này vào bootstrap đã được duyệt.

Phạm vi: chỉ `smartwms-business-e2e-01`, PostgreSQL container/volume riêng,
DB127.0.0.1:55422. Không thay production hoặc các stack cũ. SQL transaction:

- Bỏ 6 policy authenticated write-all; Auth clients chỉ đọc catalog/stock.
- Profile chỉ đọc/sửa của chính mình, chỉ hai cột full_name/phone_number.
- Phiếu và dòng phiếu chỉ đọc của chính mình hoặc ADMIN/MANAGER theo role DB.
- Helper SECURITY DEFINER đọc trusted_user_roles qua auth.uid(), search_path
  rỗng; không tin metadata hoặc nhận user ID từ client để tự cấp quyền.
- Thu hồi EXECUTE legacy confirm_outbound_order để clients không bypass ledger/
  reservation/transaction Nest. Không xóa hàm/bảng/dữ liệu, không tắt RLS.
- Nest database server connection giữ quyền hiện có; UI đã đi qua Nest cho
  business writes. Cần regression profile, catalog, orders và role boundaries.

Backup trước delta đã thực hiện trên **DB test mới** bằng pg_dump custom,
pg_restore --list exit0. File private:
`test-environment/runtime/backups/before-rls-review.dump`.
SHA256 `cfb3900909bd2de512e84412b735980cbcf6d88cadd9ed35bbbb32829f6a1a18`.
Không commit dump/credentials. Target/container identity được guard trước backup.

Recovery: SQL lỗi trước COMMIT tự rollback transaction; không sửa/xóa test rows.
Nếu regression sau COMMIT, dừng stack test mới và giữ volume/backup để điều tra.
Không reset/restore đè stack cũ hoặc production. Có thể restore backup vào
database test mới khác sau khi xác minh danh tính và được duyệt target riêng.
Không tự khôi phục quyền rộng để làm test PASS.

Acceptance sau khi được duyệt: STAFF/MANAGER/ADMIN gọi trực tiếp business write
đều403; Nest vẫn thực thi đúng policy từng role; profile tự sửa display fields
được, đổi role trực tiếp bị chặn; STAFF không đọc phiếu người khác qua REST;
RPC legacy bị chặn; ledger/report/stock không thay đổi do các requests bị từ chối.
Đây là delta local; không chứng minh production ACL hiện có giống baseline.
