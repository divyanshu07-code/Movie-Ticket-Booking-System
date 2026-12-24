-- Movie Ticket Booking System: MySQL 8.0 schema
-- Run schema.sql, then data.sql, then views_triggers.sql, then procedures.sql.
CREATE DATABASE IF NOT EXISTS movie_ticket_db CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE movie_ticket_db;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS cancellation_audit, payment, booking_seat, booking, show_seat, `show`, seat, screen, theatre, movie, customer;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE customer (
  customer_id INT AUTO_INCREMENT PRIMARY KEY,
  full_name VARCHAR(100) NOT NULL,
  email VARCHAR(254) NOT NULL UNIQUE,
  phone VARCHAR(20) NOT NULL UNIQUE,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE movie (
  movie_id INT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(150) NOT NULL,
  language VARCHAR(40) NOT NULL,
  duration_minutes SMALLINT UNSIGNED NOT NULL,
  certificate VARCHAR(10) NOT NULL,
  release_date DATE NOT NULL,
  genre VARCHAR(60) NOT NULL,
  CONSTRAINT chk_movie_duration CHECK (duration_minutes > 0)
) ENGINE=InnoDB;

CREATE TABLE theatre (
  theatre_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  address VARCHAR(255) NOT NULL,
  city VARCHAR(80) NOT NULL,
  phone VARCHAR(20) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE screen (
  screen_id INT AUTO_INCREMENT PRIMARY KEY,
  theatre_id INT NOT NULL,
  screen_name VARCHAR(40) NOT NULL,
  capacity SMALLINT UNSIGNED NOT NULL,
  UNIQUE (theatre_id, screen_name),
  UNIQUE (screen_id, theatre_id),
  CONSTRAINT chk_screen_capacity CHECK (capacity > 0),
  CONSTRAINT fk_screen_theatre FOREIGN KEY (theatre_id) REFERENCES theatre(theatre_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE seat (
  seat_id INT AUTO_INCREMENT PRIMARY KEY,
  screen_id INT NOT NULL,
  row_label VARCHAR(5) NOT NULL,
  seat_number SMALLINT UNSIGNED NOT NULL,
  seat_type ENUM('REGULAR','PREMIUM','RECLINER') NOT NULL DEFAULT 'REGULAR',
  UNIQUE (screen_id, row_label, seat_number),
  UNIQUE (seat_id, screen_id),
  CONSTRAINT chk_seat_number CHECK (seat_number > 0),
  CONSTRAINT fk_seat_screen FOREIGN KEY (screen_id) REFERENCES screen(screen_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE `show` (
  show_id INT AUTO_INCREMENT PRIMARY KEY,
  movie_id INT NOT NULL,
  screen_id INT NOT NULL,
  starts_at DATETIME NOT NULL,
  ends_at DATETIME NOT NULL,
  base_price DECIMAL(9,2) NOT NULL,
  show_status ENUM('SCHEDULED','CANCELLED','COMPLETED') NOT NULL DEFAULT 'SCHEDULED',
  UNIQUE (show_id, screen_id),
  KEY ix_show_start (starts_at),
  CONSTRAINT chk_show_time CHECK (ends_at > starts_at),
  CONSTRAINT chk_show_price CHECK (base_price >= 0),
  CONSTRAINT fk_show_movie FOREIGN KEY (movie_id) REFERENCES movie(movie_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_show_screen FOREIGN KEY (screen_id) REFERENCES screen(screen_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Per-show inventory allows locking and reporting availability per performance.
CREATE TABLE show_seat (
  show_id INT NOT NULL,
  seat_id INT NOT NULL,
  screen_id INT NOT NULL,
  seat_status ENUM('AVAILABLE','BOOKED') NOT NULL DEFAULT 'AVAILABLE',
  PRIMARY KEY (show_id, seat_id),
  KEY ix_show_seat_status (show_id, seat_status),
  CONSTRAINT fk_showseat_show_screen FOREIGN KEY (show_id, screen_id) REFERENCES `show`(show_id, screen_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_showseat_seat_screen FOREIGN KEY (seat_id, screen_id) REFERENCES seat(seat_id, screen_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE booking (
  booking_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  customer_id INT NOT NULL,
  show_id INT NOT NULL,
  booked_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  booking_status ENUM('PENDING','CONFIRMED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  total_amount DECIMAL(10,2) NOT NULL DEFAULT 0,
  UNIQUE (booking_id, show_id),
  KEY ix_booking_customer_date (customer_id, booked_at),
  CONSTRAINT chk_booking_total CHECK (total_amount >= 0),
  CONSTRAINT fk_booking_customer FOREIGN KEY (customer_id) REFERENCES customer(customer_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_booking_show FOREIGN KEY (show_id) REFERENCES `show`(show_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE booking_seat (
  booking_seat_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  booking_id BIGINT NOT NULL,
  show_id INT NOT NULL,
  seat_id INT NOT NULL,
  price_at_booking DECIMAL(9,2) NOT NULL,
  seat_booking_status ENUM('BOOKED','CANCELLED') NOT NULL DEFAULT 'BOOKED',
  active_seat_id INT GENERATED ALWAYS AS (CASE WHEN seat_booking_status = 'BOOKED' THEN seat_id ELSE NULL END) STORED,
  UNIQUE (show_id, active_seat_id),
  UNIQUE (booking_id, seat_id),
  CONSTRAINT chk_booking_seat_price CHECK (price_at_booking >= 0),
  CONSTRAINT fk_bseat_booking_show FOREIGN KEY (booking_id, show_id) REFERENCES booking(booking_id, show_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_bseat_inventory FOREIGN KEY (show_id, seat_id) REFERENCES show_seat(show_id, seat_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE payment (
  payment_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  booking_id BIGINT NOT NULL UNIQUE,
  amount DECIMAL(10,2) NOT NULL,
  payment_method ENUM('UPI','CARD','CASH','NETBANKING') NOT NULL,
  payment_status ENUM('PENDING','SUCCESS','FAILED','REFUNDED') NOT NULL DEFAULT 'PENDING',
  paid_at DATETIME NULL,
  transaction_reference VARCHAR(80) NULL UNIQUE,
  CONSTRAINT chk_payment_amount CHECK (amount >= 0),
  CONSTRAINT fk_payment_booking FOREIGN KEY (booking_id) REFERENCES booking(booking_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE cancellation_audit (
  audit_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  booking_id BIGINT NOT NULL,
  booking_seat_id BIGINT NULL,
  seat_id INT NULL,
  cancelled_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  old_status VARCHAR(20) NOT NULL,
  new_status VARCHAR(20) NOT NULL,
  note VARCHAR(255) NOT NULL DEFAULT 'Booking/seat cancelled',
  KEY ix_audit_booking (booking_id, cancelled_at),
  CONSTRAINT fk_audit_booking FOREIGN KEY (booking_id) REFERENCES booking(booking_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;
