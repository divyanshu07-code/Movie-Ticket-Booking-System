-- Views and integrity/audit triggers. Run after schema.sql and before data.sql.
USE movie_ticket_db;
DELIMITER $$
CREATE TRIGGER trg_show_inventory AFTER INSERT ON `show` FOR EACH ROW
BEGIN
  INSERT INTO show_seat(show_id,seat_id,screen_id)
  SELECT NEW.show_id, seat_id, screen_id FROM seat WHERE screen_id=NEW.screen_id;
END$$
CREATE TRIGGER trg_show_no_overlap_before_insert BEFORE INSERT ON `show` FOR EACH ROW
BEGIN
  IF EXISTS (SELECT 1 FROM `show` s WHERE s.screen_id=NEW.screen_id AND s.show_status='SCHEDULED'
    AND NEW.starts_at < s.ends_at AND NEW.ends_at > s.starts_at) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Show time overlaps another scheduled show on this screen';
  END IF;
END$$
CREATE TRIGGER trg_show_no_overlap_before_update BEFORE UPDATE ON `show` FOR EACH ROW
BEGIN
  IF EXISTS (SELECT 1 FROM `show` s WHERE s.screen_id=NEW.screen_id AND s.show_id<>OLD.show_id AND s.show_status='SCHEDULED'
    AND NEW.starts_at < s.ends_at AND NEW.ends_at > s.starts_at) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Show time overlaps another scheduled show on this screen';
  END IF;
END$$
CREATE TRIGGER trg_booking_not_past BEFORE INSERT ON booking FOR EACH ROW
BEGIN
  DECLARE v_start DATETIME;
  SELECT starts_at INTO v_start FROM `show` WHERE show_id=NEW.show_id;
  IF v_start <= CURRENT_TIMESTAMP THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Cannot book a show that has already started';
  END IF;
END$$
CREATE TRIGGER trg_booking_cancel AFTER UPDATE ON booking FOR EACH ROW
BEGIN
  IF OLD.booking_status <> 'CANCELLED' AND NEW.booking_status = 'CANCELLED' THEN
    UPDATE booking_seat SET seat_booking_status='CANCELLED' WHERE booking_id=NEW.booking_id AND seat_booking_status='BOOKED';
    UPDATE payment SET payment_status='REFUNDED' WHERE booking_id=NEW.booking_id AND payment_status='SUCCESS';
    INSERT INTO cancellation_audit(booking_id,old_status,new_status,note)
      VALUES(NEW.booking_id,OLD.booking_status,NEW.booking_status,'Booking cancelled; seats released and successful payment marked refunded');
  END IF;
END$$
CREATE TRIGGER trg_booking_seat_inventory_insert AFTER INSERT ON booking_seat FOR EACH ROW
BEGIN
  UPDATE show_seat SET seat_status='BOOKED' WHERE show_id=NEW.show_id AND seat_id=NEW.seat_id;
END$$
CREATE TRIGGER trg_booking_seat_inventory_update AFTER UPDATE ON booking_seat FOR EACH ROW
BEGIN
  IF OLD.seat_booking_status <> NEW.seat_booking_status AND NEW.seat_booking_status='CANCELLED' THEN
    UPDATE show_seat SET seat_status='AVAILABLE' WHERE show_id=NEW.show_id AND seat_id=NEW.seat_id;
    INSERT INTO cancellation_audit(booking_id,booking_seat_id,seat_id,old_status,new_status,note)
      VALUES(NEW.booking_id,NEW.booking_seat_id,NEW.seat_id,OLD.seat_booking_status,NEW.seat_booking_status,'Seat cancelled and returned to show inventory');
  END IF;
END$$
DELIMITER ;

CREATE OR REPLACE VIEW vw_available_seats AS
SELECT sh.show_id,m.title,sh.starts_at,t.name AS theatre,sc.screen_name,COUNT(ss.seat_id) AS available_seats
FROM `show` sh JOIN movie m ON m.movie_id=sh.movie_id
JOIN screen sc ON sc.screen_id=sh.screen_id JOIN theatre t ON t.theatre_id=sc.theatre_id
LEFT JOIN show_seat ss ON ss.show_id=sh.show_id AND ss.seat_status='AVAILABLE'
WHERE sh.show_status='SCHEDULED'
GROUP BY sh.show_id,m.title,sh.starts_at,t.name,sc.screen_name;

CREATE OR REPLACE VIEW vw_daily_revenue AS
SELECT DATE(sh.starts_at) AS show_date,m.movie_id,m.title,
       SUM(CASE WHEN p.payment_status='SUCCESS' THEN p.amount ELSE 0 END) AS gross_revenue_rupees,
       SUM(CASE WHEN p.payment_status='REFUNDED' THEN p.amount ELSE 0 END) AS refunded_rupees
FROM payment p JOIN booking b ON b.booking_id=p.booking_id
JOIN `show` sh ON sh.show_id=b.show_id JOIN movie m ON m.movie_id=sh.movie_id
GROUP BY DATE(sh.starts_at),m.movie_id,m.title;

CREATE OR REPLACE VIEW vw_customer_booking_history AS
SELECT c.customer_id,c.full_name,b.booking_id,m.title,sh.starts_at,b.booked_at,b.booking_status,
       b.total_amount,p.payment_status,COUNT(bs.booking_seat_id) AS seats_in_booking
FROM customer c JOIN booking b ON b.customer_id=c.customer_id
JOIN `show` sh ON sh.show_id=b.show_id JOIN movie m ON m.movie_id=sh.movie_id
LEFT JOIN payment p ON p.booking_id=b.booking_id
LEFT JOIN booking_seat bs ON bs.booking_id=b.booking_id AND bs.seat_booking_status='BOOKED'
GROUP BY c.customer_id,c.full_name,b.booking_id,m.title,sh.starts_at,b.booked_at,b.booking_status,b.total_amount,p.payment_status;
