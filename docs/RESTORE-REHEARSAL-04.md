# RESTORE-REHEARSAL-04 — Kết quả thực tế

02/12/2026 09:51:22 (+07). Owner đã duyệt target và ba artifact hashes, sau đó
duyệt thêm manifest riêng. Xem [review/approval scope](RESTORE-REHEARSAL-04-REVIEW.md).

## Kết quả

| Kiểm tra | Kết quả |
|---|---|
| Target | smartwms-release-restore-04 / wms_restore_04, volume mới cùng tên + -data |
| Isolation | Network none,0 published ports, backup bind readonly |
| Checksums | Backup/schema/prerequisites/manifest đều trùng bốn hash được duyệt |
| Restore | pg_restore --exit-on-error --no-owner --no-privileges --use-list thành công |
| Round-trip |40 COPY table sets có counts và multiset row hashes trùng hoàn toàn |
| Public tables |13, gồm12 Prisma models và một bảng legacy |
| Triggers |7: signup, ledger append-only/no-truncate và updated_at |
| Legacy policies |6 broad authenticated policies được giữ từ baseline |
| SQL004 helper |Không tồn tại; không áp dụng SQL004 trong rehearsal |
| Inventory integrity |0 rows vi phạm on_hand/reserved không âm và reserved<=on_hand |
| Kết thúc |Container đã stop; backup/container/volume private được giữ, không xóa |

Không in hoặc commit rows, password hashes, token, signing material hay row
hashes; comparison thực hiện trong bộ nhớ. Chỉ báo counts tổng và boolean match.
Không kết nối production trong script restore. Source backup chỉ được đọc cục
bộ; không truyền sang runner CI hoặc business test DB.

## Các lần dừng và điều chỉnh

Guard đầu tiên chưa chuẩn hóa đường dẫn Linux của Docker Desktop cho ổ D;
đã dừng trước prerequisites, stop đúng container mới và bổ sung regression.
Private archive có root ownership từ helper dump; exec đọc readonly mount bằng
container root, database connection vẫn là postgres qua Unix socket.

Sau ba NOLOGIN roles, restore dừng ở schema mặc định public đã tồn tại. Đã
kiểm0 tables và xin approval mới theo điều kiện14; không tự drop/clean/reset.
Manifest được duyệt chỉ bỏ hai CREATE SCHEMA auth/public đã tồn tại. Trước
continuation kiểm cả class/functions/types đều0,3 NOLOGIN roles đúng, so sánh
manifest với TOC gốc và chỉ chênh đúng hai schema entries. Mọi table/data/
function/constraint/trigger/policy còn lại giữ nguyên. Lần được duyệt đạt40/40
row multisets và stop đúng target.17 pure guard tests PASS, bao gồm host-path
aliases, wrong ID/volume/network/ports/readonly mount/checksums.

## Constraint đã có trong baseline

inventory_items_reserved_limit_check là CHECK(quantity_reserved<=quantity_on_hand)
NOT VALID. Flag này có sẵn trong archive, không phải lỗi restore. Snapshot
restored có0 vi phạm; không tự VALIDATE/ALTER constraint production hoặc thêm
SQL vào004. SQL004 đổi grants/RLS, không phụ thuộc việc validate constraint này.
Ghi rõ giới hạn này cho Owner, không biến historical adoption work thành gate mới.

## Khả năng recovery và giới hạn

Đã chứng minh archive public/auth thực sự restore được, không chỉ pg_restore
--list. Restore qua mapping owner postgres và --no-acl, nên chưa chứng minh
khôi phục owners/grants managed Supabase đầy đủ. Auth tables/triggers/functions
đã round-trip; sandbox không có GoTrue/API/JWT signing service nên không phải
full platform Auth restore test. Không bao gồm Storage objects/project config/
network/secrets/PITR. Không coi thời gian tool vài giây là RTO cam kết vận hành.

Đối với permission-only failure của004: ưu tiên transaction rollback trước
COMMIT hoặc forward-fix được Owner duyệt sau COMMIT, không restore đè business
data và không tự mở lại broad grants. Full restore/PITR production cần operator,
owner/ACL mapping, backup mới, managed recovery plan/RTO/RPO và approval riêng.

## Lưu giữ và tiêu hủy

Backup/manifest/schema/private bootstrap password tại
D:/secure-review/final-release-04-20261202, ACL user hiện tại+SYSTEM. Volume
Docker có dữ liệu thật, chỉ người có quyền Docker/host quản trị truy cập được;
không phải mã hóa volume riêng. Container stop, không ports/network.
Không chia sẻ Docker volumes, raw dump hoặc private logs để debug.

Đề xuất Owner giữ tới khi SQL004 được nghiệm thu và hết cửa sổ recovery, chọn
retention cụ thể theo yêu cầu dự án. Sau approval tiêu hủy: kiểm đúng ID/mount,
stop/remove chỉ container này, remove chỉ volume này, xóa backup/schema/manifest/
private credentials ở đúng thư mục. Với SSD/Docker disk, delete thông thường
không bảo đảm secure erase; dùng chính sách mã hóa/crypto-erasure của host nếu
cần. Chưa thực hiện bất kỳ bước xóa/tiêu hủy nào.

## GO / NO-GO

GO cho preparation backup/rehearsal public/auth theo scope đã duyệt. NO-GO tự
apply SQL004/merge/deploy: cần Owner phê duyệt riêng, current production drift
check, client cutover và managed owner/ACL/PITR recovery plan. Production RLS
bypass và3 high production vẫn chưa được khắc phục trên môi trường Live.
