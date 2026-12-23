-- Only on first initialization of the local MySQL volume.
CREATE DATABASE IF NOT EXISTS meeting_management_test
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
GRANT ALL PRIVILEGES ON meeting_management_test.* TO 'meeting_app'@'%';
