# Tích hợp DDL của Sprint 1

Thư mục này dành cho các script MySQL do nhóm viết sau khi khởi tạo môi trường. Mở từng tệp trong MySQL Workbench và chọn đúng schema trước khi thực thi. Docker chỉ tự chạy các tệp trong `database/init` khi khởi tạo volume lần đầu.

| Thứ tự đề xuất | Task | Nội dung |
| --- | --- | --- |
| `01-people-meetings.sql` | US32-T02 | departments, roles, users, user_role, meetings, participants |
| `02-resources.sql` | US32-T03 | rooms, room_role, room_bookings, equipment, equipment_bookings, notifications |
| `03-constraints.sql` | US32-T04 | Bổ sung các khóa và ràng buộc còn thiếu sau khi tạo đủ bảng |
| Kiểm tra trên schema mới | US32-T05 | Chạy theo thứ tự, kiểm tra lỗi và cập nhật hướng dẫn |

Danh sách trên theo cách chia 6 + 6 bảng của US31. Bản US32-T02 trong Tài liệu nhóm 2 đã có `user_role`. Chỉ tạo bảng này một lần. Thống nhất một nguồn DDL để tránh xung đột với migration mặc định của Laravel.

## Quy ước khi viết script

- 10 bảng dùng khóa chính `id VARCHAR(25)` không tự tăng. Hai bảng `user_role` và `room_role` dùng khóa chính ghép.
- Lưu thời điểm theo UTC. Giữ kiểu DATE, DATETIME và TIMESTAMP theo từ điển. Giao diện mặc định dùng `Asia/Ho_Chi_Minh`.
- Một người có tối đa một dòng tham dự trong một buổi. Kiểm tra duy nhất theo cặp `(meeting_id, user_id)`.
- Chỉ giới hạn lượt đặt đang có hiệu lực. Giữ lịch sử hủy và trả. Thiết bị cố định đi theo phòng. Mỗi lượt đặt thiết bị di động giữ một chiếc.
- Thông báo có 5 loại, gồm cả `response_change`. Chống gửi trùng theo `(meeting_id, event_key, recipient_user_id, channel)`.
- Không xóa dây chuyền dữ liệu lịch sử. Kiểm tra trùng giờ, sức chứa, thao tác đồng thời và hoàn tác trong giao dịch khi triển khai nghiệp vụ.

Sau khi tích hợp, kiểm tra lại cấu trúc trong Workbench và xuất Database Diagram cho US32-T09. Trang React chỉ đối chiếu số lượng theo từng bảng.
