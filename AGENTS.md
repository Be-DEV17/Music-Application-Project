---
description: Quy tắc chuẩn CRUD đầy đủ cho mọi tính năng quản lý tài nguyên trong Dream Music
---

# Engineering & UX Rules — Dream Music

## 1. Mọi tính năng quản lý tài nguyên phải có đầy đủ CRUD

Bất kỳ chức năng nào cho phép người dùng tạo hoặc tải lên tài nguyên (ví dụ: hình nền background, bài hát, playlist, phòng nghe chung, mục thư viện, cấu hình cá nhân...) **bắt buộc phải thiết kế và hoàn thiện đủ 4 thao tác CRUD rõ ràng trên cả UI lẫn State/API/Storage**:

- **Create (Tạo / Tải lên):** Nút tạo mới hoặc tải file rõ ràng, có kiểm tra hợp lệ (kích thước, định dạng) và phản hồi trạng thái.
- **Read (Xem / Liệt kê):** Hiển thị danh sách tài nguyên đã tạo/tải, trạng thái đang chọn và trạng thái trống (empty state) thân thiện.
- **Update (Sửa / Cập nhật):** Cho phép chỉnh sửa trực tiếp (ví dụ: đổi tên, cập nhật thuộc tính, thay đổi chế độ hiển thị, tinh chỉnh thông số) và lưu bền vững.
- **Delete (Xóa):** Bắt buộc có nút **Xóa** dễ nhìn, dễ thao tác trên giao diện (không chỉ ẩn dưới icon quá nhỏ), có xác nhận với thao tác xóa quan trọng, xử lý trạng thái dự phòng hợp lý sau khi xóa (ví dụ: chuyển về ảnh tiếp theo hoặc mặc định), và dọn sạch dữ liệu ở bộ nhớ cục bộ / cơ sở dữ liệu.

## 2. Kiểm tra trước khi bàn giao tính năng mới

- Không bao giờ bàn giao tính năng chỉ có **Create/Upload** mà thiếu **Update** hoặc **Delete**.
- Luôn viết ít nhất 1 unit/widget test xác minh đủ vòng đời Create → Read → Update → Delete (bao gồm lưu bền vững và xóa sạch).
