-- NHÓM 2 | MEETING MANAGEMENT V4.1 | MySQL 8.4 | Cài mới và tự kiểm tra
-- Nâng cấp từ V4: giữ nguyên 13 bảng + 14 trigger + change_meeting_status của V4,
-- bổ sung bảng thứ 14 (audit_logs), 4 trigger chặn sửa/xóa lịch sử (append-only),
-- trigger tự ghi JSON diff khi sửa chi tiết cuộc họp (trg_meetings_audit_v4),
-- thủ tục record_audit_log và bộ kiểm thử mở rộng TC172–TC178.
-- Mở trong Workbench bằng kết nối mới, bật dừng khi có lỗi và chạy cả tệp MỘT LẦN.
-- Nếu đã có meeting_management_v4_1 thì dừng, không chạy chồng. Không thay thế V3/V4.
-- Kết quả mong đợi: 14 bảng, 140 cột, 14 PK, 24 FK, 12 UNIQUE, 79 CHECK, 19 trigger.
-- Dữ liệu thử tự rollback, không xóa cấu trúc.
-- Chạy thử lại khi schema trống bằng kết nối mới: CALL meeting_management_v4_1.demo_history();

SET @n2_previous_timezone=@@SESSION.time_zone;
CREATE DATABASE meeting_management_v4_1 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE meeting_management_v4_1;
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
    CONSTRAINT chk_users_status CHECK ( status IN ('active', 'inactive', 'locked') ),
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
        CHECK ( status IN ( 'scheduled', 'in_progress', 'completed', 'cancelled' ) ),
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
    IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
        UPDATE room_bookings SET status = 'cancelled', cancelled_at = CURRENT_TIMESTAMP,
               cancel_reason = CONCAT('[AUTO-CANCEL:',id,']')
        WHERE meeting_id = NEW.id AND status = 'confirmed';
        UPDATE equipment_bookings SET status = 'cancelled', cancelled_at = CURRENT_TIMESTAMP,
               cancel_reason = CONCAT('[AUTO-CANCEL:',id,']')
        WHERE meeting_id = NEW.id AND status = 'confirmed';
    ELSEIF OLD.status = 'cancelled' AND NEW.status <> 'cancelled' THEN
        UPDATE room_bookings SET status = 'confirmed', cancelled_at = NULL, cancel_reason = NULL
        WHERE meeting_id = NEW.id AND status = 'cancelled'
          AND cancel_reason = CONCAT('[AUTO-CANCEL:',id,']');
        UPDATE equipment_bookings SET status = 'confirmed', cancelled_at = NULL, cancel_reason = NULL
        WHERE meeting_id = NEW.id AND status = 'cancelled'
          AND cancel_reason = CONCAT('[AUTO-CANCEL:',id,']');
    END IF;
END$$

DELIMITER ;

-- 16. Lich su trang thai cuoc hop (V4) + Khoa bat bien (V4.1)
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE TABLE meeting_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    meeting_id VARCHAR(25) NOT NULL,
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

