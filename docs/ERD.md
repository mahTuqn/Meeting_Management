# Quan hệ dữ liệu lịch họp

Sơ đồ Mermaid tóm tắt 20 khóa ngoại theo ERD dạng bảng và US31. Ký hiệu hai gạch biểu thị đúng một, vòng tròn kèm gạch biểu thị không hoặc một, vòng tròn kèm chân quạ biểu thị không hoặc nhiều.

## Người dùng, phân quyền và cuộc họp

```mermaid
erDiagram
    departments ||--o{ users : department_id
    users ||--o{ user_role : user_id
    roles ||--o{ user_role : role_id
    users |o--o{ user_role : granted_by
    users ||--o{ meetings : organizer_id
    users |o--o{ meetings : cancelled_by
    meetings |o--o{ meetings : parent_meeting_id
    meetings ||--o{ participants : meeting_id
    users ||--o{ participants : user_id
```

Mỗi buổi lặp trỏ trực tiếp về buổi đầu. Khi tạo lịch phải có người dự. Người tổ chức được phép đặt hộ và chỉ có dòng tham dự khi chính họ tham gia.

## Phòng, thiết bị và thông báo

```mermaid
erDiagram
    rooms ||--o{ room_role : room_id
    roles ||--o{ room_role : role_id
    rooms |o--o{ equipment : fixed_room_id
    rooms ||--o{ room_bookings : room_id
    meetings ||--o{ room_bookings : meeting_id
    users ||--o{ room_bookings : booked_by_user_id
    equipment ||--o{ equipment_bookings : equipment_id
    meetings ||--o{ equipment_bookings : meeting_id
    users ||--o{ equipment_bookings : booked_by_user_id
    meetings ||--o{ notifications : meeting_id
    users ||--o{ notifications : recipient_user_id
```

Mỗi buổi trực tiếp hoặc kết hợp cần một phòng. Khi kiểm tra trùng lịch, chỉ xét lượt giữ còn hiệu lực của cùng tài nguyên. Hai buổi được phép nối tiếp nhau đúng giờ.

Bản vẽ chi tiết nằm ở [US30-T04 và US30-T05](https://docs.google.com/document/d/138kMTyNgc55vVqZMH8lmiIZnc1fmPuD2cG9z5LRjAFE/edit?tab=t.4dkub3mh7shx). Nhóm có thể lưu tệp nguồn Draw.io và bản xuất từ MySQL Workbench cạnh tài liệu này.
