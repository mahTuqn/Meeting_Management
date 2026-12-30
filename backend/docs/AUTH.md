# Xác thực và tạo tài khoản

API dùng Laravel Sanctum với session cookie. Đăng ký tài khoản nhân viên do người có quyền `can_manage_users` thực hiện qua `POST /api/v1/users`. Dự án không mở đăng ký công khai theo API-001.

## Luồng sử dụng

1. Gọi `GET /sanctum/csrf-cookie` trên cùng máy chủ với API.
2. Gửi `POST /api/v1/auth/login` với JSON gồm `email` và `password`.
3. Gọi `GET /api/v1/auth/me` để lấy tài khoản và quyền.
4. Gửi `POST /api/v1/auth/logout` để kết thúc phiên.

Với Axios, bật `withCredentials: true` và `withXSRFToken: true`. Gửi `Accept: application/json` và giữ cookie giữa các yêu cầu. Khi CSRF hết hạn, lấy lại cookie và kiểm tra phiên.

## Tạo tài khoản

Sau khi đăng nhập bằng tài khoản quản lý người dùng, gửi `POST /api/v1/users` với ví dụ sau.

```json
{
  "employee_code": "NV003",
  "full_name": "Trần Văn B",
  "email": "tranvanb@example.com",
  "password": "example-initial-password",
  "password_confirmation": "example-initial-password",
  "phone": "0900000000",
  "department_id": "D001",
  "role_ids": ["ROLE001"]
}
```

Thay ID bằng phòng ban và vai trò đang hoạt động trong database. Backend sinh ID, băm mật khẩu và ghi người cấp vai trò từ phiên đăng nhập. Tạo tài khoản và cấp vai trò nằm trong cùng giao dịch có ngữ cảnh audit V4.3.

## Cấu hình và kiểm tra

- Cài thư viện bằng `composer install` trong backend. Laravel tự phát hiện gói Sanctum.
- Dùng cùng tên máy chủ cho frontend và backend khi phát triển, ví dụ `localhost` cho cả hai. Cấu hình `CORS_ALLOWED_ORIGINS` nếu cổng frontend thay đổi.
- Dùng `SESSION_DRIVER=file` cho môi trường phát triển một máy chủ. Khi triển khai nhiều máy chủ, cấu hình kho session dùng chung và HTTPS.
- Kết nối database V4.3 đã được cài đặt. DBA cần chuẩn bị tài khoản quản trị đầu tiên và quyền truy cập phù hợp. Luồng tạo tài khoản cần quyền ghi `users` và `user_role` được cấp có kiểm soát. Không cấp quyền ghi trực tiếp vào các bảng lịch sử.
- Chạy `php vendor/bin/phpunit` để kiểm tra tự động. Các test xác thực hiện dùng repository giả, cần kiểm tra thêm trên MySQL V4.3 để xác nhận trigger và quyền SQL.
