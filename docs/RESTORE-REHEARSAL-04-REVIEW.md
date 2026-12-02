# FINAL-RELEASE-04 — Restore rehearsal cần Owner duyệt

Đây là recovery sandbox riêng, không phải smartwms-business-e2e-01. Không sao
chép dữ liệu thật vào stack business test hoặc dùng dữ liệu thật làm seed/demo.

## Backup và SQL cụ thể

Fresh backup production public+auth lúc02/12/2026 09:35:57 (+07), chỉ đọc:
193334 bytes, SHA256
`3cd4f045fdf6ef9a5a9ca48d81992f6ba883a01efaa6235c4a222005f6d9c8e8`.
Archive private D:/secure-review/final-release-04-20261202/public-auth.dump.
pg_restore --list/schema-only extraction đạt. ACL chỉ user hiện tại và SYSTEM.

Prerequisites SQL:
backend/sql/release/final04_restore_prerequisites.review.sql.
Tạo ba NOLOGIN roles chỉ trên cluster mới; guard database wms_restore_04,
session wms.restore_target=smartwms-release-restore-04, Unix socket, chưa có
auth schema/products. SHA256:
`4555963423be3f9d1c34d786f778d113176134b3da7c1c52e13b45c62ecf5f3d`.

Schema SQL thực tế nằm private tại
D:/secure-review/final-release-04-20261202/schema-verification.sql;
SHA256 `30af1d906ec257405e114e0440a490dc261842d9e5cc279d8628b38b261fc0a6`;
được trích từ chính archive, gồm public/auth tables, enums, functions, policies,
constraints, triggers. Không commit/upload full backup, schema extract hoặc dữ
liệu auth. Phạm vi restore là toàn bộ public+auth trong archive, không chỉ SQL
prerequisites. Operator review file private và SHA256 trước thực thi.

## Target và phạm vi được đề nghị

- Container mới smartwms-release-restore-04, volume mới smartwms-release-restore-04-data.
- Image postgres:17.12, --network none, không publish port, không Auth/API/Nest/Flutter.
- Mount backup mới readonly; không mount volume/container cũ. Password bootstrap
  mới ở tmpfs/private file, không production credentials hoặc Docker argv/env value.
- Restore --exit-on-error --no-owner --no-acl vào wms_restore_04 qua Unix socket.
  Mapping owner/ACL không mô phỏng hoàn toàn Supabase managed project; policy
  roles vẫn được kiểm. Không dùng kết quả để khẳng định full platform/PITR restore.
- Kiểm table counts từ COPY archive, FK/constraints, functions/triggers và
  round-trip row multiset hashes. Không in row contents, hashes của người dùng,
  token, passwords hoặc auth signing material ra console/CI/chat.
- Không áp dụng SQL004 vào sandbox này nếu chưa được duyệt riêng. Rehearsal
  nhằm kiểm backup baseline trước rollout; Local business đã kiểm SQL004.

## Recovery và bảo vệ dữ liệu

Nếu restore thất bại: dừng container mới, giữ private logs/backup/volume để điều
tra, không sửa target cũ, không restore đè hoặc thử remote. Sau kiểm thành công:
stop đúng container mới, không publish services; dữ liệu vẫn trong volume mới,
không tự xóa để tránh vượt quyền. Owner quyết định retention/secure disposal.
Không copy archive sang GitHub hoặc runner CI. Không thay production/Render.

## Acceptance trước thực thi

Owner duyệt chính xác backup/schema/prerequisites checksums và target trên;
script kiểm không trùng tên container/volume, đúng image/network/no ports,
mount readonly, identity mới; checksum trước mọi restore. Chưa có approval thì
không tạo database, roles, container/volume chứa restore data.

## Điều chỉnh restore cần duyệt sau lần thử đầu

Owner đã duyệt ba checksum và target trên. Ba NOLOGIN roles đã tạo thành công.
Restore dừng trước table/data: archive có CREATE SCHEMA public trong khi database
mới đã có public mặc định. Read-only verification trên sandbox xác nhận0 tables
trong auth/public,3 reviewed NOLOGIN roles; container đã stop. Không reset/drop.

Đề nghị tiếp tục trên đúng container ID b8da20ee710d9d8d6707682c4956c33608d1016478b9b98332b32fe8be4175e1,
giữ nguyên backup/schema/prerequisites hashes. Bổ sung --use-list trỏ private
restore-existing-empty-schemas.list, SHA256
`bf94683f3eac26d2bbd04085d667a36d4ac64228f88b5fbea54b40b719db9fc6`.
Manifest chỉ bỏ hai CREATE SCHEMA auth/public đã tồn tại và còn rỗng; mọi table,
data, function, constraint, trigger, policy trong archive vẫn restore đầy đủ.
Không chạy lại prerequisites roles đã áp dụng. Không thêm SQL DROP/RESET,
không đổi target, không SQL004 hoặc kết nối production. Cần Owner duyệt thay đổi
restore options này theo điều kiện14 trước khi tiếp tục.
