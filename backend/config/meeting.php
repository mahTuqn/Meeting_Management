<?php

return [
    'display_timezone' => 'Asia/Ho_Chi_Minh',

    // US31-T02 và US31-T03. Số cột và khóa ngoại dự kiến theo từng bảng.
    'tables' => [
        'departments' => ['name' => 'Phòng ban', 'columns' => 7, 'foreign_keys' => 0],
        'roles' => ['name' => 'Vai trò', 'columns' => 9, 'foreign_keys' => 0],
        'users' => ['name' => 'Người dùng', 'columns' => 11, 'foreign_keys' => 1],
        'user_role' => ['name' => 'Phân vai trò', 'columns' => 4, 'foreign_keys' => 3],
        'meetings' => ['name' => 'Cuộc họp', 'columns' => 20, 'foreign_keys' => 3],
        'participants' => ['name' => 'Người tham dự', 'columns' => 12, 'foreign_keys' => 2],
        'rooms' => ['name' => 'Phòng họp', 'columns' => 11, 'foreign_keys' => 0],
        'room_role' => ['name' => 'Quyền đặt phòng', 'columns' => 3, 'foreign_keys' => 2],
        'room_bookings' => ['name' => 'Lượt đặt phòng', 'columns' => 11, 'foreign_keys' => 3],
        'equipment' => ['name' => 'Thiết bị', 'columns' => 9, 'foreign_keys' => 1],
        'equipment_bookings' => ['name' => 'Lượt đặt thiết bị', 'columns' => 11, 'foreign_keys' => 3],
        'notifications' => ['name' => 'Thông báo', 'columns' => 16, 'foreign_keys' => 2],
    ],
];
