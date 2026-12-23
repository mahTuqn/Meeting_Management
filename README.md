# Meeting Management · Nhóm 2

Khung phát triển cho hệ thống quản lý lịch họp. Trong Sprint 1, trang React kiểm tra kết nối tới Laravel và MySQL, hiển thị các bảng đã tạo và đối chiếu số cột, số khóa ngoại với từ điển dữ liệu US31.

## Khởi động trên Windows

Cài Git, Docker Desktop có Docker Compose v2 và mở Docker Desktop ở chế độ Linux containers. Dùng VS Code để mở thư mục chứa `compose.yaml`. Máy cần kết nối Internet ở lần đầu để tải image và thư viện. PHP, Composer, Node.js và MySQL chạy trong container.

Chạy trong PowerShell tại thư mục gốc của kho mã nguồn.

```powershell
.\scripts\setup.ps1
docker compose up -d --build
docker compose logs -f frontend
```

Lệnh đầu tạo tệp `.env` cho máy hiện tại và giữ nguyên nếu tệp đã tồn tại. Nếu tự tạo từ `.env.example`, hãy điền đủ khóa ứng dụng Laravel dạng `base64:` với 32 byte ngẫu nhiên và hai mật khẩu riêng. Không chia sẻ tệp này.

Khi Vite báo sẵn sàng, nhấn Ctrl+C để thoát phần theo dõi log và mở [giao diện React](http://127.0.0.1:5173). Bấm **Kiểm tra lại** sau khi chạy DDL. Lần đầu thấy 0/12 bảng là đúng nếu kết nối MySQL thành công và chưa nạp lược đồ.

| Thành phần | Địa chỉ mặc định | Công dụng |
| --- | --- | --- |
| React 19, Vite 7, Node.js 22 | [127.0.0.1:5173](http://127.0.0.1:5173) | Giao diện phát triển, chuyển tiếp `/api` tới Laravel |
| PHP 8.3, Laravel 12 | [127.0.0.1:8000/up](http://127.0.0.1:8000/up) | Kiểm tra tiến trình Laravel |
| REST API v1 | [GET /api/v1/health](http://127.0.0.1:8000/api/v1/health) | Trả HTTP 200 khi kết nối được MySQL, 503 khi kết nối lỗi |
| REST API v1 | [GET /api/v1/schema](http://127.0.0.1:8000/api/v1/schema) | Trả số liệu của 12 bảng trong môi trường local và testing |
| MySQL 8.4 | `127.0.0.1:3307` | Kết nối từ Workbench trên máy cá nhân |

Chỉ dùng cấu hình này để phát triển cục bộ. Docker giới hạn các cổng ở địa chỉ loopback. Nếu cổng đã được sử dụng, đổi `WEB_PORT`, `API_PORT` hoặc `MYSQL_PORT` trong `.env`, chạy lại `docker compose up -d` và dùng cổng mới.

## Kết nối MySQL Workbench

1. Chọn **New Connection** và **Standard (TCP/IP)**.
2. Nhập Hostname `127.0.0.1`, Port `3307`, Username `meeting_app`.
3. Dùng giá trị `DB_PASSWORD` trong `.env` ở thư mục gốc. Chọn **Test Connection**.
4. Chọn schema `meeting_management` cho phát triển hoặc `meeting_management_test` cho kiểm thử riêng.

Trong mạng Docker, Laravel kết nối đến `mysql:3306`. Máy cá nhân kết nối qua cổng đã ánh xạ ở trên. Kiểm tra phiên làm việc bằng câu lệnh sau.

```sql
SELECT DATABASE() AS current_schema, @@session.time_zone AS session_timezone;
SHOW TABLES;
```

MySQL khởi tạo hai schema khi tạo volume lần đầu. Dữ liệu dùng `utf8mb4_unicode_ci`, thời điểm lưu theo UTC, múi giờ hiển thị mặc định là `Asia/Ho_Chi_Minh`. Giữ nguyên mật khẩu đã tạo khi dùng lại volume. Thay đổi tệp môi trường không tự đổi mật khẩu trong MySQL đã khởi tạo.

## Kiểm thử

Khi cả ba dịch vụ đã chạy, dùng `.\scripts\check.ps1` để kiểm tra API qua Vite, đối chiếu tổng số dự kiến theo US31, chạy PHPUnit, kiểm thử JavaScript và build React. Có thể chạy riêng từng lệnh.

```powershell
docker compose exec backend php artisan route:list --path=api
docker compose exec backend composer test
docker compose exec frontend npm test
docker compose exec frontend npm run build
```

Trong Postman, nhập [bộ yêu cầu kiểm tra](postman/Meeting_Management.postman_collection.json) và chạy cả hai yêu cầu. Đổi biến `baseUrl` nếu cổng API thay đổi. Các kiểm thử này kiểm tra khung ứng dụng. Kiểm thử nghiệp vụ US31-T04 và kiểm thử ràng buộc trên dữ liệu thật thuộc công việc tiếp theo của nhóm.

## Cấu trúc và phạm vi

| Đường dẫn | Nội dung |
| --- | --- |
| `backend/routes/api.php` | Khai báo API theo phiên bản |
| `backend/app/Http/Controllers/Api/V1` | Xử lý yêu cầu HTTP |
| `backend/config/meeting.php` | Múi giờ hiển thị, 12 bảng, 124 cột và 20 khóa ngoại dự kiến |
| `backend/tests` | PHPUnit, gồm Unit và Feature |
| `frontend/src` | Giao diện React, hàm gọi API và xử lý kết quả |
| `database/init` | Khởi tạo schema kiểm thử và cấp quyền trên máy phát triển |
| [database/ddl](database/ddl/README.md) | Phân công và thứ tự tích hợp script US32-T02 đến US32-T05 |
| [docs/ERD.md](docs/ERD.md) | Sơ đồ Mermaid và liên kết tới ERD chi tiết của nhóm |
| `.github` | CODEOWNERS và mẫu pull request |
| `scripts` | Khởi tạo cấu hình cục bộ và kiểm tra môi trường |

Khung dự án phục vụ US32-T01. Chưa tạo các bảng nghiệp vụ, chưa có luồng đặt lịch hoặc gửi lời mời. Các migration mẫu về users, cache và jobs của Laravel đã được loại ra để tránh xung đột với DDL của nhóm. Dùng [Tài liệu nhóm 2](https://docs.google.com/document/d/138kMTyNgc55vVqZMH8lmiIZnc1fmPuD2cG9z5LRjAFE/edit?tab=t.0) và [Sprint 1](https://docs.google.com/spreadsheets/d/1PhaQ9__Cr95CFql4e5pj8X0vPvCabvSR/edit?gid=1011640443) để đối chiếu phạm vi.

## Vận hành hằng ngày

- Kiểm tra dịch vụ bằng `docker compose ps`. Khi có lỗi, xem `docker compose logs --tail=100 mysql backend frontend`.
- Dừng bằng `docker compose down`. Dữ liệu MySQL vẫn nằm trong volume. Khởi động lại bằng `docker compose up -d`.
- Docker sử dụng `.env` ở thư mục gốc. Tệp `backend/.env.example` dành cho trường hợp chạy PHP ngoài Docker.
- Lần cài đặt thành công đầu tiên tạo `backend/composer.lock` và `frontend/package-lock.json`. Giữ hai tệp này trong mã nguồn khi bàn giao để thống nhất phiên bản thư viện giữa các máy.
- Theo quy trình của nhóm, mỗi Issue có nhánh riêng và gửi pull request vào `develop`. Technical Leader review trước khi merge và phát hành cuối Sprint. Không push trực tiếp vào `main` hoặc `develop`.