-- 17. Nhat ky thay doi chi tiet toan cuoc hop (V4.1)
CREATE TABLE audit_logs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    entity_type VARCHAR(30) NOT NULL,
    entity_id VARCHAR(25) NOT NULL,
    meeting_id VARCHAR(25) NULL,
    action VARCHAR(30) NOT NULL,
    changed_fields JSON NOT NULL,
    changed_by VARCHAR(25) NOT NULL,
    changed_at DATETIME(6) NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
    reason TEXT NULL,
    KEY idx_audit_meeting_timeline (meeting_id, changed_at, id),
    KEY idx_audit_entity (entity_type, entity_id, changed_at, id),
    CONSTRAINT fk_audit_meeting FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_audit_actor FOREIGN KEY (changed_by) REFERENCES users(id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_audit_entity_type CHECK (entity_type IN ('meeting', 'room_booking', 'equipment_booking', 'participant')),
    CONSTRAINT chk_audit_entity_id_not_blank CHECK (CHAR_LENGTH(TRIM(entity_id)) > 0),
    CONSTRAINT chk_audit_action CHECK (action IN ('created', 'updated', 'cancelled', 'restored')),
    CONSTRAINT chk_audit_changed_fields_object CHECK (JSON_TYPE(changed_fields) = 'OBJECT' AND JSON_LENGTH(changed_fields) > 0),
    CONSTRAINT chk_audit_meeting_entity_match CHECK (
        (entity_type = 'meeting' AND meeting_id = entity_id)
        OR (entity_type IN ('room_booking', 'equipment_booking', 'participant') AND meeting_id IS NOT NULL)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

DELIMITER $$

-- Ghi lich su chuyen trang thai (V4)
CREATE TRIGGER trg_meetings_history_v4 AFTER UPDATE ON meetings
FOR EACH ROW FOLLOWS trg_meetings_after_update
BEGIN
    IF OLD.status <> NEW.status THEN
        IF NEW.status <> 'cancelled' AND (@mh_v4_actor IS NULL OR @mh_v4_id IS NULL OR @mh_v4_id <> NEW.id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Use change_meeting_status with actor';
        END IF;
        INSERT INTO meeting_history(meeting_id,old_status,new_status,changed_by,changed_at,reason)
        VALUES(NEW.id,OLD.status,NEW.status,
            IF(NEW.status='cancelled',NEW.cancelled_by,@mh_v4_actor),
            UTC_TIMESTAMP(6),IF(NEW.status='cancelled',NEW.cancel_reason,@mh_v4_reason));
    END IF;
END$$

-- Tu dong ghi JSON diff khi sua chi tiet cuoc hop (V4.1)
-- Ung dung chi can SET @audit_v4_actor = '<user_id>', @audit_v4_reason = '...' trong cung transaction truoc UPDATE meetings.
CREATE TRIGGER trg_meetings_audit_v4 AFTER UPDATE ON meetings
FOR EACH ROW FOLLOWS trg_meetings_history_v4
BEGIN
    DECLARE v_diff JSON DEFAULT JSON_OBJECT();

    IF @audit_v4_actor IS NOT NULL THEN
        IF NOT (OLD.title <=> NEW.title) THEN
            SET v_diff = JSON_SET(v_diff, '$.title', JSON_OBJECT('old', OLD.title, 'new', NEW.title));
        END IF;
        IF NOT (OLD.description <=> NEW.description) THEN
            SET v_diff = JSON_SET(v_diff, '$.description', JSON_OBJECT('old', OLD.description, 'new', NEW.description));
        END IF;
        IF NOT (OLD.organizer_id <=> NEW.organizer_id) THEN
            SET v_diff = JSON_SET(v_diff, '$.organizer_id', JSON_OBJECT('old', OLD.organizer_id, 'new', NEW.organizer_id));
        END IF;
        IF NOT (OLD.meeting_type <=> NEW.meeting_type) THEN
            SET v_diff = JSON_SET(v_diff, '$.meeting_type', JSON_OBJECT('old', OLD.meeting_type, 'new', NEW.meeting_type));
        END IF;
        IF NOT (OLD.start_time <=> NEW.start_time) THEN
            SET v_diff = JSON_SET(v_diff, '$.start_time', JSON_OBJECT('old', DATE_FORMAT(OLD.start_time, '%Y-%m-%d %H:%i:%s'), 'new', DATE_FORMAT(NEW.start_time, '%Y-%m-%d %H:%i:%s')));
        END IF;
        IF NOT (OLD.end_time <=> NEW.end_time) THEN
            SET v_diff = JSON_SET(v_diff, '$.end_time', JSON_OBJECT('old', DATE_FORMAT(OLD.end_time, '%Y-%m-%d %H:%i:%s'), 'new', DATE_FORMAT(NEW.end_time, '%Y-%m-%d %H:%i:%s')));
        END IF;
        IF NOT (OLD.timezone <=> NEW.timezone) THEN
            SET v_diff = JSON_SET(v_diff, '$.timezone', JSON_OBJECT('old', OLD.timezone, 'new', NEW.timezone));
        END IF;
        IF NOT (OLD.meeting_link <=> NEW.meeting_link) THEN
            SET v_diff = JSON_SET(v_diff, '$.meeting_link', JSON_OBJECT('old', OLD.meeting_link, 'new', NEW.meeting_link));
        END IF;
        IF NOT (OLD.is_private <=> NEW.is_private) THEN
            SET v_diff = JSON_SET(v_diff, '$.is_private', JSON_OBJECT('old', OLD.is_private, 'new', NEW.is_private));
        END IF;
        IF NOT (OLD.recurrence_type <=> NEW.recurrence_type) THEN
            SET v_diff = JSON_SET(v_diff, '$.recurrence_type', JSON_OBJECT('old', OLD.recurrence_type, 'new', NEW.recurrence_type));
        END IF;
        IF NOT (OLD.recurrence_end_date <=> NEW.recurrence_end_date) THEN
            SET v_diff = JSON_SET(v_diff, '$.recurrence_end_date', JSON_OBJECT('old', OLD.recurrence_end_date, 'new', NEW.recurrence_end_date));
        END IF;
        IF NOT (OLD.recurrence_count <=> NEW.recurrence_count) THEN
            SET v_diff = JSON_SET(v_diff, '$.recurrence_count', JSON_OBJECT('old', OLD.recurrence_count, 'new', NEW.recurrence_count));
        END IF;

        IF JSON_LENGTH(v_diff) > 0 THEN
            IF NOT EXISTS(SELECT 1 FROM users WHERE id = @audit_v4_actor AND status = 'active' FOR SHARE) THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDIT_ACTOR - Người thực hiện không tồn tại hoặc không hoạt động.';
            END IF;
            INSERT INTO audit_logs(entity_type, entity_id, meeting_id, action, changed_fields, changed_by, changed_at, reason)
            VALUES('meeting', NEW.id, NEW.id, 'updated', v_diff, @audit_v4_actor, UTC_TIMESTAMP(6), @audit_v4_reason);
        END IF;
    END IF;
END$$

-- Khoa bat bien (Append-Only): chan sua/xoa ban ghi lich su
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

-- Thu tuc chuyen trang thai cuoc hop (V4)
CREATE PROCEDURE change_meeting_status(
    IN p_id VARCHAR(25), IN p_from VARCHAR(20), IN p_to VARCHAR(20),
    IN p_actor VARCHAR(25), IN p_reason TEXT)
SQL SECURITY INVOKER
BEGIN
    DECLARE n INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @mh_v4_actor=NULL,@mh_v4_id=NULL,@mh_v4_reason=NULL;
        RESIGNAL;
    END;
    IF p_from IS NULL OR p_to IS NULL OR p_from=p_to OR CAST(p_to AS BINARY) NOT IN ('scheduled','cancelled','in_progress','completed') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_STATE - Invalid or unchanged status';
    END IF;
    IF NOT EXISTS(SELECT 1 FROM users WHERE id=p_actor AND status='active') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_ACTOR - Missing or inactive user';
    END IF;
    SET @mh_v4_actor=p_actor,@mh_v4_id=p_id,@mh_v4_reason=p_reason;
    UPDATE meetings SET status=p_to,
        cancelled_by=IF(p_to='cancelled',p_actor,NULL),
        cancelled_at=IF(p_to='cancelled',UTC_TIMESTAMP(),NULL),
        cancel_reason=IF(p_to='cancelled',p_reason,NULL)
    WHERE id=p_id AND status=p_from;
    SET n=ROW_COUNT();
    SET @mh_v4_actor=NULL,@mh_v4_id=NULL,@mh_v4_reason=NULL;
    IF n<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MH_CONFLICT - Meeting missing or status already changed';
    END IF;
END$$

-- Thu tuc ghi audit_logs cho Laravel / tai nguyen / nguoi tham du (V4.1)
-- Khong COMMIT trong thu tuc; ung dung goi trong cung DB::transaction().
CREATE PROCEDURE record_audit_log(
    IN p_entity_type VARCHAR(30),
    IN p_entity_id VARCHAR(25),
    IN p_meeting_id VARCHAR(25),
    IN p_action VARCHAR(30),
    IN p_changed_fields JSON,
    IN p_actor VARCHAR(25),
    IN p_reason TEXT)
SQL SECURITY INVOKER
BEGIN
    IF NOT EXISTS(SELECT 1 FROM users WHERE id = p_actor AND status = 'active') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDIT_ACTOR - Người thực hiện không tồn tại hoặc không hoạt động.';
    END IF;
    INSERT INTO audit_logs(entity_type, entity_id, meeting_id, action, changed_fields, changed_by, changed_at, reason)
    VALUES(p_entity_type, p_entity_id, p_meeting_id, p_action, p_changed_fields, p_actor, UTC_TIMESTAMP(6), p_reason);
END$$

DELIMITER ;

-- Doi chieu cau truc bang metadata cua schema dang chon
SELECT DATABASE() AS ten_csdl, VERSION() AS mysql_version,
    (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE') AS so_bang,
    (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE()) AS so_cot,
    SUM(constraint_type='PRIMARY KEY') AS so_pk,
    SUM(constraint_type='FOREIGN KEY') AS so_fk,
    SUM(constraint_type='UNIQUE') AS so_unique,
    SUM(constraint_type='CHECK' AND enforced='YES') AS so_check,
    (SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema=DATABASE()) AS so_trigger
FROM information_schema.table_constraints WHERE constraint_schema=DATABASE();

-- 18. Bo tu kiem thu V4 + V4.1 (TC160–TC178), tu dong ROLLBACK
USE meeting_management_v4_1;
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
DELIMITER $$
CREATE PROCEDURE demo_history()
SQL SECURITY INVOKER
BEGIN
    DECLARE eno INT DEFAULT 0;
    DECLARE emsg TEXT;
    DECLARE v_hist_id BIGINT UNSIGNED;
    DECLARE v_audit_id BIGINT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @mh_v4_actor=NULL,@mh_v4_id=NULL,@mh_v4_reason=NULL;
        SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
        ROLLBACK;
        RESIGNAL;
    END;
    IF EXISTS(SELECT 1 FROM departments) OR EXISTS(SELECT 1 FROM roles) OR EXISTS(SELECT 1 FROM rooms)
    OR EXISTS(SELECT 1 FROM equipment) OR EXISTS(SELECT 1 FROM meetings) OR EXISTS(SELECT 1 FROM users) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Demo requires an empty V4.1 schema';
    END IF;
    SET @mh_v4_actor=NULL,@mh_v4_id=NULL,@mh_v4_reason=NULL;
    SET @audit_v4_actor=NULL,@audit_v4_reason=NULL;
    DROP TEMPORARY TABLE IF EXISTS demo_results;
    CREATE TEMPORARY TABLE demo_results (ma VARCHAR(20), tinh_huong VARCHAR(130), ket_qua VARCHAR(8), thuc_te VARCHAR(255)) ENGINE=MEMORY;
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

    SAVEPOINT initial_state;

    -- TC160-TC163: Huy lan 1 -> Khoi phuc -> Huy lan 2 (khong ghi de)
    CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','Bận công việc');
    INSERT INTO demo_results SELECT 'TC160','Hủy lần đầu',IF(COUNT(*)=1 AND MAX(reason)='Bận công việc' AND MAX(changed_by)='USR001','PASS','FAIL'),MAX(reason) FROM meeting_history WHERE meeting_id='MTG001';

    CALL change_meeting_status('MTG001','cancelled','scheduled','USR002','Đã sắp xếp lại');
    INSERT INTO demo_results SELECT 'TC161','Khôi phục, xóa thông tin hủy hiện tại và trả lại tài nguyên',
        IF(m.status='scheduled' AND m.cancelled_by IS NULL AND m.cancelled_at IS NULL AND m.cancel_reason IS NULL AND r.status='confirmed' AND e.status='confirmed'
        AND (SELECT COUNT(*) FROM meeting_history WHERE meeting_id=m.id AND new_status='scheduled' AND changed_by='USR002' AND old_status='cancelled')=1,'PASS','FAIL'),
        CONCAT_WS('/',m.status,r.status,e.status)
    FROM meetings m JOIN room_bookings r ON r.meeting_id=m.id JOIN equipment_bookings e ON e.meeting_id=m.id WHERE m.id='MTG001';

    CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','Thay đổi kế hoạch');
    SELECT id,meeting_id,old_status,new_status,changed_by,changed_at AS thoi_diem_utc,reason FROM meeting_history WHERE meeting_id='MTG001' ORDER BY id;

    INSERT INTO demo_results SELECT 'TC162','Hủy lần hai, giữ cả ba sự kiện',
        IF(COUNT(*)=3 AND GROUP_CONCAT(reason ORDER BY id SEPARATOR '|')='Bận công việc|Đã sắp xếp lại|Thay đổi kế hoạch'
        AND (SELECT COUNT(*) FROM meetings WHERE id='MTG001' AND cancel_reason='Thay đổi kế hoạch')=1,'PASS','FAIL'),
        CONCAT(COUNT(*),' dòng') FROM meeting_history WHERE meeting_id='MTG001';

    INSERT INTO demo_results SELECT 'TC163','Người thao tác, thời điểm và thứ tự chuyển trạng thái',
        IF(GROUP_CONCAT(changed_by ORDER BY id)='USR001,USR002,USR001' AND COUNT(changed_at)=3 AND
        GROUP_CONCAT(CONCAT(old_status,'>',new_status) ORDER BY id)='scheduled>cancelled,cancelled>scheduled,scheduled>cancelled','PASS','FAIL'),
        GROUP_CONCAT(changed_by ORDER BY id) FROM meeting_history WHERE meeting_id='MTG001';

    -- TC172-TC173: Chan sua/xoa meeting_history (append-only)
    SELECT MIN(id) INTO v_hist_id FROM meeting_history WHERE meeting_id='MTG001';
    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        UPDATE meeting_history SET reason='Sửa lén' WHERE id=v_hist_id;
    END;
    INSERT INTO demo_results VALUES('TC172','Chặn UPDATE bản ghi meeting_history',IF(eno=1644 AND emsg LIKE 'MH_IMMUTABLE%','PASS','FAIL'),LEFT(emsg,100));

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        DELETE FROM meeting_history WHERE id=v_hist_id;
    END;
    INSERT INTO demo_results VALUES('TC173','Chặn DELETE bản ghi meeting_history',IF(eno=1644 AND emsg LIKE 'MH_IMMUTABLE%','PASS','FAIL'),LEFT(emsg,100));

    -- Quay ve diem ban dau de chay nhom test rollback/FK/conflict
    ROLLBACK TO initial_state;
    INSERT INTO demo_results SELECT 'TC164a','Rollback toàn giao dịch về điểm ban đầu',
        IF((SELECT COUNT(*) FROM meeting_history)=0 AND status='scheduled','PASS','FAIL'),status FROM meetings WHERE id='MTG001';

    SET @mh_v4_actor='NO_SUCH_USER',@mh_v4_id='MTG001',@mh_v4_reason=NULL;
    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        UPDATE meetings SET status='in_progress' WHERE id='MTG001';
    END;
    SET @mh_v4_actor=NULL,@mh_v4_id=NULL;
    INSERT INTO demo_results SELECT 'TC164b','FK người ghi lịch sử lỗi, không đổi trạng thái',
        IF(eno=1452 AND emsg LIKE '%fk_mh_actor%' AND status='scheduled' AND (SELECT COUNT(*) FROM meeting_history)=0,'PASS','FAIL'),CONCAT(eno,' / ',status) FROM meetings WHERE id='MTG001';

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        INSERT INTO meeting_history(meeting_id,old_status,new_status,changed_by) VALUES ('GONE','scheduled','cancelled','USR001');
    END;
    INSERT INTO demo_results VALUES('TC165','Chặn lịch sử cho cuộc họp không tồn tại',IF(eno=1452 AND emsg LIKE '%fk_mh_meeting%','PASS','FAIL'),eno);

    UPDATE meetings SET status='cancelled',cancelled_by='USR001',cancelled_at=UTC_TIMESTAMP(),cancel_reason='Hủy trực tiếp' WHERE id='MTG001';
    UPDATE meetings SET title='Đổi tên' WHERE id='MTG001';
    INSERT INTO demo_results SELECT 'TC166','Hủy bằng UPDATE có ghi lịch sử, sửa tên không ghi thêm vào meeting_history',
        IF(COUNT(*)=1 AND MAX(reason)='Hủy trực tiếp','PASS','FAIL'),COUNT(*) FROM meeting_history;

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        UPDATE meetings SET status='scheduled' WHERE id='MTG001';
    END;
    INSERT INTO demo_results SELECT 'TC167','Chặn khôi phục thiếu người thực hiện',
        IF(eno=1644 AND emsg LIKE 'MH_ACTOR%' AND status='cancelled','PASS','FAIL'),LEFT(emsg,100) FROM meetings WHERE id='MTG001';

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        CALL change_meeting_status('MTG001','scheduled','cancelled','USR001','Gửi lại');
    END;
    INSERT INTO demo_results SELECT 'TC168','Yêu cầu lặp không tạo thêm lịch sử',
        IF(eno=1644 AND emsg LIKE 'MH_CONFLICT%' AND COUNT(*)=1,'PASS','FAIL'),LEFT(emsg,100) FROM meeting_history;

    INSERT INTO meetings(id,title,organizer_id,meeting_type,start_time,end_time,timezone) VALUES('M3','QA','USR001','offline','2027-03-10 09:00','2027-03-10 10:00','Asia/Ho_Chi_Minh');
    INSERT INTO room_bookings(id,meeting_id,room_id,booked_by_user_id) VALUES('R3','M3','ROM001','USR001');
    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        CALL change_meeting_status('MTG001','cancelled','scheduled','USR001','Trùng phòng');
    END;
    INSERT INTO demo_results SELECT 'TC169','Khôi phục thất bại khi trùng phòng, không thêm lịch sử',
        IF(eno=1644 AND emsg LIKE 'L01%' AND (SELECT COUNT(*) FROM meeting_history)=1 AND m.status='cancelled' AND r.status='cancelled' AND e.status='cancelled' AND @mh_v4_actor IS NULL,'PASS','FAIL'),LEFT(emsg,100)
    FROM meetings m JOIN room_bookings r ON r.meeting_id=m.id JOIN equipment_bookings e ON e.meeting_id=m.id WHERE m.id='MTG001';

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        CALL change_meeting_status('MTG001','cancelled','scheduled','NO_SUCH_USER','Kiểm tra người thực hiện');
    END;
    INSERT INTO demo_results SELECT 'TC171','Từ chối người thực hiện không tồn tại',
        IF(eno=1644 AND emsg LIKE 'MH_ACTOR%' AND COUNT(*)=1 AND @mh_v4_actor IS NULL,'PASS','FAIL'),LEFT(emsg,100) FROM meeting_history;

    -- TC174-TC178: Kiem thu audit_logs (V4.1)
    SET @audit_v4_actor='USR002', @audit_v4_reason='Dời giờ và đổi tiêu đề';
    UPDATE meetings
    SET title='Họp đánh giá tiến độ (cập nhật)',
        start_time='2027-03-11 15:00:00',
        end_time='2027-03-11 16:30:00'
    WHERE id='MTG002';
    SET @audit_v4_actor=NULL, @audit_v4_reason=NULL;

    INSERT INTO demo_results SELECT 'TC174','Sửa tiêu đề & giờ họp tự ghi JSON diff vào audit_logs',
        IF(COUNT(*)=1
           AND JSON_UNQUOTE(JSON_EXTRACT(MAX(changed_fields), '$.title.old'))='Họp đánh giá tiến độ'
           AND JSON_UNQUOTE(JSON_EXTRACT(MAX(changed_fields), '$.title.new'))='Họp đánh giá tiến độ (cập nhật)'
           AND JSON_UNQUOTE(JSON_EXTRACT(MAX(changed_fields), '$.start_time.new'))='2027-03-11 15:00:00'
           AND (SELECT COUNT(*) FROM meeting_history WHERE meeting_id='MTG002')=0,
           'PASS','FAIL'),
        LEFT(CAST(MAX(changed_fields) AS CHAR), 180)
    FROM audit_logs WHERE entity_type='meeting' AND entity_id='MTG002';

    CALL record_audit_log(
        'room_booking', 'RB001', 'MTG001', 'updated',
        JSON_OBJECT('room_id', JSON_OBJECT('old', 'ROM001', 'new', 'ROM002')),
        'USR001', 'Đổi sang phòng lớn hơn'
    );
    INSERT INTO demo_results SELECT 'TC175','record_audit_log ghi thay đổi đặt phòng gắn với meeting_id',
        IF(COUNT(*)=1 AND MAX(changed_by)='USR001'
           AND JSON_UNQUOTE(JSON_EXTRACT(MAX(changed_fields), '$.room_id.new'))='ROM002',
           'PASS','FAIL'),
        MAX(reason)
    FROM audit_logs WHERE entity_type='room_booking' AND entity_id='RB001';

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        CALL record_audit_log('meeting', 'MTG002', 'MTG002', 'updated', JSON_OBJECT(), 'USR001', 'JSON rỗng');
    END;
    INSERT INTO demo_results VALUES('TC176a','Chặn audit_logs có JSON diff rỗng {}',IF(eno=3819 AND emsg LIKE '%chk_audit_changed_fields_object%','PASS','FAIL'),CONCAT(eno,' / ',LEFT(emsg,80)));

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        CALL record_audit_log('meeting', 'MTG002', 'MTG002', 'updated', JSON_OBJECT('title', JSON_OBJECT('old','A','new','B')), 'NO_SUCH_USER', 'Actor sai');
    END;
    INSERT INTO demo_results VALUES('TC176b','Chặn record_audit_log với người thực hiện không tồn tại',IF(eno=1644 AND emsg LIKE 'AUDIT_ACTOR%','PASS','FAIL'),LEFT(emsg,100));

    SELECT MIN(id) INTO v_audit_id FROM audit_logs;
    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        UPDATE audit_logs SET reason='Sửa lén audit' WHERE id=v_audit_id;
    END;
    INSERT INTO demo_results VALUES('TC177','Chặn UPDATE bản ghi audit_logs',IF(eno=1644 AND emsg LIKE 'AUDIT_IMMUTABLE%','PASS','FAIL'),LEFT(emsg,100));

    SET eno=0, emsg='';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 eno=MYSQL_ERRNO,emsg=MESSAGE_TEXT;
        DELETE FROM audit_logs WHERE id=v_audit_id;
    END;
    INSERT INTO demo_results VALUES('TC178','Chặn DELETE bản ghi audit_logs',IF(eno=1644 AND emsg LIKE 'AUDIT_IMMUTABLE%','PASS','FAIL'),LEFT(emsg,100));

    SELECT id, entity_type, entity_id, meeting_id, action, changed_fields, changed_by, changed_at AS thoi_diem_utc, reason
    FROM audit_logs ORDER BY id;

    ROLLBACK;
    SELECT * FROM demo_results ORDER BY ma;
    SELECT COUNT(*) AS so_phep_thu,
           SUM(ket_qua='PASS') AS dat,
           SUM(ket_qua='FAIL') AS loi,
           (SELECT COUNT(*) FROM meetings) AS hop_con_lai,
           (SELECT COUNT(*) FROM meeting_history) AS lich_su_con_lai,
           (SELECT COUNT(*) FROM audit_logs) AS audit_con_lai
    FROM demo_results;
END$$
DELIMITER ;

CALL meeting_management_v4_1.demo_history();

SET SESSION time_zone=@n2_previous_timezone;
