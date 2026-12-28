-- NHÓM 2 | MEETING MANAGEMENT V4.2 | MySQL 8.4 | Cài mới và kiểm thử
-- Kết nối Workbench mới, bật dừng khi lỗi. Chạy cả file đúng một lần.
-- DỪNG nếu meeting_management_v4_2 đã có. DDL tự commit. Không xóa hoặc sửa V4.1.
-- 0 = cài sạch, chạy thử và hoàn tác. 1 = sao chép từ meeting_management_v4_1 cùng máy.
-- Nếu chọn 1: sao lưu trước, tạm dừng ghi nguồn, sửa dòng SET sau trước khi chạy.
SET @copy_from_v41=0;
SET @n2_previous_timezone=@@SESSION.time_zone;
SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
-- Ứng dụng truyền ID đã xác thực và lý do trên cùng kết nối, xóa trong finally cả khi lỗi.
-- Ví dụ SET @audit_v4_actor='USR001', @audit_v4_reason='Đổi phòng';
--        ... thao tác trong giao dịch ... ; SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
-- Dùng change_meeting_status cho trạng thái. Bỏ mọi lệnh CALL record_audit_log của bản cũ.
-- Quyền app: DML trên 12 bảng nghiệp vụ theo nhu cầu, EXECUTE change_meeting_status.
-- Chỉ cấp SELECT lịch sử nếu cần. Không cấp ghi trực tiếp vào hai bảng log hoặc quyền DDL.
-- Không cấp quyền toàn schema cho tài khoản ứng dụng. Trigger chạy dưới quyền tài khoản cài đặt.
-- Không lưu bí mật vào lý do/ghi chú. Không tái sử dụng ID sau khi xóa.
CREATE DATABASE meeting_management_v4_2 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE meeting_management_v4_2;
SET NAMES utf8mb4;
SET SESSION time_zone = '+00:00';

-- 1. Phong ban
CREATE TABLE departments (
    id VARCHAR(25) NOT NULL,
    department_code VARCHAR(30) NOT NULL,
    name VARCHAR(150) NOT NULL,
    description TEXT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_departments PRIMARY KEY (id),
    CONSTRAINT uk_departments_department_code UNIQUE (department_code),
    CONSTRAINT chk_departments_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_departments_code_not_blank CHECK (CHAR_LENGTH(TRIM(department_code)) > 0),
    CONSTRAINT chk_departments_name_not_blank CHECK (CHAR_LENGTH(TRIM(name)) > 0),
    CONSTRAINT chk_departments_status CHECK (status IN ('active', 'inactive')),
    CONSTRAINT chk_departments_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 2. Vai tro
CREATE TABLE roles (
    id VARCHAR(25) NOT NULL,
    role_code VARCHAR(50) NOT NULL,
    name VARCHAR(100) NOT NULL,