-- NHÓM 2 | MEETING MANAGEMENT V4.3 | MySQL 8.4
-- Kết nối Workbench mới, dừng khi có lỗi. Chạy toàn tệp một lần khi chưa có meeting_management_v4_3.
-- DDL tự commit. Không xóa, không sửa schema nguồn. Mặc định cài trống, kiểm thử và rollback dữ liệu mẫu.
-- Để chép V4.2 đầy đủ trên cùng máy, sao lưu, tạm ngừng ghi và đặt @copy_from_v42=1 trước lần cài đầu.
-- Nếu có lượt đã hủy của cuộc họp đang hủy, phải rà soát và khai báo hai danh sách ID lượt đặt.
-- Ví dụ SET @restore_rooms=JSON_ARRAY('RB001'), @restore_equipment=JSON_ARRAY('EB001');
-- Dùng JSON_ARRAY() nếu đã kiểm tra và không có lượt tự hủy nào. Không đoán dựa trên nội dung lý do.
-- Sau khi sao chép, quyền can_manage_users mặc định tắt. DBA cấp cho vai trò quản trị đã xác minh.
-- Tài khoản ứng dụng thông thường không được ghi roles/user_role, users.status, hoặc hai bảng lịch sử.
-- Không nhận ID người thao tác từ client. @audit_v4_actor chỉ là ngữ cảnh, backend phải xác thực.
SET @restore_rooms=NULL, @restore_equipment=NULL;
SET @copy_from_v42=0;
SET @n2_previous_safe=@@SESSION.sql_safe_updates;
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
CREATE DATABASE meeting_management_v4_3 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE meeting_management_v4_3;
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