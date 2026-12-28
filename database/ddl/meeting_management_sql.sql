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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 2. Vai tro
CREATE TABLE roles (
    id VARCHAR(25) NOT NULL,
    role_code VARCHAR(50) NOT NULL,
    name VARCHAR(100) NOT NULL,
    description TEXT NULL,
    can_create_meeting BOOLEAN NOT NULL DEFAULT FALSE,
    can_manage_other_meetings BOOLEAN NOT NULL DEFAULT FALSE,
    can_manage_users BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_roles PRIMARY KEY (id),
    CONSTRAINT uk_roles_role_code UNIQUE (role_code),
    CONSTRAINT uk_roles_name UNIQUE (name),
    CONSTRAINT chk_roles_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_roles_code_not_blank CHECK (CHAR_LENGTH(TRIM(role_code)) > 0),
    CONSTRAINT chk_roles_name_not_blank CHECK (CHAR_LENGTH(TRIM(name)) > 0),
    CONSTRAINT chk_roles_can_create CHECK (can_create_meeting IN (0, 1)),
    CONSTRAINT chk_roles_can_manage_other CHECK (can_manage_other_meetings IN (0, 1)),
    CONSTRAINT chk_roles_manage_users CHECK (can_manage_users IN (0,1)),
    CONSTRAINT chk_roles_status CHECK (status IN ('active', 'inactive')),
    CONSTRAINT chk_roles_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 3. Nguoi dung
CREATE TABLE users (
    id VARCHAR(25) NOT NULL,
    employee_code VARCHAR(30) NULL,
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL,
    password VARCHAR(255) NOT NULL,
    phone VARCHAR(20) NULL,
    avatar_url VARCHAR(2048) NULL,
    department_id VARCHAR(25) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_users PRIMARY KEY (id),
    CONSTRAINT uk_users_employee_code UNIQUE (employee_code),
    CONSTRAINT uk_users_email UNIQUE (email),
    CONSTRAINT fk_users_department_id
        FOREIGN KEY (department_id) REFERENCES departments(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_users_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_users_emp_code_not_blank
        CHECK ( employee_code IS NULL OR CHAR_LENGTH(TRIM(employee_code)) > 0 ),
    CONSTRAINT chk_users_full_name_not_blank CHECK (CHAR_LENGTH(TRIM(full_name)) > 0),
    CONSTRAINT chk_users_email_format
        CHECK ( CHAR_LENGTH(TRIM(email)) > 0 AND TRIM(email) REGEXP '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' ),
    CONSTRAINT chk_users_password_not_blank CHECK (CHAR_LENGTH(TRIM(password)) > 0),
    CONSTRAINT chk_users_avatar_url
        CHECK ( avatar_url IS NULL OR ( CHAR_LENGTH(TRIM(avatar_url)) > 0 AND TRIM(avatar_url) REGEXP '^https?://[^[:space:]]+$' ) ),
    CONSTRAINT chk_users_status CHECK ( CAST(status AS BINARY) IN ('active', 'inactive', 'locked') ),
    CONSTRAINT chk_users_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 4. Phan vai tro
CREATE TABLE user_role (
    user_id VARCHAR(25) NOT NULL,
    role_id VARCHAR(25) NOT NULL,
    granted_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    granted_by VARCHAR(25) NULL,

    CONSTRAINT pk_user_role PRIMARY KEY (user_id, role_id),
    CONSTRAINT fk_user_role_user_id
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_user_role_role_id
        FOREIGN KEY (role_id) REFERENCES roles(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_user_role_granted_by
        FOREIGN KEY (granted_by) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 5. Cuoc hop
CREATE TABLE meetings (
    id VARCHAR(25) NOT NULL,
    title VARCHAR(255) NOT NULL,
    description TEXT NULL,
    organizer_id VARCHAR(25) NOT NULL,
    meeting_type VARCHAR(20) NOT NULL,
    start_time DATETIME NOT NULL,
    end_time DATETIME NOT NULL,
    timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Ho_Chi_Minh',
    meeting_link VARCHAR(2048) NULL,
    is_private BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(20) NOT NULL DEFAULT 'scheduled',
    recurrence_type VARCHAR(20) NULL,
    recurrence_end_date DATE NULL DEFAULT NULL,
    recurrence_count INT UNSIGNED NULL,
    parent_meeting_id VARCHAR(25) NULL,
    cancelled_by VARCHAR(25) NULL,
    cancelled_at DATETIME NULL DEFAULT NULL,
    cancel_reason TEXT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_meetings PRIMARY KEY (id),
    CONSTRAINT fk_meetings_organizer_id
        FOREIGN KEY (organizer_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_meetings_cancelled_by
        FOREIGN KEY (cancelled_by) REFERENCES users(id),
    CONSTRAINT fk_meetings_parent_meeting_id
        FOREIGN KEY (parent_meeting_id) REFERENCES meetings(id),
    CONSTRAINT chk_meetings_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_meetings_title_not_blank CHECK ( CHAR_LENGTH(TRIM(title)) BETWEEN 1 AND 255 ),
    CONSTRAINT chk_meetings_type CHECK ( meeting_type IN ('offline', 'online', 'hybrid') ),
    CONSTRAINT chk_meetings_time_duration
        CHECK ( end_time > start_time AND TIMESTAMPDIFF( SECOND, start_time, end_time ) BETWEEN 900 AND 86400 ),
    CONSTRAINT chk_meetings_timezone_not_blank CHECK (CHAR_LENGTH(TRIM(timezone)) > 0),
    CONSTRAINT chk_meetings_link_by_type CHECK (
        ( meeting_type IN ('online', 'hybrid')
          AND meeting_link IS NOT NULL
          AND CHAR_LENGTH(TRIM(meeting_link)) > 0
          AND TRIM(meeting_link) REGEXP '^https?://[^[:space:]]+$' )
        OR ( meeting_type = 'offline'
          AND ( meeting_link IS NULL OR ( CHAR_LENGTH(TRIM(meeting_link)) > 0
          AND TRIM(meeting_link) REGEXP '^https?://[^[:space:]]+$' ) ) )
    ),
    CONSTRAINT chk_meetings_is_private CHECK (is_private IN (0, 1)),
    CONSTRAINT chk_meetings_status
        CHECK ( CAST(status AS BINARY) IN ( 'scheduled', 'in_progress', 'completed', 'cancelled' ) ),
    CONSTRAINT chk_meetings_recurrence_rules CHECK (
        ( parent_meeting_id IS NULL
          AND recurrence_type IS NULL
          AND recurrence_end_date IS NULL
          AND recurrence_count IS NULL )
        OR ( parent_meeting_id IS NULL
          AND recurrence_type IS NOT NULL
          AND recurrence_type IN ('weekly', 'monthly')
          AND ( ( recurrence_end_date IS NOT NULL
          AND recurrence_count IS NULL )
        OR ( recurrence_end_date IS NULL
          AND recurrence_count IS NOT NULL
          AND recurrence_count BETWEEN 1
          AND 52 ) ) )
        OR ( parent_meeting_id IS NOT NULL
          AND parent_meeting_id <> id
          AND recurrence_type IS NULL
          AND recurrence_end_date IS NULL
          AND recurrence_count IS NULL )
    ),
    CONSTRAINT chk_meetings_cancelled_info
        CHECK ( status <> 'cancelled' OR ( cancelled_by IS NOT NULL AND cancelled_at IS NOT NULL ) ),
    CONSTRAINT chk_meetings_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 6. Nguoi tham du
CREATE TABLE participants (
    id VARCHAR(25) NOT NULL,
    meeting_id VARCHAR(25) NOT NULL,
    user_id VARCHAR(25) NOT NULL,
    is_required BOOLEAN NOT NULL DEFAULT TRUE,
    attendance_mode VARCHAR(20) NOT NULL,
    response_status VARCHAR(20) NOT NULL DEFAULT 'pending',
    invited_at DATETIME NULL DEFAULT NULL,
    responded_at DATETIME NULL DEFAULT NULL,
    check_in_time DATETIME NULL DEFAULT NULL,
    check_out_time DATETIME NULL DEFAULT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_participants PRIMARY KEY (id),
    CONSTRAINT uk_participants_meeting_user UNIQUE (meeting_id, user_id),
    CONSTRAINT fk_participants_meeting_id
        FOREIGN KEY (meeting_id) REFERENCES meetings(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_participants_user_id
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_participants_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_participants_is_required CHECK (is_required IN (0, 1)),
    CONSTRAINT chk_participants_attendance_mode CHECK ( attendance_mode IN ('offline', 'online') ),
    CONSTRAINT chk_participants_response_status
        CHECK ( response_status IN ( 'pending', 'accepted', 'declined' ) ),
    CONSTRAINT chk_participants_pending_response
        CHECK ( response_status <> 'pending' OR responded_at IS NULL ),
    CONSTRAINT chk_participants_check_out
        CHECK ( check_out_time IS NULL OR ( check_in_time IS NOT NULL AND check_out_time >= check_in_time ) ),
    CONSTRAINT chk_participants_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 7. Phong hop
CREATE TABLE rooms (
    id VARCHAR(25) NOT NULL,
    room_code VARCHAR(50) NOT NULL,
    room_name VARCHAR(100) NOT NULL,
    location VARCHAR(255) NOT NULL,
    capacity INT UNSIGNED NOT NULL,
    requires_permission BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    description TEXT NULL,
    qr_code VARCHAR(255) NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_rooms PRIMARY KEY (id),
    CONSTRAINT uk_rooms_room_code UNIQUE (room_code),
    CONSTRAINT uk_rooms_qr_code UNIQUE (qr_code),
    CONSTRAINT chk_rooms_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_rooms_code_not_blank CHECK (CHAR_LENGTH(TRIM(room_code)) > 0),
    CONSTRAINT chk_rooms_name_not_blank CHECK (CHAR_LENGTH(TRIM(room_name)) > 0),
    CONSTRAINT chk_rooms_location_not_blank CHECK (CHAR_LENGTH(TRIM(location)) > 0),
    CONSTRAINT chk_rooms_capacity CHECK (capacity > 0),
    CONSTRAINT chk_rooms_requires_permission CHECK (requires_permission IN (0, 1)),
    CONSTRAINT chk_rooms_status CHECK ( status IN ('active', 'maintenance', 'inactive') ),
    CONSTRAINT chk_rooms_qr_code CHECK ( qr_code IS NULL OR CHAR_LENGTH(TRIM(qr_code)) > 0 ),
    CONSTRAINT chk_rooms_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 8. Thiet bi
CREATE TABLE equipment (
    id VARCHAR(25) NOT NULL,
    asset_code VARCHAR(50) NOT NULL,
    equipment_name VARCHAR(100) NOT NULL,
    equipment_type VARCHAR(50) NOT NULL,
    fixed_room_id VARCHAR(25) NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    description TEXT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_equipment PRIMARY KEY (id),
    CONSTRAINT uk_equipment_asset_code UNIQUE (asset_code),
    CONSTRAINT fk_equipment_fixed_room_id
        FOREIGN KEY (fixed_room_id) REFERENCES rooms(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_equipment_id_not_blank CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_equipment_asset_code CHECK (CHAR_LENGTH(TRIM(asset_code)) > 0),
    CONSTRAINT chk_equipment_name CHECK (CHAR_LENGTH(TRIM(equipment_name)) > 0),
    CONSTRAINT chk_equipment_type CHECK (CHAR_LENGTH(TRIM(equipment_type)) > 0),
    CONSTRAINT chk_equipment_status CHECK ( status IN ('active', 'maintenance', 'inactive') ),
    CONSTRAINT chk_equipment_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 9. Luot dat phong
CREATE TABLE room_bookings (
    id VARCHAR(25) NOT NULL,
    meeting_id VARCHAR(25) NOT NULL,
    room_id VARCHAR(25) NOT NULL,
    booked_by_user_id VARCHAR(25) NOT NULL,
    booked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'confirmed',
    cancelled_at TIMESTAMP NULL DEFAULT NULL,
    cancel_reason VARCHAR(255) NULL,
    auto_cancelled BOOLEAN NOT NULL DEFAULT FALSE,
    note TEXT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_room_bookings PRIMARY KEY (id),
    CONSTRAINT fk_room_bookings_meeting_id
        FOREIGN KEY (meeting_id) REFERENCES meetings(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_room_bookings_room_id
        FOREIGN KEY (room_id) REFERENCES rooms(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_room_bookings_booked_by
        FOREIGN KEY (booked_by_user_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_room_bookings_id CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_room_bookings_auto CHECK (auto_cancelled=0 OR (auto_cancelled=1 AND status='cancelled')),
    CONSTRAINT chk_room_bookings_status CHECK ( status IN ('confirmed', 'cancelled', 'completed') ),
    CONSTRAINT chk_room_bookings_cancelled CHECK ( status <> 'cancelled' OR cancelled_at IS NOT NULL ),
    CONSTRAINT chk_room_bookings_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 10. Luot dat thiet bi
CREATE TABLE equipment_bookings (
    id VARCHAR(25) NOT NULL,
    meeting_id VARCHAR(25) NOT NULL,
    equipment_id VARCHAR(25) NOT NULL,
    booked_by_user_id VARCHAR(25) NOT NULL,
    booked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'confirmed',
    cancelled_at TIMESTAMP NULL DEFAULT NULL,
    cancel_reason VARCHAR(255) NULL,
    auto_cancelled BOOLEAN NOT NULL DEFAULT FALSE,
    note TEXT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_equipment_bookings PRIMARY KEY (id),
    CONSTRAINT fk_equipment_bookings_meeting_id
        FOREIGN KEY (meeting_id) REFERENCES meetings(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_equipment_bookings_equipment_id
        FOREIGN KEY (equipment_id) REFERENCES equipment(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_equipment_bookings_booked_by
        FOREIGN KEY (booked_by_user_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_equipment_bookings_id CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_equipment_bookings_auto CHECK (auto_cancelled=0 OR (auto_cancelled=1 AND status='cancelled')),
    CONSTRAINT chk_equipment_bookings_status CHECK ( status IN ('confirmed', 'cancelled', 'completed') ),
    CONSTRAINT chk_equipment_bookings_cancelled
        CHECK ( status <> 'cancelled' OR cancelled_at IS NOT NULL ),
    CONSTRAINT chk_equipment_bookings_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 11. Phan quyen dat phong
CREATE TABLE room_role (
    room_id VARCHAR(25) NOT NULL,
    role_id VARCHAR(25) NOT NULL,
    configured_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_room_role PRIMARY KEY (room_id, role_id),
    CONSTRAINT fk_room_role_room_id
        FOREIGN KEY (room_id) REFERENCES rooms(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_room_role_role_id
        FOREIGN KEY (role_id) REFERENCES roles(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 12. Thong bao
CREATE TABLE notifications (
    id VARCHAR(25) NOT NULL,
    meeting_id VARCHAR(25) NOT NULL,
    recipient_user_id VARCHAR(25) NOT NULL,
    event_key VARCHAR(100) NOT NULL,
    event_type VARCHAR(50) NOT NULL,
    channel VARCHAR(20) NOT NULL,
    title VARCHAR(255) NOT NULL,
    content TEXT NOT NULL,
    send_status VARCHAR(20) NOT NULL DEFAULT 'pending',
    scheduled_at TIMESTAMP NULL DEFAULT NULL,
    sent_at TIMESTAMP NULL DEFAULT NULL,
    read_at TIMESTAMP NULL DEFAULT NULL,
    attempt_count INT UNSIGNED NOT NULL DEFAULT 0,
    last_error VARCHAR(500) NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_notifications PRIMARY KEY (id),
    CONSTRAINT uk_notifications_event_recipient_channel UNIQUE ( meeting_id, event_key, recipient_user_id, channel ),
    CONSTRAINT fk_notifications_meeting_id
        FOREIGN KEY (meeting_id) REFERENCES meetings(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT fk_notifications_recipient_user_id
        FOREIGN KEY (recipient_user_id) REFERENCES users(id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,
    CONSTRAINT chk_notifications_id CHECK (CHAR_LENGTH(TRIM(id)) > 0),
    CONSTRAINT chk_notifications_event_key CHECK (CHAR_LENGTH(TRIM(event_key)) > 0),
    CONSTRAINT chk_notifications_event_type
        CHECK ( event_type IN ( 'invitation', 'meeting_change', 'meeting_cancel', 'reminder', 'response_change' ) ),
    CONSTRAINT chk_notifications_channel CHECK ( channel IN ('email', 'app', 'push') ),
    CONSTRAINT chk_notifications_title CHECK (CHAR_LENGTH(TRIM(title)) > 0),
    CONSTRAINT chk_notifications_content CHECK (CHAR_LENGTH(TRIM(content)) > 0),
    CONSTRAINT chk_notifications_send_status
        CHECK ( send_status IN ( 'pending', 'sent', 'failed', 'stopped' ) ),
    CONSTRAINT chk_notifications_attempt_count CHECK (attempt_count >= 0),
    CONSTRAINT chk_notifications_sent_at CHECK ( send_status <> 'sent' OR sent_at IS NOT NULL ),
    CONSTRAINT chk_notifications_last_error
        CHECK ( send_status <> 'failed' OR ( last_error IS NOT NULL AND CHAR_LENGTH(TRIM(last_error)) > 0 ) ),
    CONSTRAINT chk_notifications_scheduled_at
        CHECK ( event_type <> 'reminder' OR scheduled_at IS NOT NULL ),
    CONSTRAINT chk_notifications_updated_at CHECK (updated_at >= created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 13. Gioi han cac luot dat dang duoc xac nhan.
CREATE UNIQUE INDEX uk_room_bookings_confirmed_meeting
    ON room_bookings (
        (CASE WHEN status = 'confirmed' THEN meeting_id ELSE NULL END)
    );

CREATE UNIQUE INDEX uk_equipment_bookings_confirmed_pair
    ON equipment_bookings (
        (CASE WHEN status = 'confirmed' THEN meeting_id ELSE NULL END),
        (CASE WHEN status = 'confirmed' THEN equipment_id ELSE NULL END)
    );

-- 14. Tim cac luot con hieu luc theo phong hoac thiet bi.
CREATE INDEX idx_room_bookings_conflict
    ON room_bookings (room_id, status, meeting_id);

CREATE INDEX idx_equipment_bookings_conflict
    ON equipment_bookings (equipment_id, status, meeting_id);

CREATE INDEX idx_meetings_schedule
    ON meetings (status, start_time, end_time);

CREATE INDEX idx_notifications_dispatch
    ON notifications (send_status, scheduled_at);

-- 16. Lich su trang thai cuoc hop (V4) + Khoa bat bien (V4.1)
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE TABLE meeting_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    meeting_id VARCHAR(25) NOT NULL,
    cancelled_at DATETIME NULL COMMENT 'Mốc hủy gốc UTC. Dòng cũ chưa có thông tin giữ NULL',
    old_status VARCHAR(20) NULL COMMENT 'NULL = ảnh chụp bản ghi đã hủy trước khi nâng cấp',
    new_status VARCHAR(20) NOT NULL,
    changed_by VARCHAR(25) NOT NULL,
    changed_at DATETIME(6) NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
    reason TEXT NULL,
    KEY idx_mh_timeline (meeting_id, changed_at, id),
    CONSTRAINT fk_mh_meeting FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_mh_actor FOREIGN KEY (changed_by) REFERENCES users(id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_mh_transition CHECK (
        new_status IN ('scheduled','cancelled','in_progress','completed') AND
        ((old_status IS NULL AND new_status='cancelled') OR
         (old_status IS NOT NULL AND old_status IN ('scheduled','cancelled','in_progress','completed') AND old_status<>new_status))
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- 17. Bản chụp độc lập với bản ghi nguồn. Không tạo FK ở audit_logs để cho phép xóa nghiệp vụ.
-- Trạng thái có riêng meeting_history. Cặp khóa ghép trong entity_id là chuỗi JSON theo thứ tự PK.
CREATE TABLE audit_logs (
 id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 entity_type VARCHAR(30) NOT NULL,
 entity_id VARCHAR(384) NOT NULL,
 meeting_id VARCHAR(25) NULL,
 action VARCHAR(30) NOT NULL,
 changed_fields JSON NOT NULL COMMENT 'Danh sách tên cột; log nhập V4.1 có định dạng riêng',
 old_data JSON NULL,
 new_data JSON NULL,
 changed_by VARCHAR(25) NULL COMMENT 'NULL khi thao tác SQL không truyền người dùng ứng dụng',
 db_account VARCHAR(288) NOT NULL,
 changed_at DATETIME(6) NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
 reason TEXT NULL,
 KEY idx_audit_meeting_timeline(meeting_id,changed_at,id),
 KEY idx_audit_entity(entity_type,entity_id,id),
 KEY idx_audit_actor(changed_by,changed_at),
 CONSTRAINT chk_audit_entity_type CHECK(entity_type IN ('department','role','user','user_role','meeting','participant','room','equipment','room_booking','equipment_booking','room_role','notification')),
 CONSTRAINT chk_audit_id CHECK(CHAR_LENGTH(TRIM(entity_id))>0),
 CONSTRAINT chk_audit_meeting CHECK(
   (entity_type='meeting' AND meeting_id IS NOT NULL AND meeting_id=entity_id) OR
   (entity_type IN ('room_booking','equipment_booking','participant','notification') AND meeting_id IS NOT NULL) OR
   (entity_type NOT IN ('meeting','room_booking','equipment_booking','participant','notification') AND meeting_id IS NULL)),
 CONSTRAINT chk_audit_event CHECK(
  (action='INSERT' AND old_data IS NULL AND new_data IS NOT NULL) OR
  (action='DELETE' AND old_data IS NOT NULL AND new_data IS NULL) OR
  (action='UPDATE' AND old_data IS NOT NULL AND new_data IS NOT NULL) OR
  (action LIKE 'V4.1:%' AND db_account='V4.1 import' AND old_data IS NULL AND new_data IS NULL)),
 CONSTRAINT chk_audit_fields CHECK(JSON_LENGTH(changed_fields)>0 AND
  ((action LIKE 'V4.1:%' AND JSON_TYPE(changed_fields)='OBJECT') OR JSON_TYPE(changed_fields)='ARRAY'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Dữ liệu nhập có mã hành động V4.1:... và giữ JSON diff cũ trừ các trường cần che.
DELIMITER $$
CREATE PROCEDURE n2_import_once()
SQL SECURITY INVOKER
BEGIN
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET SESSION SQL_SAFE_UPDATES=@n2_previous_safe; RESIGNAL; END;
 IF @copy_from_v42=1 THEN
 START TRANSACTION WITH CONSISTENT SNAPSHOT;
 INSERT INTO departments (id,department_code,name,description,status,created_at,updated_at)
 SELECT id,department_code,name,description,status,created_at,updated_at FROM meeting_management_v4_2.departments;
 INSERT INTO roles (id,role_code,name,description,can_create_meeting,can_manage_other_meetings,status,created_at,updated_at)
 SELECT id,role_code,name,description,can_create_meeting,can_manage_other_meetings,status,created_at,updated_at FROM meeting_management_v4_2.roles;
 INSERT INTO users (id,employee_code,full_name,email,password,phone,avatar_url,department_id,status,created_at,updated_at)
 SELECT id,employee_code,full_name,email,password,phone,avatar_url,department_id,status,created_at,updated_at FROM meeting_management_v4_2.users;
 INSERT INTO user_role (user_id,role_id,granted_at,granted_by)
 SELECT user_id,role_id,granted_at,granted_by FROM meeting_management_v4_2.user_role;
 INSERT INTO meetings (id,title,description,organizer_id,meeting_type,start_time,end_time,timezone,meeting_link,is_private,status,recurrence_type,recurrence_end_date,recurrence_count,parent_meeting_id,cancelled_by,cancelled_at,cancel_reason,created_at,updated_at)
 SELECT id,title,description,organizer_id,meeting_type,start_time,end_time,timezone,meeting_link,is_private,status,recurrence_type,recurrence_end_date,recurrence_count,parent_meeting_id,cancelled_by,cancelled_at,cancel_reason,created_at,updated_at FROM meeting_management_v4_2.meetings ORDER BY parent_meeting_id IS NOT NULL,id;
 INSERT INTO participants (id,meeting_id,user_id,is_required,attendance_mode,response_status,invited_at,responded_at,check_in_time,check_out_time,created_at,updated_at)
 SELECT id,meeting_id,user_id,is_required,attendance_mode,response_status,invited_at,responded_at,check_in_time,check_out_time,created_at,updated_at FROM meeting_management_v4_2.participants;
 INSERT INTO rooms (id,room_code,room_name,location,capacity,requires_permission,status,description,qr_code,created_at,updated_at)
 SELECT id,room_code,room_name,location,capacity,requires_permission,status,description,qr_code,created_at,updated_at FROM meeting_management_v4_2.rooms;
 INSERT INTO equipment (id,asset_code,equipment_name,equipment_type,fixed_room_id,status,description,created_at,updated_at)
 SELECT id,asset_code,equipment_name,equipment_type,fixed_room_id,status,description,created_at,updated_at FROM meeting_management_v4_2.equipment;
 INSERT INTO room_bookings (id,meeting_id,room_id,booked_by_user_id,booked_at,status,cancelled_at,cancel_reason,note,created_at,updated_at)
 SELECT id,meeting_id,room_id,booked_by_user_id,booked_at,status,cancelled_at,cancel_reason,note,created_at,updated_at FROM meeting_management_v4_2.room_bookings;
 INSERT INTO equipment_bookings (id,meeting_id,equipment_id,booked_by_user_id,booked_at,status,cancelled_at,cancel_reason,note,created_at,updated_at)
 SELECT id,meeting_id,equipment_id,booked_by_user_id,booked_at,status,cancelled_at,cancel_reason,note,created_at,updated_at FROM meeting_management_v4_2.equipment_bookings;
 INSERT INTO room_role (room_id,role_id,configured_at)
 SELECT room_id,role_id,configured_at FROM meeting_management_v4_2.room_role;
 INSERT INTO notifications (id,meeting_id,recipient_user_id,event_key,event_type,channel,title,content,send_status,scheduled_at,sent_at,read_at,attempt_count,last_error,created_at,updated_at)
 SELECT id,meeting_id,recipient_user_id,event_key,event_type,channel,title,content,send_status,scheduled_at,sent_at,read_at,attempt_count,last_error,created_at,updated_at FROM meeting_management_v4_2.notifications;

 INSERT INTO meeting_history(id,meeting_id,old_status,new_status,changed_by,changed_at,reason)
 SELECT id,meeting_id,old_status,new_status,changed_by,changed_at,reason FROM meeting_management_v4_2.meeting_history;
 INSERT INTO audit_logs(id,entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 SELECT id,entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason
 FROM meeting_management_v4_2.audit_logs;
 IF EXISTS (SELECT 1 FROM meetings m JOIN room_bookings b ON b.meeting_id=m.id WHERE m.status='cancelled' AND b.status='cancelled')
 OR EXISTS (SELECT 1 FROM meetings m JOIN equipment_bookings b ON b.meeting_id=m.id WHERE m.status='cancelled' AND b.status='cancelled') THEN
   IF @restore_rooms IS NULL OR @restore_equipment IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='IMPORT - Review cancelled bookings and supply both ID lists';
   END IF;
 END IF;
 IF @restore_rooms IS NOT NULL THEN
   IF JSON_TYPE(@restore_rooms)<>'ARRAY' THEN
     SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='IMPORT - Expected JSON array';
   END IF;
   UPDATE room_bookings b JOIN meetings m ON b.meeting_id=m.id
   SET b.auto_cancelled=1,b.updated_at=b.updated_at WHERE b.status='cancelled' AND m.status='cancelled'
   AND JSON_CONTAINS(@restore_rooms,JSON_QUOTE(b.id)) AND b.id IS NOT NULL;
   IF ROW_COUNT()<>JSON_LENGTH(@restore_rooms) THEN
     SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='IMPORT - Invalid/duplicate room_bookings ID';
   END IF;
 END IF;
 IF @restore_equipment IS NOT NULL THEN
   IF JSON_TYPE(@restore_equipment)<>'ARRAY' THEN
     SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='IMPORT - Expected JSON array';
   END IF;
   UPDATE equipment_bookings b JOIN meetings m ON b.meeting_id=m.id
   SET b.auto_cancelled=1,b.updated_at=b.updated_at WHERE b.status='cancelled' AND m.status='cancelled'
   AND JSON_CONTAINS(@restore_equipment,JSON_QUOTE(b.id)) AND b.id IS NOT NULL;
   IF ROW_COUNT()<>JSON_LENGTH(@restore_equipment) THEN
     SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='IMPORT - Invalid/duplicate equipment_bookings ID';
   END IF;
 END IF;
 COMMIT;
 ELSEIF NOT (@copy_from_v42 <=> 0) THEN
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid copy_from_v42';
 END IF;
END$$
DELIMITER ;
SET SESSION SQL_SAFE_UPDATES=0;
CALL n2_import_once();
SET SESSION SQL_SAFE_UPDATES=@n2_previous_safe;
DROP PROCEDURE n2_import_once;

-- 15. Trigger nghiep vu V3
DELIMITER $$

CREATE TRIGGER trg_room_bookings_before_insert
BEFORE INSERT ON room_bookings
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_zone VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_hits INT DEFAULT 0;
    DECLARE v_unknown INT DEFAULT 0;
    DECLARE v_capacity INT UNSIGNED;
    DECLARE v_mode VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_resource_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_restricted BOOLEAN;

    IF NEW.auto_cancelled<>0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - No automatic flag on insert';
    END IF;
    IF NEW.status = 'confirmed' THEN
        SELECT COUNT(*) INTO v_hits FROM users
        WHERE id = NEW.booked_by_user_id AND status = 'active' FOR SHARE;
        IF v_hits = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt không tồn tại, đã bị khóa hoặc ngừng hoạt động.';
        END IF;
        SELECT start_time, end_time, timezone, status, meeting_type
          INTO v_start, v_end, v_zone, v_status, v_mode
        FROM meetings WHERE id = NEW.meeting_id FOR SHARE;
        IF v_status IS NULL OR v_status = 'cancelled' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không thể xác nhận lượt đặt cho buổi họp đã hủy hoặc không tồn tại.';
        END IF;

        IF v_mode = 'online' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Họp trực tuyến không đặt phòng.';
        END IF;
        SELECT requires_permission, capacity, status INTO v_restricted, v_capacity, v_resource_status
        FROM rooms WHERE id = NEW.room_id FOR UPDATE;
        IF v_resource_status <> 'active' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ROOM_STATUS - Phòng đang bảo trì hoặc ngừng hoạt động.';
        END IF;
        SELECT COUNT(*) INTO v_hits FROM participants
        WHERE meeting_id = NEW.meeting_id AND response_status = 'accepted'
          AND attendance_mode = 'offline' FOR SHARE;
        IF v_hits > v_capacity THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Phòng không đủ chỗ cho người đã đồng ý dự trực tiếp.';
        END IF;
        IF v_restricted = 1 THEN
            SELECT COUNT(*) INTO v_hits
            FROM user_role ur
            JOIN users u ON u.id = ur.user_id AND u.status = 'active'
            JOIN roles r ON r.id = ur.role_id AND r.status = 'active'
            JOIN room_role rr ON rr.role_id = r.id AND rr.room_id = NEW.room_id
            WHERE ur.user_id = NEW.booked_by_user_id
            FOR SHARE;
            IF v_hits = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L04 - Người đặt chưa có vai trò được phép đặt phòng này.';
            END IF;
        END IF;

        SET v_zone = CASE v_zone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                     WHEN 'UTC' THEN '+00:00' ELSE v_zone END;
        SET v_start = CONVERT_TZ(v_start, v_zone, '+00:00');
        SET v_end = CONVERT_TZ(v_end, v_zone, '+00:00');
        IF v_start IS NULL OR v_end IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ họp sang UTC.';
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM room_bookings b
        JOIN meetings m ON m.id = b.meeting_id
        WHERE b.room_id = NEW.room_id
          AND b.meeting_id <> NEW.meeting_id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L01 - Phòng đã được đặt trong khoảng thời gian này.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_room_bookings_before_update
BEFORE UPDATE ON room_bookings
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_zone VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_hits INT DEFAULT 0;
    DECLARE v_unknown INT DEFAULT 0;
    DECLARE v_capacity INT UNSIGNED;
    DECLARE v_mode VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_resource_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_restricted BOOLEAN;

    -- Chỉ chuyển cờ khi trạng thái cuộc họp cha đã đổi. Không đọc nội dung cancel_reason.
    IF OLD.auto_cancelled=1 AND (NEW.meeting_id<>OLD.meeting_id OR NEW.room_id<>OLD.room_id OR NEW.id<>OLD.id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - Cannot move a suspended booking';
    END IF;
    IF OLD.auto_cancelled<>NEW.auto_cancelled AND NOT (
      (OLD.status='confirmed' AND NEW.status='cancelled' AND NEW.auto_cancelled=1
       AND NEW.meeting_id=OLD.meeting_id AND NEW.room_id=OLD.room_id
       AND EXISTS(SELECT 1 FROM meetings WHERE id=OLD.meeting_id AND status='cancelled'))
      OR (OLD.auto_cancelled=1 AND NEW.auto_cancelled=0 AND NEW.status='confirmed'
       AND EXISTS(SELECT 1 FROM meetings WHERE id=OLD.meeting_id AND status='scheduled'))
    ) THEN
       SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - Flag managed by meeting lifecycle';
    END IF;
    IF NEW.status = 'confirmed'
       AND (OLD.status <> 'confirmed' OR NEW.meeting_id <> OLD.meeting_id
            OR NEW.room_id <> OLD.room_id OR NEW.booked_by_user_id <> OLD.booked_by_user_id) THEN
        SELECT COUNT(*) INTO v_hits FROM users
        WHERE id = NEW.booked_by_user_id AND status = 'active' FOR SHARE;
        IF v_hits = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt không tồn tại, đã bị khóa hoặc ngừng hoạt động.';
        END IF;
        SELECT start_time, end_time, timezone, status, meeting_type
          INTO v_start, v_end, v_zone, v_status, v_mode
        FROM meetings WHERE id = NEW.meeting_id FOR SHARE;
        IF v_status IS NULL OR v_status = 'cancelled' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không thể xác nhận lượt đặt cho buổi họp đã hủy hoặc không tồn tại.';
        END IF;

        IF v_mode = 'online' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Họp trực tuyến không đặt phòng.';
        END IF;
        SELECT requires_permission, capacity, status INTO v_restricted, v_capacity, v_resource_status
        FROM rooms WHERE id = NEW.room_id FOR UPDATE;
        IF v_resource_status <> 'active' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ROOM_STATUS - Phòng đang bảo trì hoặc ngừng hoạt động.';
        END IF;
        SELECT COUNT(*) INTO v_hits FROM participants
        WHERE meeting_id = NEW.meeting_id AND response_status = 'accepted'
          AND attendance_mode = 'offline' FOR SHARE;
        IF v_hits > v_capacity THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Phòng không đủ chỗ cho người đã đồng ý dự trực tiếp.';
        END IF;
        IF v_restricted = 1 THEN
            SELECT COUNT(*) INTO v_hits
            FROM user_role ur
            JOIN users u ON u.id = ur.user_id AND u.status = 'active'
            JOIN roles r ON r.id = ur.role_id AND r.status = 'active'
            JOIN room_role rr ON rr.role_id = r.id AND rr.room_id = NEW.room_id
            WHERE ur.user_id = NEW.booked_by_user_id
            FOR SHARE;
            IF v_hits = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L04 - Người đặt chưa có vai trò được phép đặt phòng này.';
            END IF;
        END IF;

        SET v_zone = CASE v_zone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                     WHEN 'UTC' THEN '+00:00' ELSE v_zone END;
        SET v_start = CONVERT_TZ(v_start, v_zone, '+00:00');
        SET v_end = CONVERT_TZ(v_end, v_zone, '+00:00');
        IF v_start IS NULL OR v_end IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ họp sang UTC.';
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM room_bookings b
        JOIN meetings m ON m.id = b.meeting_id
        WHERE b.room_id = NEW.room_id
          AND b.meeting_id <> NEW.meeting_id
          AND b.id <> OLD.id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L01 - Phòng đã được đặt trong khoảng thời gian này.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_equipment_bookings_before_insert
BEFORE INSERT ON equipment_bookings
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_zone VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_hits INT DEFAULT 0;
    DECLARE v_unknown INT DEFAULT 0;
    DECLARE v_capacity INT UNSIGNED;
    DECLARE v_mode VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_resource_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_fixed_room VARCHAR(25);

    IF NEW.auto_cancelled<>0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - No automatic flag on insert';
    END IF;
    IF NEW.status = 'confirmed' THEN
        SELECT COUNT(*) INTO v_hits FROM users
        WHERE id = NEW.booked_by_user_id AND status = 'active' FOR SHARE;
        IF v_hits = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt không tồn tại, đã bị khóa hoặc ngừng hoạt động.';
        END IF;
        SELECT start_time, end_time, timezone, status, meeting_type
          INTO v_start, v_end, v_zone, v_status, v_mode
        FROM meetings WHERE id = NEW.meeting_id FOR SHARE;
        IF v_status IS NULL OR v_status = 'cancelled' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không thể xác nhận lượt đặt cho buổi họp đã hủy hoặc không tồn tại.';
        END IF;

        SELECT fixed_room_id, status INTO v_fixed_room, v_resource_status
        FROM equipment WHERE id = NEW.equipment_id FOR UPDATE;
        IF v_resource_status <> 'active' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EQUIP_STATUS - Thiết bị đang bảo trì hoặc ngừng hoạt động.';
        END IF;
        IF v_fixed_room IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L03 - Thiết bị cố định đi kèm phòng, không được đặt riêng.';
        END IF;

        SET v_zone = CASE v_zone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                     WHEN 'UTC' THEN '+00:00' ELSE v_zone END;
        SET v_start = CONVERT_TZ(v_start, v_zone, '+00:00');
        SET v_end = CONVERT_TZ(v_end, v_zone, '+00:00');
        IF v_start IS NULL OR v_end IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ họp sang UTC.';
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM equipment_bookings b
        JOIN meetings m ON m.id = b.meeting_id
        WHERE b.equipment_id = NEW.equipment_id
          AND b.meeting_id <> NEW.meeting_id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L02 - Thiết bị đã được đặt trong khoảng thời gian này.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_equipment_bookings_before_update
BEFORE UPDATE ON equipment_bookings
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_zone VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_hits INT DEFAULT 0;
    DECLARE v_unknown INT DEFAULT 0;
    DECLARE v_capacity INT UNSIGNED;
    DECLARE v_mode VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_resource_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_status VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_fixed_room VARCHAR(25);

    -- Chỉ chuyển cờ khi trạng thái cuộc họp cha đã đổi. Không đọc nội dung cancel_reason.
    IF OLD.auto_cancelled=1 AND (NEW.meeting_id<>OLD.meeting_id OR NEW.equipment_id<>OLD.equipment_id OR NEW.id<>OLD.id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - Cannot move a suspended booking';
    END IF;
    IF OLD.auto_cancelled<>NEW.auto_cancelled AND NOT (
      (OLD.status='confirmed' AND NEW.status='cancelled' AND NEW.auto_cancelled=1
       AND NEW.meeting_id=OLD.meeting_id AND NEW.equipment_id=OLD.equipment_id
       AND EXISTS(SELECT 1 FROM meetings WHERE id=OLD.meeting_id AND status='cancelled'))
      OR (OLD.auto_cancelled=1 AND NEW.auto_cancelled=0 AND NEW.status='confirmed'
       AND EXISTS(SELECT 1 FROM meetings WHERE id=OLD.meeting_id AND status='scheduled'))
    ) THEN
       SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUTO_FLAG - Flag managed by meeting lifecycle';
    END IF;
    IF NEW.status = 'confirmed'
       AND (OLD.status <> 'confirmed' OR NEW.meeting_id <> OLD.meeting_id
            OR NEW.equipment_id <> OLD.equipment_id OR NEW.booked_by_user_id <> OLD.booked_by_user_id) THEN
        SELECT COUNT(*) INTO v_hits FROM users
        WHERE id = NEW.booked_by_user_id AND status = 'active' FOR SHARE;
        IF v_hits = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt không tồn tại, đã bị khóa hoặc ngừng hoạt động.';
        END IF;
        SELECT start_time, end_time, timezone, status, meeting_type
          INTO v_start, v_end, v_zone, v_status, v_mode
        FROM meetings WHERE id = NEW.meeting_id FOR SHARE;
        IF v_status IS NULL OR v_status = 'cancelled' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không thể xác nhận lượt đặt cho buổi họp đã hủy hoặc không tồn tại.';
        END IF;

        SELECT fixed_room_id, status INTO v_fixed_room, v_resource_status
        FROM equipment WHERE id = NEW.equipment_id FOR UPDATE;
        IF v_resource_status <> 'active' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EQUIP_STATUS - Thiết bị đang bảo trì hoặc ngừng hoạt động.';
        END IF;
        IF v_fixed_room IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L03 - Thiết bị cố định đi kèm phòng, không được đặt riêng.';
        END IF;

        SET v_zone = CASE v_zone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                     WHEN 'UTC' THEN '+00:00' ELSE v_zone END;
        SET v_start = CONVERT_TZ(v_start, v_zone, '+00:00');
        SET v_end = CONVERT_TZ(v_end, v_zone, '+00:00');
        IF v_start IS NULL OR v_end IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ họp sang UTC.';
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM equipment_bookings b
        JOIN meetings m ON m.id = b.meeting_id
        WHERE b.equipment_id = NEW.equipment_id
          AND b.meeting_id <> NEW.meeting_id
          AND b.id <> OLD.id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L02 - Thiết bị đã được đặt trong khoảng thời gian này.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_meetings_before_insert
BEFORE INSERT ON meetings
FOR EACH ROW
BEGIN
    DECLARE v_parent_org VARCHAR(25);
    DECLARE v_limit INT UNSIGNED;
    DECLARE v_until DATE;
    DECLARE v_first DATETIME;
    DECLARE v_count BIGINT DEFAULT 0;
    DECLARE v_bad BIGINT DEFAULT 0;
    DECLARE v_tz VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_ptz VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_local DATETIME;

    IF NEW.organizer_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_count
        FROM users u
        JOIN user_role ur ON ur.user_id = u.id
        JOIN roles r ON r.id = ur.role_id
        WHERE u.id = NEW.organizer_id AND u.status = 'active'
          AND r.status = 'active' AND r.can_create_meeting = 1
        FOR SHARE;
        IF v_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUTH - Người tổ chức bị khóa, không hoạt động hoặc thiếu quyền tạo lịch.';
        END IF;
    END IF;

    SET v_tz = CASE NEW.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE NEW.timezone END;
    IF CONVERT_TZ(NEW.start_time,v_tz,'+00:00') IS NULL
       OR CONVERT_TZ(NEW.end_time,v_tz,'+00:00') IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Múi giờ không hợp lệ hoặc máy chủ thiếu dữ liệu múi giờ.';
    END IF;
    IF NEW.recurrence_end_date < DATE(NEW.start_time) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_DATE - Ngày kết thúc chuỗi trước ngày họp đầu.';
    END IF;
    IF NEW.parent_meeting_id IS NOT NULL THEN
        SELECT p.organizer_id,p.start_time,p.recurrence_count,p.recurrence_end_date,
               CASE p.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE p.timezone END
          INTO v_parent_org,v_first,v_limit,v_until,v_ptz
        FROM meetings p WHERE p.id = NEW.parent_meeting_id AND p.id <> NEW.id
          AND p.parent_meeting_id IS NULL AND p.recurrence_type IS NOT NULL FOR SHARE;
        IF v_parent_org IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L05 - Buổi con phải trỏ tới buổi đầu của chuỗi lặp.';
        END IF;
        SET v_local = CONVERT_TZ(NEW.start_time,v_tz,v_ptz);
        IF v_local IS NULL OR v_local <= v_first OR DATE(v_local) > v_until THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_TIME - Buổi con phải sau buổi đầu và nằm trong hạn lặp.';
        END IF;
        IF v_limit IS NOT NULL THEN
            SELECT id INTO v_parent_org FROM users WHERE id = v_parent_org FOR UPDATE;
            SELECT COUNT(*) INTO v_count FROM meetings c
            WHERE c.parent_meeting_id = NEW.parent_meeting_id FOR SHARE;
            IF v_count + 2 > v_limit THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_COUNT - Vượt số buổi đã khai báo, tính cả buổi đầu.';
            END IF;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_meetings_before_update
BEFORE UPDATE ON meetings
FOR EACH ROW
BEGIN
    DECLARE v_parent_org VARCHAR(25);
    DECLARE v_limit INT UNSIGNED;
    DECLARE v_until DATE;
    DECLARE v_first DATETIME;
    DECLARE v_count BIGINT DEFAULT 0;
    DECLARE v_bad BIGINT DEFAULT 0;
    DECLARE v_tz VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_ptz VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_local DATETIME;
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_zone VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_hits INT DEFAULT 0;
    DECLARE v_unknown INT DEFAULT 0;
    DECLARE v_room_id VARCHAR(25) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_booker VARCHAR(25) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_restricted BOOLEAN;
    DECLARE v_capacity INT UNSIGNED;
    DECLARE v_fixed BIGINT DEFAULT 0;

    IF NEW.status <> OLD.status AND NEW.status IN ('scheduled','cancelled','in_progress','completed') THEN
        IF NOT ((OLD.status='scheduled' AND NEW.status IN ('cancelled','in_progress'))
        OR (OLD.status='cancelled' AND NEW.status='scheduled')
        OR (OLD.status='in_progress' AND NEW.status='completed')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_STATE - Invalid transition';
        END IF;
        IF NEW.status <> 'cancelled' AND (@audit_v4_actor IS NULL OR NOT EXISTS (
             SELECT 1 FROM users WHERE id=CONVERT(@audit_v4_actor USING utf8mb4) COLLATE utf8mb4_unicode_ci AND status='active')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Active actor required';
        END IF;
        IF NEW.status='cancelled' AND @audit_v4_actor IS NOT NULL
           AND NEW.cancelled_by<>CONVERT(@audit_v4_actor USING utf8mb4) COLLATE utf8mb4_unicode_ci THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Mismatched actor';
        END IF;
    END IF;
    IF NEW.status='cancelled' AND OLD.status<>'cancelled' AND NEW.cancelled_by IS NOT NULL
       AND EXISTS(SELECT 1 FROM users WHERE id=NEW.cancelled_by AND status<>'active') THEN
       SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Inactive cancellation actor';
    END IF;
    IF NEW.status<>'cancelled' THEN
        SET NEW.cancelled_at=NULL,NEW.cancelled_by=NULL,NEW.cancel_reason=NULL;
    END IF;
    IF NEW.organizer_id <> OLD.organizer_id OR (OLD.status = 'cancelled' AND NEW.status <> 'cancelled') THEN
        SELECT COUNT(*) INTO v_count
        FROM users u
        JOIN user_role ur ON ur.user_id = u.id
        JOIN roles r ON r.id = ur.role_id
        WHERE u.id = NEW.organizer_id AND u.status = 'active'
          AND r.status = 'active' AND r.can_create_meeting = 1
        FOR SHARE;
        IF v_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUTH - Người tổ chức bị khóa, không hoạt động hoặc thiếu quyền tạo lịch.';
        END IF;
    END IF;

    SET v_tz = CASE NEW.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE NEW.timezone END;
    IF CONVERT_TZ(NEW.start_time,v_tz,'+00:00') IS NULL
       OR CONVERT_TZ(NEW.end_time,v_tz,'+00:00') IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Múi giờ không hợp lệ hoặc máy chủ thiếu dữ liệu múi giờ.';
    END IF;
    IF NEW.recurrence_end_date < DATE(NEW.start_time) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_DATE - Ngày kết thúc chuỗi trước ngày họp đầu.';
    END IF;
    IF NEW.parent_meeting_id IS NOT NULL THEN
        SELECT p.organizer_id,p.start_time,p.recurrence_count,p.recurrence_end_date,
               CASE p.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE p.timezone END
          INTO v_parent_org,v_first,v_limit,v_until,v_ptz
        FROM meetings p WHERE p.id = NEW.parent_meeting_id AND p.id <> NEW.id
          AND p.parent_meeting_id IS NULL AND p.recurrence_type IS NOT NULL FOR SHARE;
        IF v_parent_org IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L05 - Buổi con phải trỏ tới buổi đầu của chuỗi lặp.';
        END IF;
        SET v_local = CONVERT_TZ(NEW.start_time,v_tz,v_ptz);
        IF v_local IS NULL OR v_local <= v_first OR DATE(v_local) > v_until THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_TIME - Buổi con phải sau buổi đầu và nằm trong hạn lặp.';
        END IF;
        IF v_limit IS NOT NULL THEN
            SELECT id INTO v_parent_org FROM users WHERE id = v_parent_org FOR UPDATE;
            SELECT COUNT(*) INTO v_count FROM meetings c
            WHERE c.parent_meeting_id = NEW.parent_meeting_id AND c.id <> OLD.id FOR SHARE;
            IF v_count + 2 > v_limit THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_COUNT - Vượt số buổi đã khai báo, tính cả buổi đầu.';
            END IF;
        END IF;
    END IF;

    IF OLD.recurrence_type IS NOT NULL THEN
        SELECT COUNT(*),COALESCE(SUM(
          COALESCE(CONVERT_TZ(c.start_time,CASE c.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE c.timezone END,v_tz) <= NEW.start_time,1)
          OR (NEW.recurrence_end_date IS NOT NULL AND
              DATE(CONVERT_TZ(c.start_time,CASE c.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
             WHEN 'UTC' THEN '+00:00' ELSE c.timezone END,v_tz)) > NEW.recurrence_end_date)),0)
          INTO v_count,v_bad
        FROM meetings c WHERE c.parent_meeting_id = OLD.id FOR SHARE;
        IF v_count > 0 AND (NEW.recurrence_type IS NULL OR NEW.parent_meeting_id IS NOT NULL) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L05 - Không thể bỏ lặp khi còn buổi con.';
        END IF;
        IF v_count + 1 > NEW.recurrence_count OR v_bad > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SERIES_LIMIT - Thay đổi làm buổi con nằm ngoài giới hạn chuỗi.';
        END IF;
    END IF;

    IF NEW.meeting_type <> OLD.meeting_type OR (OLD.status = 'cancelled' AND NEW.status <> 'cancelled') THEN
        IF NEW.meeting_type = 'online' THEN
            SELECT COUNT(*) INTO v_bad FROM room_bookings
            WHERE meeting_id = OLD.id AND status = 'confirmed' FOR SHARE;
            IF v_bad > 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Hãy hủy đặt phòng trước khi chuyển sang trực tuyến.';
            END IF;
        END IF;
        IF NEW.meeting_type IN ('offline','online') THEN
            SELECT COUNT(*) INTO v_bad FROM participants
            WHERE meeting_id = OLD.id AND attendance_mode <> NEW.meeting_type FOR SHARE;
            IF v_bad > 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Hình thức tham dự chưa phù hợp với hình thức họp.';
            END IF;
        END IF;
    END IF;

    IF NEW.status <> 'cancelled'
       AND (NEW.start_time <> OLD.start_time OR NEW.end_time <> OLD.end_time
            OR NEW.timezone <> OLD.timezone OR OLD.status = 'cancelled') THEN
        SET v_start = NEW.start_time;
        SET v_end = NEW.end_time;
        SET v_zone = NEW.timezone;
        SET v_zone = CASE v_zone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                     WHEN 'UTC' THEN '+00:00' ELSE v_zone END;
        SET v_start = CONVERT_TZ(v_start, v_zone, '+00:00');
        SET v_end = CONVERT_TZ(v_end, v_zone, '+00:00');
        IF v_start IS NULL OR v_end IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ họp sang UTC.';
        END IF;

        SELECT MAX(b.room_id), MAX(b.booked_by_user_id), MAX(r.requires_permission),
               MAX(r.capacity), COUNT(CASE WHEN r.status <> 'active' THEN 1 END)
          INTO v_room_id, v_booker, v_restricted, v_capacity, v_bad
        FROM room_bookings b JOIN rooms r ON r.id = b.room_id
        WHERE b.meeting_id = OLD.id AND b.status = 'confirmed' FOR UPDATE;
        IF v_room_id IS NOT NULL THEN
            IF v_bad > 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ROOM_STATUS - Phòng đang bảo trì hoặc ngừng hoạt động.';
            END IF;
            SELECT COUNT(*) INTO v_hits FROM users
            WHERE id = v_booker AND status = 'active' FOR SHARE;
            IF v_hits = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt phòng bị khóa hoặc ngừng hoạt động.';
            END IF;
            IF v_restricted = 1 THEN
                SELECT COUNT(*) INTO v_hits FROM user_role ur
                JOIN roles r ON r.id = ur.role_id AND r.status = 'active'
                JOIN room_role rr ON rr.role_id = r.id AND rr.room_id = v_room_id
                WHERE ur.user_id = v_booker FOR SHARE;
                IF v_hits = 0 THEN
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L04 - Người đặt không còn quyền sử dụng phòng này.';
                END IF;
            END IF;
            SELECT COUNT(*) INTO v_hits FROM participants
            WHERE meeting_id = OLD.id AND response_status = 'accepted'
              AND attendance_mode = 'offline' FOR SHARE;
            IF v_hits > v_capacity THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Phòng không đủ chỗ cho người đã đồng ý dự trực tiếp.';
            END IF;
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM room_bookings own
        JOIN room_bookings b ON b.room_id = own.room_id
        JOIN meetings m ON m.id = b.meeting_id
        WHERE own.meeting_id = OLD.id AND own.status = 'confirmed'
          AND b.meeting_id <> OLD.id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L01 - Phòng đã được đặt trong khoảng thời gian này.';
        END IF;

        SELECT COUNT(CASE WHEN e.status <> 'active' THEN 1 END), COUNT(e.fixed_room_id)
          INTO v_bad, v_fixed
        FROM equipment_bookings b JOIN equipment e ON e.id = b.equipment_id
        WHERE b.meeting_id = OLD.id AND b.status = 'confirmed' FOR UPDATE;
        IF v_bad > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EQUIP_STATUS - Thiết bị đang bảo trì hoặc ngừng hoạt động.';
        END IF;
        IF v_fixed > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L03 - Thiết bị cố định đi kèm phòng, không được đặt riêng.';
        END IF;
        SELECT COUNT(CASE WHEN u.status <> 'active' OR u.id IS NULL THEN 1 END) INTO v_bad
        FROM equipment_bookings b LEFT JOIN users u ON u.id = b.booked_by_user_id
        WHERE b.meeting_id = OLD.id AND b.status = 'confirmed' FOR SHARE;
        IF v_bad > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BOOKER_STATUS - Người đặt thiết bị bị khóa hoặc ngừng hoạt động.';
        END IF;

        SELECT COALESCE(SUM(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') < v_end
               AND CONVERT_TZ(m.end_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00') > v_start), 0),
               COUNT(*) - COUNT(CONVERT_TZ(m.start_time,
                   CASE m.timezone WHEN 'Asia/Ho_Chi_Minh' THEN '+07:00'
                                   WHEN 'UTC' THEN '+00:00' ELSE m.timezone END, '+00:00'))
          INTO v_hits, v_unknown
        FROM equipment_bookings own
        JOIN equipment_bookings b ON b.equipment_id = own.equipment_id
        JOIN meetings m ON m.id = b.meeting_id
        WHERE own.meeting_id = OLD.id AND own.status = 'confirmed'
          AND b.meeting_id <> OLD.id
          AND b.status = 'confirmed' AND m.status <> 'cancelled'
        FOR SHARE;
        IF v_unknown > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'TZ - Không quy đổi được giờ của lịch đã đặt.';
        END IF;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L02 - Thiết bị đã được đặt trong khoảng thời gian này.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_participants_before_insert
BEFORE INSERT ON participants
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_seats INT UNSIGNED;
    DECLARE v_used BIGINT;
    IF NEW.response_status IN ('accepted','declined') AND NEW.responded_at IS NULL THEN
        SET NEW.responded_at = CURRENT_TIMESTAMP;
    END IF;
    SELECT meeting_type INTO v_type FROM meetings WHERE id = NEW.meeting_id FOR UPDATE;
    IF v_type IN ('offline','online') AND NEW.attendance_mode <> v_type THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Hình thức tham dự không phù hợp với cuộc họp.';
    END IF;
    IF NEW.response_status = 'accepted' AND NEW.attendance_mode = 'offline' THEN
        SELECT MAX(r.capacity) INTO v_seats
        FROM room_bookings b JOIN rooms r ON r.id = b.room_id
        WHERE b.meeting_id = NEW.meeting_id AND b.status = 'confirmed' FOR SHARE;
        IF v_seats IS NOT NULL THEN
            SELECT COUNT(*) INTO v_used FROM participants p
            WHERE p.meeting_id = NEW.meeting_id AND p.response_status = 'accepted'
              AND p.attendance_mode = 'offline' FOR SHARE;
            IF v_used >= v_seats THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Đã hết chỗ dự trực tiếp. Phản hồi cũ được giữ nguyên.';
            END IF;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_notifications_before_insert
BEFORE INSERT ON notifications
FOR EACH ROW
BEGIN
    IF NEW.send_status = 'pending' AND NEW.sent_at IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PENDING - Thông báo đang chờ không được có thời điểm gửi.';
    END IF;
END$$

CREATE TRIGGER trg_participants_before_update
BEFORE UPDATE ON participants
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    DECLARE v_seats INT UNSIGNED;
    DECLARE v_used BIGINT;
    IF NEW.response_status IN ('accepted','declined') AND NEW.responded_at IS NULL THEN
        SET NEW.responded_at = CURRENT_TIMESTAMP;
    END IF;
    IF NEW.response_status IN ('accepted','declined') AND NEW.response_status <> OLD.response_status
       AND NEW.responded_at <=> OLD.responded_at THEN
        SET NEW.responded_at = CURRENT_TIMESTAMP;
    END IF;
    SELECT meeting_type INTO v_type FROM meetings WHERE id = NEW.meeting_id FOR UPDATE;
    IF v_type IN ('offline','online') AND NEW.attendance_mode <> v_type THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MODE - Hình thức tham dự không phù hợp với cuộc họp.';
    END IF;
    IF NEW.response_status = 'accepted' AND NEW.attendance_mode = 'offline' THEN
        SELECT MAX(r.capacity) INTO v_seats
        FROM room_bookings b JOIN rooms r ON r.id = b.room_id
        WHERE b.meeting_id = NEW.meeting_id AND b.status = 'confirmed' FOR SHARE;
        IF v_seats IS NOT NULL THEN
            SELECT COUNT(*) INTO v_used FROM participants p
            WHERE p.meeting_id = NEW.meeting_id AND p.response_status = 'accepted'
              AND p.attendance_mode = 'offline' AND p.id <> OLD.id FOR SHARE;
            IF v_used >= v_seats THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Đã hết chỗ dự trực tiếp. Phản hồi cũ được giữ nguyên.';
            END IF;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_notifications_before_update
BEFORE UPDATE ON notifications
FOR EACH ROW
BEGIN
    IF NEW.send_status = 'pending' AND NEW.sent_at IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PENDING - Thông báo đang chờ không được có thời điểm gửi.';
    END IF;
END$$

CREATE TRIGGER trg_equipment_before_update
BEFORE UPDATE ON equipment
FOR EACH ROW
BEGIN
    DECLARE v_hits BIGINT;
    IF NEW.fixed_room_id IS NOT NULL AND NOT (NEW.fixed_room_id <=> OLD.fixed_room_id) THEN
        SELECT COUNT(*) INTO v_hits FROM equipment_bookings
        WHERE equipment_id = OLD.id AND status = 'confirmed' FOR SHARE;
        IF v_hits > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'L03 - Thiết bị còn lượt đặt riêng. Hãy xử lý lượt đặt trước khi gắn cố định.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_rooms_before_update
BEFORE UPDATE ON rooms
FOR EACH ROW
BEGIN
    DECLARE v_max INT;
    IF NEW.capacity < OLD.capacity THEN
        SELECT COUNT(*) INTO v_max
        FROM room_bookings b JOIN participants p ON p.meeting_id = b.meeting_id
        WHERE b.room_id = OLD.id AND b.status = 'confirmed'
          AND p.response_status = 'accepted' AND p.attendance_mode = 'offline'
        GROUP BY b.meeting_id ORDER BY COUNT(*) DESC LIMIT 1 FOR SHARE;
        IF v_max > NEW.capacity THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CAPACITY - Sức chứa mới thấp hơn số người đã xác nhận dự trực tiếp.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_meetings_after_update
AFTER UPDATE ON meetings
FOR EACH ROW
BEGIN
    DECLARE p_actor TEXT DEFAULT (@audit_v4_actor);
    DECLARE p_reason TEXT DEFAULT (@audit_v4_reason);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN
        SET @audit_v4_actor=p_actor,@audit_v4_reason=p_reason;
        RESIGNAL;
    END;
    IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
        SET @audit_v4_actor=NEW.cancelled_by,@audit_v4_reason=NEW.cancel_reason;
        UPDATE room_bookings SET status = 'cancelled', cancelled_at = CURRENT_TIMESTAMP,
               auto_cancelled = 1, cancel_reason = 'Hủy theo cuộc họp'
        WHERE meeting_id = NEW.id AND status = 'confirmed';
        UPDATE equipment_bookings SET status = 'cancelled', cancelled_at = CURRENT_TIMESTAMP,
               auto_cancelled = 1, cancel_reason = 'Hủy theo cuộc họp'
        WHERE meeting_id = NEW.id AND status = 'confirmed';
        SET @audit_v4_actor=p_actor,@audit_v4_reason=p_reason;
    ELSEIF OLD.status = 'cancelled' AND NEW.status = 'scheduled' THEN
        UPDATE room_bookings SET status = 'confirmed', auto_cancelled = 0, cancelled_at = NULL, cancel_reason = NULL
        WHERE meeting_id = NEW.id AND status = 'cancelled'
          AND auto_cancelled=1;
        UPDATE equipment_bookings SET status = 'confirmed', auto_cancelled = 0, cancelled_at = NULL, cancel_reason = NULL
        WHERE meeting_id = NEW.id AND status = 'cancelled'
          AND auto_cancelled=1;
    END IF;
END$$

DELIMITER ;


DELIMITER $$
CREATE TRIGGER trg_meetings_history_v4 AFTER UPDATE ON meetings
FOR EACH ROW FOLLOWS trg_meetings_after_update
BEGIN
 IF OLD.status<>NEW.status THEN
   INSERT INTO meeting_history(meeting_id,old_status,new_status,cancelled_at,changed_by,changed_at,reason)
   VALUES(NEW.id,OLD.status,NEW.status,CASE WHEN NEW.status='cancelled' THEN NEW.cancelled_at WHEN OLD.status='cancelled' THEN OLD.cancelled_at END,IF(NEW.status='cancelled',NEW.cancelled_by,@audit_v4_actor),
      UTC_TIMESTAMP(6),IF(NEW.status='cancelled',NEW.cancel_reason,@audit_v4_reason));
 END IF;
END$$
CREATE TRIGGER trg_meeting_history_before_update
BEFORE UPDATE ON meeting_history
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MH_IMMUTABLE - Không được sửa bản ghi lịch sử trạng thái.';
END$$

CREATE TRIGGER trg_meeting_history_before_delete
BEFORE DELETE ON meeting_history
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'MH_IMMUTABLE - Không được xóa bản ghi lịch sử trạng thái.';
END$$

CREATE TRIGGER trg_audit_logs_before_update
BEFORE UPDATE ON audit_logs
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDIT_IMMUTABLE - Không được sửa bản ghi nhật ký thay đổi.';
END$$

CREATE TRIGGER trg_audit_logs_before_delete
BEFORE DELETE ON audit_logs
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDIT_IMMUTABLE - Không được xóa bản ghi nhật ký thay đổi.';
END$$

CREATE PROCEDURE change_meeting_status(
    IN p_id VARCHAR(25), IN p_from VARCHAR(20), IN p_to VARCHAR(20),
    IN p_actor VARCHAR(25), IN p_reason TEXT)
SQL SECURITY INVOKER
BEGIN
    DECLARE n INT DEFAULT 0;
    DECLARE prev_actor TEXT DEFAULT (@audit_v4_actor);
    DECLARE prev_reason TEXT DEFAULT (@audit_v4_reason);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @audit_v4_actor=prev_actor,@audit_v4_reason=prev_reason;
        RESIGNAL;
    END;
    IF p_from IS NULL OR p_to IS NULL OR CAST(p_from AS BINARY) NOT IN ('scheduled','cancelled','in_progress','completed') OR p_from=p_to OR CAST(p_to AS BINARY) NOT IN ('scheduled','cancelled','in_progress','completed') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_STATE - Invalid or unchanged status';
    END IF;
    IF NOT ((p_from='scheduled' AND p_to IN ('cancelled','in_progress'))
        OR (p_from='cancelled' AND p_to='scheduled')
        OR (p_from='in_progress' AND p_to='completed')) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_STATE - Invalid transition';
    END IF;
    IF NOT EXISTS(SELECT 1 FROM users WHERE id=p_actor AND status='active') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Missing or inactive user';
    END IF;
    SET @audit_v4_actor=p_actor,@audit_v4_reason=p_reason;
    UPDATE meetings SET status=p_to,
        cancelled_by=IF(p_to='cancelled',p_actor,NULL),
        cancelled_at=IF(p_to='cancelled',UTC_TIMESTAMP(),NULL),
        cancel_reason=IF(p_to='cancelled',p_reason,NULL)
    WHERE id=p_id AND status=p_from;
    SET n=ROW_COUNT();
    SET @audit_v4_actor=prev_actor,@audit_v4_reason=prev_reason;
    IF n<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_CONFLICT - Meeting missing or status already changed';
    END IF;
END$$


-- 36 trigger. UPDATE chỉ lưu giá trị cũ/mới của trường thay đổi.
-- INSERT và DELETE chụp bản ghi. Trường riêng tư chỉ có tên trong changed_fields.
-- Trạng thái và thông tin hủy khi chuyển trạng thái đã có trong meeting_history.
-- TIMESTAMP được chuẩn hóa UTC. DATETIME giữ giá trị nghiệp vụ theo múi giờ cuộc họp.
-- Quyền quản lý lịch độc lập với quyền quản lý tài khoản.
CREATE TRIGGER users_guard_status BEFORE UPDATE ON users
FOR EACH ROW
BEGIN
 DECLARE actor VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
 SET actor=@audit_v4_actor;
 IF actor IS NOT NULL AND actor=OLD.id AND OLD.status<>'active' THEN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='USER_INACTIVE - Inactive account cannot act';
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) AND NEW.status IN ('active','inactive','locked') THEN
  IF actor IS NULL OR actor=OLD.id OR actor=NEW.id OR NOT EXISTS (
    SELECT 1 FROM users u JOIN user_role ur ON ur.user_id=u.id JOIN roles r ON r.id=ur.role_id
    WHERE u.id=actor AND u.status='active' AND r.status='active' AND r.can_manage_users=1
  ) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='USER_ADMIN - Requires a different active account with can_manage_users';
  END IF;
 END IF;
END$$

CREATE TRIGGER users_guard_delete BEFORE DELETE ON users
FOR EACH ROW
BEGIN
 IF OLD.status<>'active' AND OLD.id=CONVERT(@audit_v4_actor USING utf8mb4) COLLATE utf8mb4_unicode_ci THEN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='USER_INACTIVE - Inactive account cannot act';
 END IF;
END$$

CREATE TRIGGER audit_validate_actor BEFORE INSERT ON audit_logs
FOR EACH ROW
BEGIN
 IF NEW.action LIKE 'V4.1:%' THEN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUDIT - Import has finished';
 END IF;
 IF NEW.changed_by IS NOT NULL AND NOT (NEW.entity_type='user' AND NEW.entity_id=NEW.changed_by AND NEW.action='DELETE')
 AND NOT EXISTS(SELECT 1 FROM users WHERE id=NEW.changed_by AND status='active') THEN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='AUDIT_ACTOR - Unknown or inactive user';
 END IF;
END$$

CREATE TRIGGER audit_departments_insert AFTER INSERT ON departments
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('department',NEW.id,NULL,'INSERT',JSON_ARRAY('id','department_code','name','description','status','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'department_code',NEW.department_code,
      'name',NEW.name,
      'description',NEW.description,
      'status',NEW.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_departments_update AFTER UPDATE ON departments
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.department_code AS BINARY) <=> CAST(NEW.department_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','department_code');
   SET before_row=JSON_SET(before_row,'$.department_code',OLD.department_code),after_row=JSON_SET(after_row,'$.department_code',NEW.department_code);
 END IF;
 IF NOT (CAST(OLD.name AS BINARY) <=> CAST(NEW.name AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','name');
   SET before_row=JSON_SET(before_row,'$.name',OLD.name),after_row=JSON_SET(after_row,'$.name',NEW.name);
 END IF;
 IF NOT (CAST(OLD.description AS BINARY) <=> CAST(NEW.description AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','description');
   SET before_row=JSON_SET(before_row,'$.description',OLD.description),after_row=JSON_SET(after_row,'$.description',NEW.description);
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('department',NEW.id,NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_departments_delete AFTER DELETE ON departments
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('department',OLD.id,NULL,'DELETE',JSON_ARRAY('id','department_code','name','description','status','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'department_code',OLD.department_code,
      'name',OLD.name,
      'description',OLD.description,
      'status',OLD.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_roles_insert AFTER INSERT ON roles
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('role',NEW.id,NULL,'INSERT',JSON_ARRAY('id','role_code','name','description','can_create_meeting','can_manage_other_meetings','can_manage_users','status','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'role_code',NEW.role_code,
      'name',NEW.name,
      'description',NEW.description,
      'can_create_meeting',NEW.can_create_meeting,
      'can_manage_other_meetings',NEW.can_manage_other_meetings,
      'can_manage_users',NEW.can_manage_users,
      'status',NEW.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_roles_update AFTER UPDATE ON roles
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.role_code AS BINARY) <=> CAST(NEW.role_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','role_code');
   SET before_row=JSON_SET(before_row,'$.role_code',OLD.role_code),after_row=JSON_SET(after_row,'$.role_code',NEW.role_code);
 END IF;
 IF NOT (CAST(OLD.name AS BINARY) <=> CAST(NEW.name AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','name');
   SET before_row=JSON_SET(before_row,'$.name',OLD.name),after_row=JSON_SET(after_row,'$.name',NEW.name);
 END IF;
 IF NOT (CAST(OLD.description AS BINARY) <=> CAST(NEW.description AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','description');
   SET before_row=JSON_SET(before_row,'$.description',OLD.description),after_row=JSON_SET(after_row,'$.description',NEW.description);
 END IF;
 IF NOT (CAST(OLD.can_create_meeting AS BINARY) <=> CAST(NEW.can_create_meeting AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','can_create_meeting');
   SET before_row=JSON_SET(before_row,'$.can_create_meeting',OLD.can_create_meeting),after_row=JSON_SET(after_row,'$.can_create_meeting',NEW.can_create_meeting);
 END IF;
 IF NOT (CAST(OLD.can_manage_other_meetings AS BINARY) <=> CAST(NEW.can_manage_other_meetings AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','can_manage_other_meetings');
   SET before_row=JSON_SET(before_row,'$.can_manage_other_meetings',OLD.can_manage_other_meetings),after_row=JSON_SET(after_row,'$.can_manage_other_meetings',NEW.can_manage_other_meetings);
 END IF;
 IF NOT (CAST(OLD.can_manage_users AS BINARY) <=> CAST(NEW.can_manage_users AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','can_manage_users');
   SET before_row=JSON_SET(before_row,'$.can_manage_users',OLD.can_manage_users),after_row=JSON_SET(after_row,'$.can_manage_users',NEW.can_manage_users);
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('role',NEW.id,NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_roles_delete AFTER DELETE ON roles
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('role',OLD.id,NULL,'DELETE',JSON_ARRAY('id','role_code','name','description','can_create_meeting','can_manage_other_meetings','can_manage_users','status','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'role_code',OLD.role_code,
      'name',OLD.name,
      'description',OLD.description,
      'can_create_meeting',OLD.can_create_meeting,
      'can_manage_other_meetings',OLD.can_manage_other_meetings,
      'can_manage_users',OLD.can_manage_users,
      'status',OLD.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_users_insert AFTER INSERT ON users
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user',NEW.id,NULL,'INSERT',JSON_ARRAY('id','employee_code','full_name','email','password','phone','avatar_url','department_id','status','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'employee_code',NEW.employee_code,
      'department_id',NEW.department_id,
      'status',NEW.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_users_update AFTER UPDATE ON users
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.employee_code AS BINARY) <=> CAST(NEW.employee_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','employee_code');
   SET before_row=JSON_SET(before_row,'$.employee_code',OLD.employee_code),after_row=JSON_SET(after_row,'$.employee_code',NEW.employee_code);
 END IF;
 IF NOT (CAST(OLD.full_name AS BINARY) <=> CAST(NEW.full_name AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','full_name');
 END IF;
 IF NOT (CAST(OLD.email AS BINARY) <=> CAST(NEW.email AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','email');
 END IF;
 IF NOT (CAST(OLD.password AS BINARY) <=> CAST(NEW.password AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','password');
 END IF;
 IF NOT (CAST(OLD.phone AS BINARY) <=> CAST(NEW.phone AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','phone');
 END IF;
 IF NOT (CAST(OLD.avatar_url AS BINARY) <=> CAST(NEW.avatar_url AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','avatar_url');
 END IF;
 IF NOT (CAST(OLD.department_id AS BINARY) <=> CAST(NEW.department_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','department_id');
   SET before_row=JSON_SET(before_row,'$.department_id',OLD.department_id),after_row=JSON_SET(after_row,'$.department_id',NEW.department_id);
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user',NEW.id,NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_users_delete AFTER DELETE ON users
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user',OLD.id,NULL,'DELETE',JSON_ARRAY('id','employee_code','full_name','email','password','phone','avatar_url','department_id','status','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'employee_code',OLD.employee_code,
      'department_id',OLD.department_id,
      'status',OLD.status,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_user_role_insert AFTER INSERT ON user_role
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user_role',CAST(JSON_ARRAY(NEW.user_id,NEW.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'INSERT',JSON_ARRAY('user_id','role_id','granted_at','granted_by'),
   NULL,
   JSON_OBJECT(
      'user_id',NEW.user_id,
      'role_id',NEW.role_id,
      'granted_at',NEW.granted_at,
      'granted_by',NEW.granted_by),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_user_role_update AFTER UPDATE ON user_role
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.user_id AS BINARY) <=> CAST(NEW.user_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','user_id');
   SET before_row=JSON_SET(before_row,'$.user_id',OLD.user_id),after_row=JSON_SET(after_row,'$.user_id',NEW.user_id);
 END IF;
 IF NOT (CAST(OLD.role_id AS BINARY) <=> CAST(NEW.role_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','role_id');
   SET before_row=JSON_SET(before_row,'$.role_id',OLD.role_id),after_row=JSON_SET(after_row,'$.role_id',NEW.role_id);
 END IF;
 IF NOT (CAST(OLD.granted_at AS BINARY) <=> CAST(NEW.granted_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','granted_at');
   SET before_row=JSON_SET(before_row,'$.granted_at',OLD.granted_at),after_row=JSON_SET(after_row,'$.granted_at',NEW.granted_at);
 END IF;
 IF NOT (CAST(OLD.granted_by AS BINARY) <=> CAST(NEW.granted_by AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','granted_by');
   SET before_row=JSON_SET(before_row,'$.granted_by',OLD.granted_by),after_row=JSON_SET(after_row,'$.granted_by',NEW.granted_by);
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user_role',CAST(JSON_ARRAY(NEW.user_id,NEW.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_user_role_delete AFTER DELETE ON user_role
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('user_role',CAST(JSON_ARRAY(OLD.user_id,OLD.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'DELETE',JSON_ARRAY('user_id','role_id','granted_at','granted_by'),
   JSON_OBJECT(
      'user_id',OLD.user_id,
      'role_id',OLD.role_id,
      'granted_at',OLD.granted_at,
      'granted_by',OLD.granted_by),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_meetings_insert AFTER INSERT ON meetings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('meeting',NEW.id,NEW.id,'INSERT',JSON_ARRAY('id','title','description','organizer_id','meeting_type','start_time','end_time','timezone','meeting_link','is_private','status','recurrence_type','recurrence_end_date','recurrence_count','parent_meeting_id','cancelled_by','cancelled_at','cancel_reason','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'title',NEW.title,
      'description',NEW.description,
      'organizer_id',NEW.organizer_id,
      'meeting_type',NEW.meeting_type,
      'start_time',NEW.start_time,
      'end_time',NEW.end_time,
      'timezone',NEW.timezone,
      'is_private',NEW.is_private,
      'status',NEW.status,
      'recurrence_type',NEW.recurrence_type,
      'recurrence_end_date',NEW.recurrence_end_date,
      'recurrence_count',NEW.recurrence_count,
      'parent_meeting_id',NEW.parent_meeting_id,
      'cancelled_by',NEW.cancelled_by,
      'cancelled_at',NEW.cancelled_at,
      'cancel_reason',NEW.cancel_reason,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_meetings_update AFTER UPDATE ON meetings
FOR EACH ROW FOLLOWS trg_meetings_history_v4
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.title AS BINARY) <=> CAST(NEW.title AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','title');
   SET before_row=JSON_SET(before_row,'$.title',OLD.title),after_row=JSON_SET(after_row,'$.title',NEW.title);
 END IF;
 IF NOT (CAST(OLD.description AS BINARY) <=> CAST(NEW.description AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','description');
   SET before_row=JSON_SET(before_row,'$.description',OLD.description),after_row=JSON_SET(after_row,'$.description',NEW.description);
 END IF;
 IF NOT (CAST(OLD.organizer_id AS BINARY) <=> CAST(NEW.organizer_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','organizer_id');
   SET before_row=JSON_SET(before_row,'$.organizer_id',OLD.organizer_id),after_row=JSON_SET(after_row,'$.organizer_id',NEW.organizer_id);
 END IF;
 IF NOT (CAST(OLD.meeting_type AS BINARY) <=> CAST(NEW.meeting_type AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_type');
   SET before_row=JSON_SET(before_row,'$.meeting_type',OLD.meeting_type),after_row=JSON_SET(after_row,'$.meeting_type',NEW.meeting_type);
 END IF;
 IF NOT (CAST(OLD.start_time AS BINARY) <=> CAST(NEW.start_time AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','start_time');
   SET before_row=JSON_SET(before_row,'$.start_time',OLD.start_time),after_row=JSON_SET(after_row,'$.start_time',NEW.start_time);
 END IF;
 IF NOT (CAST(OLD.end_time AS BINARY) <=> CAST(NEW.end_time AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','end_time');
   SET before_row=JSON_SET(before_row,'$.end_time',OLD.end_time),after_row=JSON_SET(after_row,'$.end_time',NEW.end_time);
 END IF;
 IF NOT (CAST(OLD.timezone AS BINARY) <=> CAST(NEW.timezone AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','timezone');
   SET before_row=JSON_SET(before_row,'$.timezone',OLD.timezone),after_row=JSON_SET(after_row,'$.timezone',NEW.timezone);
 END IF;
 IF NOT (CAST(OLD.meeting_link AS BINARY) <=> CAST(NEW.meeting_link AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_link');
 END IF;
 IF NOT (CAST(OLD.is_private AS BINARY) <=> CAST(NEW.is_private AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','is_private');
   SET before_row=JSON_SET(before_row,'$.is_private',OLD.is_private),after_row=JSON_SET(after_row,'$.is_private',NEW.is_private);
 END IF;
 IF OLD.status=NEW.status AND NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.recurrence_type AS BINARY) <=> CAST(NEW.recurrence_type AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','recurrence_type');
   SET before_row=JSON_SET(before_row,'$.recurrence_type',OLD.recurrence_type),after_row=JSON_SET(after_row,'$.recurrence_type',NEW.recurrence_type);
 END IF;
 IF NOT (CAST(OLD.recurrence_end_date AS BINARY) <=> CAST(NEW.recurrence_end_date AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','recurrence_end_date');
   SET before_row=JSON_SET(before_row,'$.recurrence_end_date',OLD.recurrence_end_date),after_row=JSON_SET(after_row,'$.recurrence_end_date',NEW.recurrence_end_date);
 END IF;
 IF NOT (CAST(OLD.recurrence_count AS BINARY) <=> CAST(NEW.recurrence_count AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','recurrence_count');
   SET before_row=JSON_SET(before_row,'$.recurrence_count',OLD.recurrence_count),after_row=JSON_SET(after_row,'$.recurrence_count',NEW.recurrence_count);
 END IF;
 IF NOT (CAST(OLD.parent_meeting_id AS BINARY) <=> CAST(NEW.parent_meeting_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','parent_meeting_id');
   SET before_row=JSON_SET(before_row,'$.parent_meeting_id',OLD.parent_meeting_id),after_row=JSON_SET(after_row,'$.parent_meeting_id',NEW.parent_meeting_id);
 END IF;
 IF OLD.status=NEW.status AND NOT (CAST(OLD.cancelled_by AS BINARY) <=> CAST(NEW.cancelled_by AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancelled_by');
   SET before_row=JSON_SET(before_row,'$.cancelled_by',OLD.cancelled_by),after_row=JSON_SET(after_row,'$.cancelled_by',NEW.cancelled_by);
 END IF;
 IF OLD.status=NEW.status AND NOT (CAST(OLD.cancelled_at AS BINARY) <=> CAST(NEW.cancelled_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancelled_at');
   SET before_row=JSON_SET(before_row,'$.cancelled_at',OLD.cancelled_at),after_row=JSON_SET(after_row,'$.cancelled_at',NEW.cancelled_at);
 END IF;
 IF OLD.status=NEW.status AND NOT (CAST(OLD.cancel_reason AS BINARY) <=> CAST(NEW.cancel_reason AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancel_reason');
   SET before_row=JSON_SET(before_row,'$.cancel_reason',OLD.cancel_reason),after_row=JSON_SET(after_row,'$.cancel_reason',NEW.cancel_reason);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF OLD.status=NEW.status AND NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('meeting',NEW.id,NEW.id,'UPDATE',f,
   before_row,
   after_row,IF(NEW.status='cancelled' AND OLD.status<>NEW.status,NEW.cancelled_by,@audit_v4_actor),USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_meetings_delete AFTER DELETE ON meetings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('meeting',OLD.id,OLD.id,'DELETE',JSON_ARRAY('id','title','description','organizer_id','meeting_type','start_time','end_time','timezone','meeting_link','is_private','status','recurrence_type','recurrence_end_date','recurrence_count','parent_meeting_id','cancelled_by','cancelled_at','cancel_reason','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'title',OLD.title,
      'description',OLD.description,
      'organizer_id',OLD.organizer_id,
      'meeting_type',OLD.meeting_type,
      'start_time',OLD.start_time,
      'end_time',OLD.end_time,
      'timezone',OLD.timezone,
      'is_private',OLD.is_private,
      'status',OLD.status,
      'recurrence_type',OLD.recurrence_type,
      'recurrence_end_date',OLD.recurrence_end_date,
      'recurrence_count',OLD.recurrence_count,
      'parent_meeting_id',OLD.parent_meeting_id,
      'cancelled_by',OLD.cancelled_by,
      'cancelled_at',OLD.cancelled_at,
      'cancel_reason',OLD.cancel_reason,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_participants_insert AFTER INSERT ON participants
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('participant',NEW.id,NEW.meeting_id,'INSERT',JSON_ARRAY('id','meeting_id','user_id','is_required','attendance_mode','response_status','invited_at','responded_at','check_in_time','check_out_time','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'meeting_id',NEW.meeting_id,
      'user_id',NEW.user_id,
      'is_required',NEW.is_required,
      'attendance_mode',NEW.attendance_mode,
      'response_status',NEW.response_status,
      'invited_at',NEW.invited_at,
      'responded_at',NEW.responded_at,
      'check_in_time',NEW.check_in_time,
      'check_out_time',NEW.check_out_time,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_participants_update AFTER UPDATE ON participants
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.meeting_id AS BINARY) <=> CAST(NEW.meeting_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_id');
   SET before_row=JSON_SET(before_row,'$.meeting_id',OLD.meeting_id),after_row=JSON_SET(after_row,'$.meeting_id',NEW.meeting_id);
 END IF;
 IF NOT (CAST(OLD.user_id AS BINARY) <=> CAST(NEW.user_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','user_id');
   SET before_row=JSON_SET(before_row,'$.user_id',OLD.user_id),after_row=JSON_SET(after_row,'$.user_id',NEW.user_id);
 END IF;
 IF NOT (CAST(OLD.is_required AS BINARY) <=> CAST(NEW.is_required AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','is_required');
   SET before_row=JSON_SET(before_row,'$.is_required',OLD.is_required),after_row=JSON_SET(after_row,'$.is_required',NEW.is_required);
 END IF;
 IF NOT (CAST(OLD.attendance_mode AS BINARY) <=> CAST(NEW.attendance_mode AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','attendance_mode');
   SET before_row=JSON_SET(before_row,'$.attendance_mode',OLD.attendance_mode),after_row=JSON_SET(after_row,'$.attendance_mode',NEW.attendance_mode);
 END IF;
 IF NOT (CAST(OLD.response_status AS BINARY) <=> CAST(NEW.response_status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','response_status');
   SET before_row=JSON_SET(before_row,'$.response_status',OLD.response_status),after_row=JSON_SET(after_row,'$.response_status',NEW.response_status);
 END IF;
 IF NOT (CAST(OLD.invited_at AS BINARY) <=> CAST(NEW.invited_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','invited_at');
   SET before_row=JSON_SET(before_row,'$.invited_at',OLD.invited_at),after_row=JSON_SET(after_row,'$.invited_at',NEW.invited_at);
 END IF;
 IF NOT (CAST(OLD.responded_at AS BINARY) <=> CAST(NEW.responded_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','responded_at');
   SET before_row=JSON_SET(before_row,'$.responded_at',OLD.responded_at),after_row=JSON_SET(after_row,'$.responded_at',NEW.responded_at);
 END IF;
 IF NOT (CAST(OLD.check_in_time AS BINARY) <=> CAST(NEW.check_in_time AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','check_in_time');
   SET before_row=JSON_SET(before_row,'$.check_in_time',OLD.check_in_time),after_row=JSON_SET(after_row,'$.check_in_time',NEW.check_in_time);
 END IF;
 IF NOT (CAST(OLD.check_out_time AS BINARY) <=> CAST(NEW.check_out_time AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','check_out_time');
   SET before_row=JSON_SET(before_row,'$.check_out_time',OLD.check_out_time),after_row=JSON_SET(after_row,'$.check_out_time',NEW.check_out_time);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('participant',NEW.id,NEW.meeting_id,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_participants_delete AFTER DELETE ON participants
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('participant',OLD.id,OLD.meeting_id,'DELETE',JSON_ARRAY('id','meeting_id','user_id','is_required','attendance_mode','response_status','invited_at','responded_at','check_in_time','check_out_time','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'meeting_id',OLD.meeting_id,
      'user_id',OLD.user_id,
      'is_required',OLD.is_required,
      'attendance_mode',OLD.attendance_mode,
      'response_status',OLD.response_status,
      'invited_at',OLD.invited_at,
      'responded_at',OLD.responded_at,
      'check_in_time',OLD.check_in_time,
      'check_out_time',OLD.check_out_time,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_rooms_insert AFTER INSERT ON rooms
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room',NEW.id,NULL,'INSERT',JSON_ARRAY('id','room_code','room_name','location','capacity','requires_permission','status','description','qr_code','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'room_code',NEW.room_code,
      'room_name',NEW.room_name,
      'location',NEW.location,
      'capacity',NEW.capacity,
      'requires_permission',NEW.requires_permission,
      'status',NEW.status,
      'description',NEW.description,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_rooms_update AFTER UPDATE ON rooms
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.room_code AS BINARY) <=> CAST(NEW.room_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','room_code');
   SET before_row=JSON_SET(before_row,'$.room_code',OLD.room_code),after_row=JSON_SET(after_row,'$.room_code',NEW.room_code);
 END IF;
 IF NOT (CAST(OLD.room_name AS BINARY) <=> CAST(NEW.room_name AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','room_name');
   SET before_row=JSON_SET(before_row,'$.room_name',OLD.room_name),after_row=JSON_SET(after_row,'$.room_name',NEW.room_name);
 END IF;
 IF NOT (CAST(OLD.location AS BINARY) <=> CAST(NEW.location AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','location');
   SET before_row=JSON_SET(before_row,'$.location',OLD.location),after_row=JSON_SET(after_row,'$.location',NEW.location);
 END IF;
 IF NOT (CAST(OLD.capacity AS BINARY) <=> CAST(NEW.capacity AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','capacity');
   SET before_row=JSON_SET(before_row,'$.capacity',OLD.capacity),after_row=JSON_SET(after_row,'$.capacity',NEW.capacity);
 END IF;
 IF NOT (CAST(OLD.requires_permission AS BINARY) <=> CAST(NEW.requires_permission AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','requires_permission');
   SET before_row=JSON_SET(before_row,'$.requires_permission',OLD.requires_permission),after_row=JSON_SET(after_row,'$.requires_permission',NEW.requires_permission);
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.description AS BINARY) <=> CAST(NEW.description AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','description');
   SET before_row=JSON_SET(before_row,'$.description',OLD.description),after_row=JSON_SET(after_row,'$.description',NEW.description);
 END IF;
 IF NOT (CAST(OLD.qr_code AS BINARY) <=> CAST(NEW.qr_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','qr_code');
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room',NEW.id,NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_rooms_delete AFTER DELETE ON rooms
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room',OLD.id,NULL,'DELETE',JSON_ARRAY('id','room_code','room_name','location','capacity','requires_permission','status','description','qr_code','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'room_code',OLD.room_code,
      'room_name',OLD.room_name,
      'location',OLD.location,
      'capacity',OLD.capacity,
      'requires_permission',OLD.requires_permission,
      'status',OLD.status,
      'description',OLD.description,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_equipment_insert AFTER INSERT ON equipment
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment',NEW.id,NULL,'INSERT',JSON_ARRAY('id','asset_code','equipment_name','equipment_type','fixed_room_id','status','description','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'asset_code',NEW.asset_code,
      'equipment_name',NEW.equipment_name,
      'equipment_type',NEW.equipment_type,
      'fixed_room_id',NEW.fixed_room_id,
      'status',NEW.status,
      'description',NEW.description,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_equipment_update AFTER UPDATE ON equipment
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.asset_code AS BINARY) <=> CAST(NEW.asset_code AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','asset_code');
   SET before_row=JSON_SET(before_row,'$.asset_code',OLD.asset_code),after_row=JSON_SET(after_row,'$.asset_code',NEW.asset_code);
 END IF;
 IF NOT (CAST(OLD.equipment_name AS BINARY) <=> CAST(NEW.equipment_name AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','equipment_name');
   SET before_row=JSON_SET(before_row,'$.equipment_name',OLD.equipment_name),after_row=JSON_SET(after_row,'$.equipment_name',NEW.equipment_name);
 END IF;
 IF NOT (CAST(OLD.equipment_type AS BINARY) <=> CAST(NEW.equipment_type AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','equipment_type');
   SET before_row=JSON_SET(before_row,'$.equipment_type',OLD.equipment_type),after_row=JSON_SET(after_row,'$.equipment_type',NEW.equipment_type);
 END IF;
 IF NOT (CAST(OLD.fixed_room_id AS BINARY) <=> CAST(NEW.fixed_room_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','fixed_room_id');
   SET before_row=JSON_SET(before_row,'$.fixed_room_id',OLD.fixed_room_id),after_row=JSON_SET(after_row,'$.fixed_room_id',NEW.fixed_room_id);
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.description AS BINARY) <=> CAST(NEW.description AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','description');
   SET before_row=JSON_SET(before_row,'$.description',OLD.description),after_row=JSON_SET(after_row,'$.description',NEW.description);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment',NEW.id,NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_equipment_delete AFTER DELETE ON equipment
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment',OLD.id,NULL,'DELETE',JSON_ARRAY('id','asset_code','equipment_name','equipment_type','fixed_room_id','status','description','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'asset_code',OLD.asset_code,
      'equipment_name',OLD.equipment_name,
      'equipment_type',OLD.equipment_type,
      'fixed_room_id',OLD.fixed_room_id,
      'status',OLD.status,
      'description',OLD.description,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_room_bookings_insert AFTER INSERT ON room_bookings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_booking',NEW.id,NEW.meeting_id,'INSERT',JSON_ARRAY('id','meeting_id','room_id','booked_by_user_id','booked_at','status','cancelled_at','cancel_reason','auto_cancelled','note','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'meeting_id',NEW.meeting_id,
      'room_id',NEW.room_id,
      'booked_by_user_id',NEW.booked_by_user_id,
      'booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.booked_at),'1970-01-01 00:00:00'),
      'status',NEW.status,
      'cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.cancelled_at),'1970-01-01 00:00:00'),
      'cancel_reason',NEW.cancel_reason,
      'auto_cancelled',NEW.auto_cancelled,
      'note',NEW.note,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_room_bookings_update AFTER UPDATE ON room_bookings
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.meeting_id AS BINARY) <=> CAST(NEW.meeting_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_id');
   SET before_row=JSON_SET(before_row,'$.meeting_id',OLD.meeting_id),after_row=JSON_SET(after_row,'$.meeting_id',NEW.meeting_id);
 END IF;
 IF NOT (CAST(OLD.room_id AS BINARY) <=> CAST(NEW.room_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','room_id');
   SET before_row=JSON_SET(before_row,'$.room_id',OLD.room_id),after_row=JSON_SET(after_row,'$.room_id',NEW.room_id);
 END IF;
 IF NOT (CAST(OLD.booked_by_user_id AS BINARY) <=> CAST(NEW.booked_by_user_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','booked_by_user_id');
   SET before_row=JSON_SET(before_row,'$.booked_by_user_id',OLD.booked_by_user_id),after_row=JSON_SET(after_row,'$.booked_by_user_id',NEW.booked_by_user_id);
 END IF;
 IF NOT (CAST(OLD.booked_at AS BINARY) <=> CAST(NEW.booked_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','booked_at');
   SET before_row=JSON_SET(before_row,'$.booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.booked_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.booked_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.cancelled_at AS BINARY) <=> CAST(NEW.cancelled_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancelled_at');
   SET before_row=JSON_SET(before_row,'$.cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.cancelled_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.cancelled_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.cancel_reason AS BINARY) <=> CAST(NEW.cancel_reason AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancel_reason');
   SET before_row=JSON_SET(before_row,'$.cancel_reason',OLD.cancel_reason),after_row=JSON_SET(after_row,'$.cancel_reason',NEW.cancel_reason);
 END IF;
 IF NOT (CAST(OLD.auto_cancelled AS BINARY) <=> CAST(NEW.auto_cancelled AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','auto_cancelled');
   SET before_row=JSON_SET(before_row,'$.auto_cancelled',OLD.auto_cancelled),after_row=JSON_SET(after_row,'$.auto_cancelled',NEW.auto_cancelled);
 END IF;
 IF NOT (CAST(OLD.note AS BINARY) <=> CAST(NEW.note AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','note');
   SET before_row=JSON_SET(before_row,'$.note',OLD.note),after_row=JSON_SET(after_row,'$.note',NEW.note);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_booking',NEW.id,NEW.meeting_id,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_room_bookings_delete AFTER DELETE ON room_bookings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_booking',OLD.id,OLD.meeting_id,'DELETE',JSON_ARRAY('id','meeting_id','room_id','booked_by_user_id','booked_at','status','cancelled_at','cancel_reason','auto_cancelled','note','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'meeting_id',OLD.meeting_id,
      'room_id',OLD.room_id,
      'booked_by_user_id',OLD.booked_by_user_id,
      'booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.booked_at),'1970-01-01 00:00:00'),
      'status',OLD.status,
      'cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.cancelled_at),'1970-01-01 00:00:00'),
      'cancel_reason',OLD.cancel_reason,
      'auto_cancelled',OLD.auto_cancelled,
      'note',OLD.note,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_equipment_bookings_insert AFTER INSERT ON equipment_bookings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment_booking',NEW.id,NEW.meeting_id,'INSERT',JSON_ARRAY('id','meeting_id','equipment_id','booked_by_user_id','booked_at','status','cancelled_at','cancel_reason','auto_cancelled','note','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'meeting_id',NEW.meeting_id,
      'equipment_id',NEW.equipment_id,
      'booked_by_user_id',NEW.booked_by_user_id,
      'booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.booked_at),'1970-01-01 00:00:00'),
      'status',NEW.status,
      'cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.cancelled_at),'1970-01-01 00:00:00'),
      'cancel_reason',NEW.cancel_reason,
      'auto_cancelled',NEW.auto_cancelled,
      'note',NEW.note,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_equipment_bookings_update AFTER UPDATE ON equipment_bookings
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.meeting_id AS BINARY) <=> CAST(NEW.meeting_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_id');
   SET before_row=JSON_SET(before_row,'$.meeting_id',OLD.meeting_id),after_row=JSON_SET(after_row,'$.meeting_id',NEW.meeting_id);
 END IF;
 IF NOT (CAST(OLD.equipment_id AS BINARY) <=> CAST(NEW.equipment_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','equipment_id');
   SET before_row=JSON_SET(before_row,'$.equipment_id',OLD.equipment_id),after_row=JSON_SET(after_row,'$.equipment_id',NEW.equipment_id);
 END IF;
 IF NOT (CAST(OLD.booked_by_user_id AS BINARY) <=> CAST(NEW.booked_by_user_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','booked_by_user_id');
   SET before_row=JSON_SET(before_row,'$.booked_by_user_id',OLD.booked_by_user_id),after_row=JSON_SET(after_row,'$.booked_by_user_id',NEW.booked_by_user_id);
 END IF;
 IF NOT (CAST(OLD.booked_at AS BINARY) <=> CAST(NEW.booked_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','booked_at');
   SET before_row=JSON_SET(before_row,'$.booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.booked_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.booked_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.status AS BINARY) <=> CAST(NEW.status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','status');
   SET before_row=JSON_SET(before_row,'$.status',OLD.status),after_row=JSON_SET(after_row,'$.status',NEW.status);
 END IF;
 IF NOT (CAST(OLD.cancelled_at AS BINARY) <=> CAST(NEW.cancelled_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancelled_at');
   SET before_row=JSON_SET(before_row,'$.cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.cancelled_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.cancelled_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.cancel_reason AS BINARY) <=> CAST(NEW.cancel_reason AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','cancel_reason');
   SET before_row=JSON_SET(before_row,'$.cancel_reason',OLD.cancel_reason),after_row=JSON_SET(after_row,'$.cancel_reason',NEW.cancel_reason);
 END IF;
 IF NOT (CAST(OLD.auto_cancelled AS BINARY) <=> CAST(NEW.auto_cancelled AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','auto_cancelled');
   SET before_row=JSON_SET(before_row,'$.auto_cancelled',OLD.auto_cancelled),after_row=JSON_SET(after_row,'$.auto_cancelled',NEW.auto_cancelled);
 END IF;
 IF NOT (CAST(OLD.note AS BINARY) <=> CAST(NEW.note AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','note');
   SET before_row=JSON_SET(before_row,'$.note',OLD.note),after_row=JSON_SET(after_row,'$.note',NEW.note);
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment_booking',NEW.id,NEW.meeting_id,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_equipment_bookings_delete AFTER DELETE ON equipment_bookings
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('equipment_booking',OLD.id,OLD.meeting_id,'DELETE',JSON_ARRAY('id','meeting_id','equipment_id','booked_by_user_id','booked_at','status','cancelled_at','cancel_reason','auto_cancelled','note','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'meeting_id',OLD.meeting_id,
      'equipment_id',OLD.equipment_id,
      'booked_by_user_id',OLD.booked_by_user_id,
      'booked_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.booked_at),'1970-01-01 00:00:00'),
      'status',OLD.status,
      'cancelled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.cancelled_at),'1970-01-01 00:00:00'),
      'cancel_reason',OLD.cancel_reason,
      'auto_cancelled',OLD.auto_cancelled,
      'note',OLD.note,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_room_role_insert AFTER INSERT ON room_role
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_role',CAST(JSON_ARRAY(NEW.room_id,NEW.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'INSERT',JSON_ARRAY('room_id','role_id','configured_at'),
   NULL,
   JSON_OBJECT(
      'room_id',NEW.room_id,
      'role_id',NEW.role_id,
      'configured_at',NEW.configured_at),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_room_role_update AFTER UPDATE ON room_role
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.room_id AS BINARY) <=> CAST(NEW.room_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','room_id');
   SET before_row=JSON_SET(before_row,'$.room_id',OLD.room_id),after_row=JSON_SET(after_row,'$.room_id',NEW.room_id);
 END IF;
 IF NOT (CAST(OLD.role_id AS BINARY) <=> CAST(NEW.role_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','role_id');
   SET before_row=JSON_SET(before_row,'$.role_id',OLD.role_id),after_row=JSON_SET(after_row,'$.role_id',NEW.role_id);
 END IF;
 IF NOT (CAST(OLD.configured_at AS BINARY) <=> CAST(NEW.configured_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','configured_at');
   SET before_row=JSON_SET(before_row,'$.configured_at',OLD.configured_at),after_row=JSON_SET(after_row,'$.configured_at',NEW.configured_at);
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_role',CAST(JSON_ARRAY(NEW.room_id,NEW.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_room_role_delete AFTER DELETE ON room_role
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('room_role',CAST(JSON_ARRAY(OLD.room_id,OLD.role_id) AS CHAR CHARACTER SET utf8mb4),NULL,'DELETE',JSON_ARRAY('room_id','role_id','configured_at'),
   JSON_OBJECT(
      'room_id',OLD.room_id,
      'role_id',OLD.role_id,
      'configured_at',OLD.configured_at),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_notifications_insert AFTER INSERT ON notifications
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('notification',NEW.id,NEW.meeting_id,'INSERT',JSON_ARRAY('id','meeting_id','recipient_user_id','event_key','event_type','channel','title','content','send_status','scheduled_at','sent_at','read_at','attempt_count','last_error','created_at','updated_at'),
   NULL,
   JSON_OBJECT(
      'id',NEW.id,
      'meeting_id',NEW.meeting_id,
      'recipient_user_id',NEW.recipient_user_id,
      'event_key',NEW.event_key,
      'event_type',NEW.event_type,
      'channel',NEW.channel,
      'title',NEW.title,
      'send_status',NEW.send_status,
      'scheduled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.scheduled_at),'1970-01-01 00:00:00'),
      'sent_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.sent_at),'1970-01-01 00:00:00'),
      'read_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.read_at),'1970-01-01 00:00:00'),
      'attempt_count',NEW.attempt_count,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00')),@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

CREATE TRIGGER audit_notifications_update AFTER UPDATE ON notifications
FOR EACH ROW
BEGIN
 DECLARE f JSON DEFAULT (JSON_ARRAY());
 DECLARE before_row JSON DEFAULT (JSON_OBJECT());
 DECLARE after_row JSON DEFAULT (JSON_OBJECT());
 IF NOT (CAST(OLD.id AS BINARY) <=> CAST(NEW.id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','id');
   SET before_row=JSON_SET(before_row,'$.id',OLD.id),after_row=JSON_SET(after_row,'$.id',NEW.id);
 END IF;
 IF NOT (CAST(OLD.meeting_id AS BINARY) <=> CAST(NEW.meeting_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','meeting_id');
   SET before_row=JSON_SET(before_row,'$.meeting_id',OLD.meeting_id),after_row=JSON_SET(after_row,'$.meeting_id',NEW.meeting_id);
 END IF;
 IF NOT (CAST(OLD.recipient_user_id AS BINARY) <=> CAST(NEW.recipient_user_id AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','recipient_user_id');
   SET before_row=JSON_SET(before_row,'$.recipient_user_id',OLD.recipient_user_id),after_row=JSON_SET(after_row,'$.recipient_user_id',NEW.recipient_user_id);
 END IF;
 IF NOT (CAST(OLD.event_key AS BINARY) <=> CAST(NEW.event_key AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','event_key');
   SET before_row=JSON_SET(before_row,'$.event_key',OLD.event_key),after_row=JSON_SET(after_row,'$.event_key',NEW.event_key);
 END IF;
 IF NOT (CAST(OLD.event_type AS BINARY) <=> CAST(NEW.event_type AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','event_type');
   SET before_row=JSON_SET(before_row,'$.event_type',OLD.event_type),after_row=JSON_SET(after_row,'$.event_type',NEW.event_type);
 END IF;
 IF NOT (CAST(OLD.channel AS BINARY) <=> CAST(NEW.channel AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','channel');
   SET before_row=JSON_SET(before_row,'$.channel',OLD.channel),after_row=JSON_SET(after_row,'$.channel',NEW.channel);
 END IF;
 IF NOT (CAST(OLD.title AS BINARY) <=> CAST(NEW.title AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','title');
   SET before_row=JSON_SET(before_row,'$.title',OLD.title),after_row=JSON_SET(after_row,'$.title',NEW.title);
 END IF;
 IF NOT (CAST(OLD.content AS BINARY) <=> CAST(NEW.content AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','content');
 END IF;
 IF NOT (CAST(OLD.send_status AS BINARY) <=> CAST(NEW.send_status AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','send_status');
   SET before_row=JSON_SET(before_row,'$.send_status',OLD.send_status),after_row=JSON_SET(after_row,'$.send_status',NEW.send_status);
 END IF;
 IF NOT (CAST(OLD.scheduled_at AS BINARY) <=> CAST(NEW.scheduled_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','scheduled_at');
   SET before_row=JSON_SET(before_row,'$.scheduled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.scheduled_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.scheduled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.scheduled_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.sent_at AS BINARY) <=> CAST(NEW.sent_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','sent_at');
   SET before_row=JSON_SET(before_row,'$.sent_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.sent_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.sent_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.sent_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.read_at AS BINARY) <=> CAST(NEW.read_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','read_at');
   SET before_row=JSON_SET(before_row,'$.read_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.read_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.read_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.read_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.attempt_count AS BINARY) <=> CAST(NEW.attempt_count AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','attempt_count');
   SET before_row=JSON_SET(before_row,'$.attempt_count',OLD.attempt_count),after_row=JSON_SET(after_row,'$.attempt_count',NEW.attempt_count);
 END IF;
 IF NOT (CAST(OLD.last_error AS BINARY) <=> CAST(NEW.last_error AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','last_error');
 END IF;
 IF NOT (CAST(OLD.created_at AS BINARY) <=> CAST(NEW.created_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','created_at');
   SET before_row=JSON_SET(before_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.created_at),'1970-01-01 00:00:00'));
 END IF;
 IF NOT (CAST(OLD.updated_at AS BINARY) <=> CAST(NEW.updated_at AS BINARY)) THEN
   SET f=JSON_ARRAY_APPEND(f,'$','updated_at');
   SET before_row=JSON_SET(before_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),after_row=JSON_SET(after_row,'$.updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(NEW.updated_at),'1970-01-01 00:00:00'));
 END IF;
 IF JSON_LENGTH(f)>0 THEN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('notification',NEW.id,NEW.meeting_id,'UPDATE',f,
   before_row,
   after_row,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
 END IF;
END$$

CREATE TRIGGER audit_notifications_delete AFTER DELETE ON notifications
FOR EACH ROW
BEGIN
 INSERT INTO audit_logs(entity_type,entity_id,meeting_id,action,changed_fields,old_data,new_data,changed_by,db_account,changed_at,reason)
 VALUES('notification',OLD.id,OLD.meeting_id,'DELETE',JSON_ARRAY('id','meeting_id','recipient_user_id','event_key','event_type','channel','title','content','send_status','scheduled_at','sent_at','read_at','attempt_count','last_error','created_at','updated_at'),
   JSON_OBJECT(
      'id',OLD.id,
      'meeting_id',OLD.meeting_id,
      'recipient_user_id',OLD.recipient_user_id,
      'event_key',OLD.event_key,
      'event_type',OLD.event_type,
      'channel',OLD.channel,
      'title',OLD.title,
      'send_status',OLD.send_status,
      'scheduled_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.scheduled_at),'1970-01-01 00:00:00'),
      'sent_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.sent_at),'1970-01-01 00:00:00'),
      'read_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.read_at),'1970-01-01 00:00:00'),
      'attempt_count',OLD.attempt_count,
      'created_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.created_at),'1970-01-01 00:00:00'),
      'updated_at',TIMESTAMPADD(SECOND,UNIX_TIMESTAMP(OLD.updated_at),'1970-01-01 00:00:00')),
   NULL,@audit_v4_actor,USER(),UTC_TIMESTAMP(6),@audit_v4_reason);
END$$

DELIMITER ;
SELECT DATABASE() AS ten_csdl, VERSION() AS phien_ban,
 (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE') AS so_bang,
 (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE()) AS so_cot,
 SUM(constraint_type='PRIMARY KEY') AS PK,SUM(constraint_type='FOREIGN KEY') AS FK,
 SUM(constraint_type='UNIQUE') AS UQ,SUM(constraint_type='CHECK') AS so_check,
 (SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema=DATABASE()) AS so_trigger
FROM information_schema.table_constraints WHERE constraint_schema=DATABASE();

-- Tự kiểm tra trên schema rỗng bằng kết nối mới, không dùng trong giao dịch khác.
DELIMITER $$
CREATE PROCEDURE demo_history()
SQL SECURITY INVOKER
BEGIN
 DECLARE e INT DEFAULT 0;
 DECLARE detail TEXT;
 DECLARE first_id BIGINT UNSIGNED;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION
 BEGIN
  SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
  ROLLBACK;
  RESIGNAL;
 END;
 IF EXISTS(SELECT 1 FROM departments) OR EXISTS(SELECT 1 FROM roles) OR EXISTS(SELECT 1 FROM rooms) OR EXISTS(SELECT 1 FROM equipment)
 OR EXISTS(SELECT 1 FROM audit_logs) OR EXISTS(SELECT 1 FROM meeting_history) THEN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Demo requires an empty schema';
 END IF;
 SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
 DROP TEMPORARY TABLE IF EXISTS qa_results;
 CREATE TEMPORARY TABLE qa_results(case_id VARCHAR(12),test_name VARCHAR(160),ok INT) ENGINE=MEMORY;
 START TRANSACTION;
    -- 01. departments
    INSERT INTO departments (id, department_code, name, description, status, created_at, updated_at) VALUES
    ('DEP001', 'CNTT', 'Phòng Công nghệ thông tin', 'Quản lý hệ thống công nghệ thông tin', 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('DEP002', 'NS', 'Phòng Nhân sự', 'Quản lý nhân sự', 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 02. roles
    INSERT INTO roles (id, role_code, name, description, can_create_meeting, can_manage_other_meetings, status, created_at, updated_at) VALUES
    ('ROLE001', 'ADMIN', 'Quản trị viên', 'Quản lý hệ thống và lịch họp', TRUE, TRUE, 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('ROLE002', 'EMPLOYEE', 'Nhân viên', 'Tạo và tham gia cuộc họp', TRUE, FALSE, 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 03. users
    INSERT INTO users (id, employee_code, full_name, email, password, phone, avatar_url, department_id, status, created_at, updated_at) VALUES
    ('USR001', 'NV001', 'Nguyễn Văn An', 'an@example.com', 'TEST_HASH_NOT_FOR_LOGIN_001', '0901111111', NULL, 'DEP001', 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('USR002', 'NV002', 'Trần Thị Bình', 'binh@example.com', 'TEST_HASH_NOT_FOR_LOGIN_002', '0902222222', NULL, 'DEP001', 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('USR003', 'NV003', 'Lê Văn Cường', 'cuong@example.com', 'TEST_HASH_NOT_FOR_LOGIN_003', '0903333333', NULL, 'DEP002', 'active', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 04. user_role
    INSERT INTO user_role (user_id, role_id, granted_at, granted_by) VALUES
    ('USR001', 'ROLE001', CURRENT_TIMESTAMP, NULL),
    ('USR002', 'ROLE002', CURRENT_TIMESTAMP, 'USR001'),
    ('USR003', 'ROLE002', CURRENT_TIMESTAMP, 'USR001');

    -- 05. meetings
    INSERT INTO meetings (id, title, description, organizer_id, meeting_type, start_time, end_time, timezone, meeting_link, is_private, status, created_at, updated_at) VALUES
    ('MTG001', 'Họp triển khai dự án', 'Thảo luận kế hoạch phát triển hệ thống', 'USR001', 'offline', '2027-03-10 09:00:00', '2027-03-10 10:00:00', 'Asia/Ho_Chi_Minh', NULL, FALSE, 'scheduled', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('MTG002', 'Họp đánh giá tiến độ', 'Đánh giá tiến độ công việc của nhóm', 'USR002', 'online', '2027-03-11 14:00:00', '2027-03-11 15:00:00', 'Asia/Ho_Chi_Minh', 'https://meet.example.com/meeting002', TRUE, 'scheduled', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 06. participants
    INSERT INTO participants (id, meeting_id, user_id, is_required, attendance_mode, response_status, invited_at, responded_at, created_at, updated_at) VALUES
    ('PAR001', 'MTG001', 'USR001', TRUE, 'offline', 'accepted', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('PAR002', 'MTG001', 'USR002', TRUE, 'offline', 'pending', CURRENT_TIMESTAMP, NULL, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('PAR003', 'MTG002', 'USR002', TRUE, 'online', 'accepted', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 07. rooms
    INSERT INTO rooms (id, room_code, room_name, location, capacity, requires_permission, status, description, qr_code, created_at, updated_at) VALUES
    ('ROM001', 'P101', 'Phòng họp số 1', 'Tầng 1 - Tòa A', 20, FALSE, 'active', 'Phòng họp thông thường', 'QR_ROOM_001', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('ROM002', 'P201', 'Phòng họp số 2', 'Tầng 2 - Tòa A', 50, TRUE, 'active', 'Phòng họp yêu cầu phân quyền', 'QR_ROOM_002', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 08. equipment
    INSERT INTO equipment (id, asset_code, equipment_name, equipment_type, fixed_room_id, status, description, created_at, updated_at) VALUES
    ('EQP001', 'TB001', 'Máy chiếu Epson', 'Máy chiếu', 'ROM001', 'active', 'Thiết bị cố định tại phòng P101', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('EQP002', 'TB002', 'Micro không dây số 1', 'Micro', NULL, 'active', 'Thiết bị di động', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('EQP003', 'TB003', 'Micro không dây số 2', 'Micro', NULL, 'active', 'Thiết bị di động', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 09. room_bookings
    INSERT INTO room_bookings (id, meeting_id, room_id, booked_by_user_id, booked_at, status, note, created_at, updated_at) VALUES
    ('RB001', 'MTG001', 'ROM001', 'USR001', CURRENT_TIMESTAMP, 'confirmed', 'Đặt phòng họp triển khai dự án', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 10. equipment_bookings
    INSERT INTO equipment_bookings (id, meeting_id, equipment_id, booked_by_user_id, booked_at, status, note, created_at, updated_at) VALUES
    ('EB001', 'MTG001', 'EQP002', 'USR001', CURRENT_TIMESTAMP, 'confirmed', 'Đặt micro phục vụ cuộc họp', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);

    -- 11. room_role
    INSERT INTO room_role (room_id, role_id, configured_at) VALUES
    ('ROM002', 'ROLE001', CURRENT_TIMESTAMP),
    ('ROM002', 'ROLE002', CURRENT_TIMESTAMP);

    -- 12. notifications
    INSERT INTO notifications (id, meeting_id, recipient_user_id, event_key, event_type, channel, title, content, send_status, scheduled_at, attempt_count, created_at, updated_at) VALUES
    ('NOT001', 'MTG001', 'USR002', 'INVITATION_MTG001_01', 'invitation', 'email', 'Lời mời tham dự cuộc họp', 'Bạn được mời tham dự cuộc họp triển khai dự án', 'pending', CURRENT_TIMESTAMP, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
    ('NOT002', 'MTG001', 'USR002', 'INVITATION_MTG001_01', 'invitation', 'push', 'Lời mời tham dự cuộc họp', 'Bạn được mời tham dự cuộc họp triển khai dự án', 'pending', CURRENT_TIMESTAMP, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);


 SAVEPOINT base;
 SET @audit_v4_actor='USR001',@audit_v4_reason='QA';
 INSERT INTO qa_results VALUES('I01','INSERT departments',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='department'));
 INSERT INTO qa_results VALUES('I02','INSERT roles',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='role'));
 INSERT INTO qa_results VALUES('I03','INSERT users',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='INSERT' AND entity_type='user'));
 INSERT INTO qa_results VALUES('I04','INSERT user_role',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='INSERT' AND entity_type='user_role'));
 INSERT INTO qa_results VALUES('I05','INSERT meetings',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='meeting'));
 INSERT INTO qa_results VALUES('I06','INSERT participants',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='INSERT' AND entity_type='participant'));
 INSERT INTO qa_results VALUES('I07','INSERT rooms',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='room'));
 INSERT INTO qa_results VALUES('I08','INSERT equipment',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='INSERT' AND entity_type='equipment'));
 INSERT INTO qa_results VALUES('I09','INSERT room_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='INSERT' AND entity_type='room_booking'));
 INSERT INTO qa_results VALUES('I10','INSERT equipment_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='INSERT' AND entity_type='equipment_booking'));
 INSERT INTO qa_results VALUES('I11','INSERT room_role',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='room_role'));
 INSERT INTO qa_results VALUES('I12','INSERT notifications',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='INSERT' AND entity_type='notification'));
 UPDATE departments SET name='QA' WHERE id='DEP001';
 UPDATE roles SET name='QA' WHERE id='ROLE001';
 UPDATE users SET full_name='QA' WHERE id='USR002';
 UPDATE user_role SET granted_at=granted_at+INTERVAL 1 SECOND WHERE user_id='USR002';
 UPDATE room_role SET configured_at=configured_at+INTERVAL 1 SECOND WHERE role_id='ROLE001';
 UPDATE meetings SET title='QA' WHERE id='MTG001';
 UPDATE participants SET response_status='accepted' WHERE id='PAR002';
 UPDATE rooms SET capacity=21 WHERE id='ROM001';
 UPDATE equipment SET equipment_name='Mic 2' WHERE id='EQP002';
 UPDATE room_bookings SET room_id='ROM002' WHERE id='RB001';
 UPDATE equipment_bookings SET equipment_id='EQP003' WHERE id='EB001';
 UPDATE notifications SET title='QA' WHERE id='NOT001';
 INSERT INTO qa_results VALUES('U01','UPDATE departments',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='department'));
 INSERT INTO qa_results VALUES('U02','UPDATE roles',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='role'));
 INSERT INTO qa_results VALUES('U03','UPDATE users',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='user'));
 INSERT INTO qa_results VALUES('U04','UPDATE user_role',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='user_role'));
 INSERT INTO qa_results VALUES('U05','UPDATE meetings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='meeting'));
 INSERT INTO qa_results VALUES('U06','UPDATE participants',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='participant'));
 INSERT INTO qa_results VALUES('U07','UPDATE rooms',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='room'));
 INSERT INTO qa_results VALUES('U08','UPDATE equipment',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='equipment'));
 INSERT INTO qa_results VALUES('U09','UPDATE room_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='room_booking'));
 INSERT INTO qa_results VALUES('U10','UPDATE equipment_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='equipment_booking'));
 INSERT INTO qa_results VALUES('U11','UPDATE room_role',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='room_role'));
 INSERT INTO qa_results VALUES('U12','UPDATE notifications',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='notification'));
 INSERT INTO qa_results VALUES('H01','Giá trị trước và sau khi đổi phòng',(SELECT COUNT(*)=1 FROM audit_logs WHERE entity_type='room_booking' AND action='UPDATE' AND old_data->>'$.room_id'='ROM001' AND new_data->>'$.room_id'='ROM002' AND changed_by='USR001'));
 INSERT INTO qa_results VALUES('H02','Đúng định danh khóa ghép',(SELECT COUNT(*)=2 FROM audit_logs WHERE action='UPDATE' AND entity_type IN ('room_role','user_role') AND JSON_LENGTH(entity_id)=2));
 ROLLBACK TO base;
 SET @audit_v4_actor=NULL;
 DELETE FROM notifications WHERE meeting_id='MTG001';
 DELETE FROM participants WHERE meeting_id IN ('MTG001','MTG002');
 DELETE FROM room_bookings WHERE id='RB001';
 DELETE FROM equipment_bookings WHERE id='EB001';
 DELETE FROM meetings WHERE id IN ('MTG001','MTG002');
 DELETE FROM equipment WHERE id IN ('EQP001','EQP002','EQP003');
 DELETE FROM room_role WHERE room_id='ROM002';
 DELETE FROM rooms WHERE id IN ('ROM001','ROM002');
 DELETE FROM user_role WHERE user_id IN ('USR001','USR002','USR003');
 DELETE FROM users WHERE id IN ('USR001','USR002','USR003');
 DELETE FROM roles WHERE id IN ('ROLE001','ROLE002');
 DELETE FROM departments WHERE id IN ('DEP001','DEP002');
 INSERT INTO qa_results VALUES('D01','DELETE departments',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='department'));
 INSERT INTO qa_results VALUES('D02','DELETE roles',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='role'));
 INSERT INTO qa_results VALUES('D03','DELETE users',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='DELETE' AND entity_type='user'));
 INSERT INTO qa_results VALUES('D04','DELETE user_role',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='DELETE' AND entity_type='user_role'));
 INSERT INTO qa_results VALUES('D05','DELETE meetings',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='meeting'));
 INSERT INTO qa_results VALUES('D06','DELETE participants',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='DELETE' AND entity_type='participant'));
 INSERT INTO qa_results VALUES('D07','DELETE rooms',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='room'));
 INSERT INTO qa_results VALUES('D08','DELETE equipment',(SELECT COUNT(*)=3 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=3 FROM audit_logs WHERE action='DELETE' AND entity_type='equipment'));
 INSERT INTO qa_results VALUES('D09','DELETE room_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='DELETE' AND entity_type='room_booking'));
 INSERT INTO qa_results VALUES('D10','DELETE equipment_bookings',(SELECT COUNT(*)=1 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=1 FROM audit_logs WHERE action='DELETE' AND entity_type='equipment_booking'));
 INSERT INTO qa_results VALUES('D11','DELETE room_role',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='room_role'));
 INSERT INTO qa_results VALUES('D12','DELETE notifications',(SELECT COUNT(*)=2 AND MIN(JSON_LENGTH(changed_fields))>0 AND COUNT(db_account)=2 FROM audit_logs WHERE action='DELETE' AND entity_type='notification'));

 ROLLBACK TO base;
 SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
 UPDATE meetings SET title='Trial' WHERE id='MTG001';
 UPDATE meetings SET title='TRIAL' WHERE id='MTG001';
 UPDATE meetings SET title='TRIAL' WHERE id='MTG001';
 INSERT INTO qa_results VALUES('H03','Không có actor vẫn ghi tài khoản MySQL, phân biệt hoa thường, bỏ qua sửa rỗng',(SELECT COUNT(*)=2 AND COUNT(changed_by)=0 AND MAX(CAST(old_data->>'$.title' AS BINARY)='Trial' AND CAST(new_data->>'$.title' AS BINARY)='TRIAL')=1 FROM audit_logs WHERE action='UPDATE' AND entity_type='meeting'));

 UPDATE users SET password='SECRET_TEST',email='test42@example.org' WHERE id='USR002';
 INSERT INTO qa_results VALUES('H04','Chỉ lưu tên trường đối với email và mật khẩu',(SELECT COUNT(*)=1 AND MAX(JSON_CONTAINS(changed_fields,JSON_QUOTE('password')))=1 AND MAX(JSON_CONTAINS_PATH(old_data,'one','$.password','$.email'))=0 AND MAX(JSON_CONTAINS_PATH(new_data,'one','$.password','$.email'))=0 FROM audit_logs WHERE entity_type='user' AND action='UPDATE'));

 ROLLBACK TO base;
 CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','A');
 UPDATE meetings SET cancel_reason='B' WHERE id='MTG001';
 INSERT INTO qa_results VALUES('H05','Đổi lý do A sang B không mất giá trị cũ',(SELECT COUNT(*)=1 FROM audit_logs WHERE entity_type='meeting' AND action='UPDATE' AND old_data->>'$.cancel_reason'='A' AND new_data->>'$.cancel_reason'='B'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE meetings SET status='scheduled' WHERE id='MTG001';
 END;
 INSERT INTO qa_results VALUES('H06','Chặn khôi phục thiếu người thực hiện',(e=1644 AND detail LIKE 'MH_ACTOR -%'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  CALL change_meeting_status('MTG001','cancelled','completed','USR001','QA');
 END;
 INSERT INTO qa_results VALUES('H07','Chặn chuyển thẳng từ hủy sang hoàn thành',(e=1644 AND detail LIKE 'MH_STATE -%'));
 INSERT INTO qa_results VALUES('H08','Lượt đặt vẫn bị hủy sau yêu cầu lỗi',(SELECT COUNT(*)=1 FROM room_bookings r JOIN equipment_bookings b ON r.meeting_id=b.meeting_id WHERE r.meeting_id='MTG001' AND r.status='cancelled' AND b.status='cancelled'));
 CALL change_meeting_status('MTG001','cancelled','scheduled','USR002','Restore');
 INSERT INTO qa_results VALUES('H09','Khôi phục tự xóa 3 trường thông tin hủy',(SELECT status='scheduled' AND cancelled_by IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL FROM meetings WHERE id='MTG001'));
 CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','C');
 INSERT INTO qa_results VALUES('H10','Đủ 3 lần thay đổi trạng thái',(SELECT COUNT(*)=3 AND GROUP_CONCAT(reason ORDER BY id)='A,Restore,C' FROM meeting_history WHERE meeting_id='MTG001'));
 INSERT INTO qa_results VALUES('H11','Không ghi trùng chuyển trạng thái vào audit_logs',(SELECT COUNT(*)=1 FROM audit_logs WHERE entity_type='meeting' AND action='UPDATE'));
 INSERT INTO qa_results VALUES('H12','Ghi cả 6 thay đổi phòng, thiết bị tự động',(SELECT COUNT(*)=6 AND SUM(changed_by='USR002')=2 FROM audit_logs WHERE entity_type IN ('room_booking','equipment_booking') AND action='UPDATE'));
 SELECT MIN(id) INTO first_id FROM audit_logs;

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE audit_logs SET reason='x' WHERE id=first_id;
 END;
 INSERT INTO qa_results VALUES('H13','Chặn sửa audit_logs',(e=1644 AND detail LIKE 'AUDIT_IMMUTABLE -%'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  DELETE FROM audit_logs WHERE id=first_id;
 END;
 INSERT INTO qa_results VALUES('H14','Chặn xóa audit_logs',(e=1644 AND detail LIKE 'AUDIT_IMMUTABLE -%'));
 SELECT MIN(id) INTO first_id FROM meeting_history;

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE meeting_history SET reason='x' WHERE id=first_id;
 END;
 INSERT INTO qa_results VALUES('H15','Chặn sửa meeting_history',(e=1644 AND detail LIKE 'MH_IMMUTABLE -%'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  DELETE FROM meeting_history WHERE id=first_id;
 END;
 INSERT INTO qa_results VALUES('H16','Chặn xóa meeting_history',(e=1644 AND detail LIKE 'MH_IMMUTABLE -%'));
 SET @audit_v4_actor='MISSING';

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE rooms SET capacity=99 WHERE id='ROM001';
 END;
 INSERT INTO qa_results VALUES('H17','Từ chối người thực hiện không tồn tại',(e=1644 AND detail LIKE 'AUDIT_ACTOR -%'));
 INSERT INTO qa_results VALUES('H18','Lỗi ghi log hoàn tác cả thao tác gốc',(SELECT capacity=20 FROM rooms WHERE id='ROM001'));

 SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
 SELECT meeting_id,old_status,new_status,changed_by,reason FROM meeting_history ORDER BY id;
 SELECT entity_type,entity_id,action,old_data,new_data,db_account FROM audit_logs WHERE entity_type='meeting' AND action='UPDATE';

 -- Kiểm thử V4.3. Dữ liệu mẫu trong cùng giao dịch, không sử dụng trên bảng có dữ liệu thật.
 ROLLBACK TO base;
 SET @audit_v4_actor='USR001',@audit_v4_reason='QA V4.3';
 CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','A');
 UPDATE room_bookings SET cancel_reason='Lý do đã sửa' WHERE id='RB001';
 UPDATE equipment_bookings SET cancel_reason='Lý do đã sửa' WHERE id='EB001';
 CALL change_meeting_status('MTG001','cancelled','scheduled','USR002','Restore');
 INSERT INTO qa_results VALUES('F01','Sửa lý do vẫn khôi phục đúng phòng',(SELECT status='confirmed' AND auto_cancelled=0 FROM room_bookings WHERE id='RB001'));
 INSERT INTO qa_results VALUES('F02','Sửa lý do vẫn khôi phục đúng thiết bị',(SELECT status='confirmed' AND auto_cancelled=0 FROM equipment_bookings WHERE id='EB001'));
 INSERT INTO qa_results VALUES('F03','Truy vết cờ tự hủy cho cả hai loại tài nguyên',(SELECT COUNT(*)=4 FROM audit_logs WHERE action='UPDATE' AND JSON_CONTAINS(changed_fields,JSON_QUOTE('auto_cancelled'))));
 ROLLBACK TO base;
 UPDATE room_bookings SET status='cancelled',cancelled_at=NOW(),cancel_reason='[AUTO-CANCEL:RB001]' WHERE id='RB001';
 UPDATE equipment_bookings SET status='cancelled',cancelled_at=NOW(),cancel_reason='[AUTO-CANCEL:EB001]' WHERE id='EB001';
 UPDATE meetings SET status='cancelled',cancelled_by='USR001',cancelled_at='2027-02-01 17:15:06',cancel_reason='Lần 1' WHERE id='MTG001';
 CALL change_meeting_status('MTG001','cancelled','scheduled','USR002','Restore');
 INSERT INTO qa_results VALUES('F04','Không khôi phục phòng hủy riêng',(SELECT status='cancelled' AND auto_cancelled=0 FROM room_bookings WHERE id='RB001'));
 INSERT INTO qa_results VALUES('F05','Không khôi phục thiết bị hủy riêng',(SELECT status='cancelled' AND auto_cancelled=0 FROM equipment_bookings WHERE id='EB001'));
 UPDATE meetings SET status='cancelled',cancelled_by='USR001',cancelled_at='2027-02-03 09:08:07',cancel_reason='Lần 2' WHERE id='MTG001';
 SELECT meeting_id,old_status,new_status,changed_by,changed_at,cancelled_at,reason FROM meeting_history ORDER BY id;
 INSERT INTO qa_results VALUES('F06','Hai lần hủy giữ hai mốc gốc độc lập',(SELECT COUNT(*)=2 AND MIN(cancelled_at)='2027-02-01 17:15:06' AND MAX(cancelled_at)='2027-02-03 09:08:07' FROM meeting_history WHERE new_status='cancelled'));
 INSERT INTO qa_results VALUES('F07','Khôi phục giữ mốc hủy trước đó',(SELECT cancelled_at='2027-02-01 17:15:06' FROM meeting_history WHERE new_status='scheduled'));
 ROLLBACK TO base;
 UPDATE roles SET can_manage_users=1 WHERE id='ROLE001';
 UPDATE users SET status='inactive' WHERE id='USR003';
 SET @audit_v4_actor='USR003';

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE users SET status='active' WHERE id='USR003';
 END;
 INSERT INTO qa_results VALUES('F08','Chặn tự kích hoạt',(e=1644 AND detail LIKE 'USER_INACTIVE -%'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE users SET full_name='X' WHERE id='USR003';
 END;
 INSERT INTO qa_results VALUES('F09','Tài khoản ngừng hoạt động không tự sửa hồ sơ',(e=1644 AND detail LIKE 'USER_INACTIVE -%'));
 SET @audit_v4_actor='USR002';

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE users SET status='active' WHERE id='USR003';
 END;
 INSERT INTO qa_results VALUES('F10','Chặn đổi trạng thái khi thiếu quyền',(e=1644 AND detail LIKE 'USER_ADMIN -%'));
 SET @audit_v4_actor=NULL;

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE users SET status='active' WHERE id='USR003';
 END;
 INSERT INTO qa_results VALUES('F11','Chặn đổi trạng thái khi thiếu người thực hiện',(e=1644 AND detail LIKE 'USER_ADMIN -%'));
 SET @audit_v4_actor='USR001';
 INSERT INTO qa_results VALUES('F12','Lệnh lỗi không ghi trạng thái hay nhật ký sai',(SELECT status='inactive' FROM users WHERE id='USR003') AND (SELECT COUNT(*)=1 FROM audit_logs WHERE entity_type='user' AND action='UPDATE'));
 UPDATE users SET status='active' WHERE id='USR003';
 INSERT INTO qa_results VALUES('F13','Quản trị viên kích hoạt và lưu người thực hiện',(SELECT COUNT(*)=1 FROM audit_logs WHERE entity_type='user' AND action='UPDATE' AND new_data->>'$.status'='active' AND changed_by='USR001'));

 SET e=0,detail=NULL;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO,detail=MESSAGE_TEXT;
  UPDATE room_bookings SET status='cancelled',cancelled_at=NOW(),auto_cancelled=1 WHERE id='RB001';
 END;
 INSERT INTO qa_results VALUES('F14','Chặn tự gắn cờ tự hủy',(e=1644 AND detail LIKE 'AUTO_FLAG -%'));

 SET e=0;
 BEGIN
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 e=MYSQL_ERRNO;
  UPDATE meetings SET status='SCHEDULED' WHERE id='MTG001';
 END;
 INSERT INTO qa_results VALUES('F15','Chặn trạng thái cuộc họp sai chữ hoa',e=3819);

 ROLLBACK;
 SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
 SELECT case_id,test_name,IF(ok=1,'PASS','FAIL') AS result FROM qa_results ORDER BY case_id;
 SELECT COUNT(*) AS total,SUM(IF(ok=1,1,0)) AS passed,SUM(IF(ok=1,0,1)) AS failed,
 (SELECT COUNT(*) FROM meetings) AS meetings_left,(SELECT COUNT(*) FROM meeting_history) AS history_left,
 (SELECT COUNT(*) FROM audit_logs) AS logs_left FROM qa_results;
END$$
CREATE PROCEDURE n2_verify_once()
BEGIN
 IF @copy_from_v42=0 THEN CALL demo_history(); END IF;
END$$
DELIMITER ;
CALL n2_verify_once();
DROP PROCEDURE n2_verify_once;
SET SESSION time_zone=@n2_previous_timezone;
-- Khi còn trống, chạy lại: CALL meeting_management_v4_3.demo_history();
-- Tra cứu: SELECT * FROM audit_logs WHERE meeting_id='MTG001' ORDER BY id;
--          SELECT * FROM meeting_history WHERE meeting_id='MTG001' ORDER BY id;
