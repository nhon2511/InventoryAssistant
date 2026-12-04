# Checklist bàn giao kiểm thử Android vật lý

Áp dụng từ TASK-06D1 cho PROJECT-COMPLETION-06. Tất cả ca bên dưới đang
**DEFERRED — PHYSICAL DEVICE TEST**. Thành viên nhóm thực hiện khi có
thiết bị, dùng bản build được chỉ định và dữ liệu synthetic.

| Ca kiểm | Thao tác và bằng chứng cần ghi |
| --- | --- |
| Camera và quyền (06C1) | Trên điện thoại, kiểm cấp quyền, từ chối, từ chối vĩnh viễn và cấp lại từ Settings. Ghi preview, chuyển màn, về nền, resume và trạng thái khi camera đang bị ứng dụng khác dùng. |
| Barcode/QR (06C2) | Dùng nhãn Barcode/QR in hoặc hiển thị trên màn hình khác. Kiểm đọc mã khớp và mã lạ, nhãn không đọc được, giữ một nhãn trong khung, đưa nhãn ra/vào lại, và đóng để quay lại. Dùng catalog thử nghiệm nếu kiểm tra cứu hoặc điền vào phiếu. |
| OCR từ thư viện (06D1) | Chọn ảnh nhãn Latin có dấu tiếng Việt, số và ký tự phân cách. Thử ảnh rõ, mờ, trắng, không có chữ và ảnh hỏng. Ghi văn bản nhận được, loading, hủy picker, lỗi và khả năng thử lại. |
| OCR từ camera (06D1) | Xác nhận bản build có đường chụp ảnh OCR trước khi chạy. Nếu có, chụp nhãn thật synthetic trong ánh sáng sáng/yếu, kiểm xoay ảnh, lấy nét, đọc dấu và hủy chụp. Nếu build chưa hỗ trợ, ghi rõ trạng thái của luồng camera. |
| Từ ảnh OCR vào phiếu nhập (06D2) | Chọn ảnh nhãn trên điện thoại từ dòng thứ hai của phiếu synthetic. Sửa LOT/HSD, nhận diện lại rồi giữ chỉnh sửa. Áp dụng và kiểm chỉ dòng đang chọn nhận LOT/HSD, dữ liệu cũ còn nguyên khi hủy. Xác nhận tồn kho không đổi sau khi lưu nháp trên môi trường thử nghiệm. |
| Voice Input và micro Android (06E1) | Đọc câu tiếng Việt synthetic và đối chiếu chữ có dấu. Thử cấp quyền, từ chối vĩnh viễn và cấp lại trong Settings. Kiểm dừng, hủy, mất mạng, chuyển màn/về nền/resume, trạng thái micro và sửa văn bản trước khi gửi. |
| Voice vào nghiệp vụ AI (06E2) | Trên thiết bị thật, đọc câu synthetic hỏi tồn, nhập hoặc xuất. Sửa transcript trước khi gửi và kiểm thử gửi lặp khi AI đang xử lý. Hủy một lượt nhận diện và một bản xem trước. Kiểm dữ liệu còn phục hồi được khi AI lỗi. Dùng tài khoản và catalog thử nghiệm. |
| Câu tiếng Việt đầy đủ (06E3) | Đọc “Kiểm tra tồn kho cà phê” liền mạch. So sánh câu đã nói với ô nhập sau khi micro kết thúc và kiểm tra dấu tiếng Việt. Nếu kết quả thiếu từ, thử lại cùng câu và ghi rõ từ bị thiếu, cách kết thúc phiên (tự dừng hoặc bấm Dừng) và kết nối mạng. Giữ nội dung ở ô nhập để xác minh chưa gửi. |
| Android release runtime (06F2) | Dùng APK Release ký nội bộ với đích HTTPS thử nghiệm đã duyệt. Ghi SHA-256 và signer. Kiểm cold start, khôi phục phiên, logout, Back/keyboard/background, camera preview và quét nhãn Barcode/QR thật synthetic, OCR ảnh từ thư viện và câu nói tiếng Việt đầy đủ. Ghi crash, ANR hoặc lỗi plugin nếu có. |

Khi thực hiện mỗi ca, ghi ngày, model điện thoại, phiên bản Android, commit,
loại bản build, dữ liệu mẫu, bước tái hiện và kết quả thực tế. Chỉ đổi sang
**PASS** khi đã có bằng chứng. Checklist này tiếp tục được cập nhật khi
có task mới phát sinh ca cần phần cứng.
