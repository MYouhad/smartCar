-- SmartCar Full MySQL Database Schema
-- Generated from all Sequelize models across:
--   - src/services/authentication/authentication.service.js (users)
--   - src/modules/university-verification/verification.service.js (universities, university_verification_requests, university_email_challenges, verification_audits)
--   - src/models/vehicle.js (vehicles)
--   - src/models/trip.js (trips)

CREATE TABLE IF NOT EXISTS `users` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `firebase_uid` VARCHAR(255) NOT NULL,
  `full_name` VARCHAR(255) NOT NULL,
  `first_name` VARCHAR(100) NULL,
  `last_name` VARCHAR(100) NULL,
  `email` VARCHAR(255) NOT NULL,
  `university_email` VARCHAR(255) NULL,
  `university_email_verified` TINYINT(1) NOT NULL DEFAULT 0,
  `university_email_verified_at` DATETIME NULL,
  `date_of_birth` DATE NULL,
  `sex` ENUM('male', 'female') NULL,
  `auth_provider` ENUM('email', 'google', 'apple') NOT NULL DEFAULT 'email',
  `account_type` ENUM('STUDENT', 'STAFF') NOT NULL,
  `university` VARCHAR(255) NOT NULL,
  `email_verified` TINYINT(1) NOT NULL DEFAULT 0,
  `university_verified` TINYINT(1) NOT NULL DEFAULT 0,
  `system_role` ENUM('USER', 'ADMIN') NOT NULL DEFAULT 'USER',
  `student_card_url` VARCHAR(255) NULL,
  `verification_status` ENUM(
    'NOT_SUBMITTED',
    'PENDING',
    'APPROVED',
    'REJECTED',
    'REQUIRES_RESUBMISSION'
  ) NOT NULL DEFAULT 'NOT_SUBMITTED',
  `student_id` VARCHAR(255) NULL,
  `faculty` VARCHAR(255) NULL,
  `department` VARCHAR(255) NULL,
  `submitted_at` DATETIME NULL,
  `reviewed_at` DATETIME NULL,
  `rejection_reason` TEXT NULL,
  `role` ENUM('PASSENGER', 'DRIVER') NOT NULL DEFAULT 'PASSENGER',
  `active_mode` ENUM('PASSENGER', 'DRIVER') NOT NULL DEFAULT 'PASSENGER',
  `driver_profile` JSON NULL,
  `status` ENUM('PENDING', 'ACTIVE', 'SUSPENDED') NOT NULL DEFAULT 'PENDING',
  `created_at` DATETIME NOT NULL,
  `updated_at` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `users_firebase_uid_unique` (`firebase_uid`),
  UNIQUE KEY `users_email_unique` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `universities` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `name` VARCHAR(255) NOT NULL,
  `email_domains` TEXT NULL,
  `is_active` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` DATETIME NOT NULL,
  `updated_at` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `universities_name_unique` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `university_verification_requests` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `user_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL,
  `firebase_uid` VARCHAR(255) NOT NULL,
  `account_type` ENUM('student', 'staff') NOT NULL,
  `university_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL,
  `university_name` VARCHAR(255) NOT NULL,
  `university_email` VARCHAR(255) NOT NULL,
  `document_storage_path` VARCHAR(255) NOT NULL,
  `profile_photo_storage_path` VARCHAR(255) NULL,
  `university_email_verified` TINYINT(1) NOT NULL DEFAULT 0,
  `status` ENUM('pending', 'approved', 'declined') NOT NULL DEFAULT 'pending',
  `rejection_reason` TEXT NULL,
  `reviewed_by` VARCHAR(255) NULL,
  `reviewed_at` DATETIME NULL,
  `submitted_at` DATETIME NOT NULL,
  `created_at` DATETIME NOT NULL,
  `updated_at` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  KEY `uvr_firebase_uid_idx` (`firebase_uid`),
  KEY `uvr_user_id_idx` (`user_id`),
  KEY `uvr_university_id_idx` (`university_id`),
  KEY `uvr_status_idx` (`status`),
  CONSTRAINT `fk_uvr_user_id` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_uvr_university_id` FOREIGN KEY (`university_id`) REFERENCES `universities` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `university_email_challenges` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `firebase_uid` VARCHAR(255) NOT NULL,
  `university_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL,
  `university_name` VARCHAR(255) NOT NULL,
  `university_email` VARCHAR(255) NOT NULL,
  `code` VARCHAR(128) NOT NULL,
  `attempts` INT NOT NULL DEFAULT 0,
  `verified` TINYINT(1) NOT NULL DEFAULT 0,
  `expires_at` DATETIME NOT NULL,
  `created_at` DATETIME NOT NULL,
  `updated_at` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  KEY `uec_firebase_uid_idx` (`firebase_uid`),
  KEY `uec_university_email_idx` (`university_email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `verification_audits` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `firebase_uid` VARCHAR(255) NOT NULL,
  `action` ENUM('SUBMITTED', 'APPROVED', 'REJECTED', 'RESUBMISSION') NOT NULL,
  `actor_uid` VARCHAR(255) NULL,
  `reason` TEXT NULL,
  `created_at` DATETIME NOT NULL,
  `updated_at` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  KEY `verification_audits_firebase_uid_idx` (`firebase_uid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vehicles` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `owner_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `make` VARCHAR(255) NOT NULL,
  `model` VARCHAR(255) NOT NULL,
  `color` VARCHAR(255) NOT NULL,
  `year` SMALLINT UNSIGNED NULL,
  `registration_number` VARCHAR(16) NOT NULL,
  `passenger_capacity` INT UNSIGNED NOT NULL,
  `photo_key` VARCHAR(255) NULL,
  `registration_photo_key` VARCHAR(255) NULL,
  `document_keys` JSON NULL,
  `verification_status` ENUM('PENDING', 'APPROVED', 'REJECTED') NOT NULL DEFAULT 'PENDING',
  `reviewed_at` DATETIME NULL,
  `reviewed_by` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL,
  `rejection_reason` TEXT NULL,
  `created_at` DATETIME(3) NOT NULL,
  `updated_at` DATETIME(3) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `vehicles_owner_id_idx` (`owner_id`),
  CONSTRAINT `fk_vehicles_owner_id` FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `trips` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `driver_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `vehicle_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `origin` TEXT NOT NULL,
  `destination` TEXT NOT NULL,
  `departure_at` DATETIME(3) NOT NULL,
  `seats` INT UNSIGNED NOT NULL,
  `contribution_dh` DECIMAL(8, 2) NULL,
  `status` ENUM('published', 'in_progress', 'completed', 'cancelled') NOT NULL DEFAULT 'published',
  `created_at` DATETIME(3) NOT NULL,
  `updated_at` DATETIME(3) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `trips_driver_id_idx` (`driver_id`),
  KEY `trips_vehicle_id_idx` (`vehicle_id`),
  CONSTRAINT `fk_trips_driver_id` FOREIGN KEY (`driver_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_trips_vehicle_id` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`id`) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `bookings` (
  `id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `trip_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `passenger_id` CHAR(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `seats_booked` INT UNSIGNED NOT NULL,
  `rejection_reason` TEXT NULL,
  `status` ENUM('PENDING', 'CONFIRMED', 'CANCELLED', 'REJECTED', 'COMPLETED') NOT NULL DEFAULT 'PENDING',
  `created_at` DATETIME(3) NOT NULL,
  `updated_at` DATETIME(3) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `bookings_trip_id_idx` (`trip_id`),
  KEY `bookings_passenger_id_idx` (`passenger_id`),
  CONSTRAINT `fk_bookings_trip` FOREIGN KEY (`trip_id`) REFERENCES `trips` (`id`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_bookings_passenger` FOREIGN KEY (`passenger_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
