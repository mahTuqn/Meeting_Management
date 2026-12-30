# Kiến trúc backend

Theo phần đặc tả kiến trúc trong tài liệu nhóm 2, backend dùng Laravel 12 với Layered Architecture, Service Layer và Repository Pattern.

## Luồng xử lý

Routes → Middleware / Form Request → Controller → Service → Repository → Model / Database.
Kết quả trả về theo chiều ngược lại. Controller chỉ tiếp nhận và trả JSON. Service xử lý nghiệp vụ, quyền và điều phối giao dịch. Repository thực hiện truy vấn và dùng kết nối của giao dịch do Service quản lý. Model ánh xạ bảng và quan hệ.

## Tổ chức mã nguồn

- `Http/Controllers/Api/V1` chứa các điểm vào API.
- `Http/Requests`, `Http/Middleware`, `Http/Resources` dành cho kiểm tra đầu vào, kiểm soát truy cập và định dạng đầu ra.
- `Services/Meeting` và `Services/Booking` dành cho nghiệp vụ cuộc họp và đặt tài nguyên.
- `Repositories/Contracts` chứa hợp đồng truy xuất. `Repositories/Eloquent` chứa triển khai và được đăng ký qua `AppServiceProvider`.
- `Models`, `Models/Pivots` ánh xạ dữ liệu. `DTOs`, `Mappers`, `Enums`, `Policies`, `Exceptions`, `Support`, `Jobs` và `Notifications` dành cho các trách nhiệm tương ứng trong đặc tả.
- `tests/Unit`, `tests/Feature` và `tests/Integration` phân nhóm kiểm thử.

## Phạm vi hiện tại

API `GET /api/v1/health` dùng HealthController, SystemService và SystemRepository. API `GET /api/v1/schema` dùng SchemaController và cùng Service, Repository để đối chiếu siêu dữ liệu MySQL với cấu hình US31. API schema chỉ đăng ký trong môi trường local và testing.

Các thư mục chưa có mã nghiệp vụ được giữ bằng tệp .gitkeep để triển khai theo từng chức năng. Việc tạo thư mục chưa triển khai API cuộc họp, phòng, thiết bị, phân quyền hay thông báo. Khi bổ sung chức năng, dùng tên bảng và giá trị trạng thái theo SQL V4.3, giữ ID nghiệp vụ dưới dạng chuỗi.
