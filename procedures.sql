-- Transactional booking routines. Run after schema.sql and views_triggers.sql.
USE movie_ticket_db;
DELIMITER $$
DROP PROCEDURE IF EXISTS book_tickets$$
CREATE PROCEDURE book_tickets(
  IN p_customer_id INT,
  IN p_show_id INT,
  IN p_seat_list JSON,
  OUT p_booking_id BIGINT,
  OUT p_message VARCHAR(255)
)
proc: BEGIN
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE v_seat_id INT;
  DECLARE v_seat_status VARCHAR(20);
  DECLARE v_total DECIMAL(10,2) DEFAULT 0;
  DECLARE v_customer_exists INT DEFAULT 0;
  DECLARE v_show_start DATETIME;
  DECLARE v_show_status VARCHAR(20);
  DECLARE v_seat_exists INT DEFAULT 0;
  DECLARE v_input_count INT DEFAULT 0;
  DECLARE v_unique_count INT DEFAULT 0;
  DECLARE v_invalid_count INT DEFAULT 0;
  DECLARE seat_cursor CURSOR FOR
    SELECT jt.seat_id FROM JSON_TABLE(p_seat_list,'$[*]' COLUMNS(seat_id INT PATH '$')) AS jt ORDER BY jt.seat_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done=TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET p_booking_id=NULL;
    RESIGNAL;
  END;

  SET p_booking_id=NULL;
  SET p_message='Booking failed';
  START TRANSACTION;
  IF p_seat_list IS NULL OR JSON_TYPE(p_seat_list)<>'ARRAY' OR JSON_LENGTH(p_seat_list)=0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Provide a non-empty JSON array of seat IDs';
  END IF;

  SELECT COUNT(*),COUNT(DISTINCT jt.seat_id),COALESCE(SUM(jt.seat_id<=0),0)
    INTO v_input_count,v_unique_count,v_invalid_count
    FROM JSON_TABLE(p_seat_list,'$[*]' COLUMNS(seat_id INT PATH '$')) AS jt;
  IF v_input_count=0 OR v_invalid_count>0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Seat IDs must be positive integers';
  END IF;
  IF v_input_count<>v_unique_count THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Seat list contains duplicate IDs';
  END IF;

  SELECT COUNT(*) INTO v_customer_exists FROM customer WHERE customer_id=p_customer_id;
  IF v_customer_exists=0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Customer does not exist'; END IF;

  SELECT starts_at,show_status INTO v_show_start,v_show_status
  FROM `show` WHERE show_id=p_show_id FOR UPDATE;
  IF v_show_start IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Show does not exist'; END IF;
  IF v_show_start<=CURRENT_TIMESTAMP OR v_show_status<>'SCHEDULED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Show is not open for booking';
  END IF;

  -- Lock the requested inventory records in ascending seat ID order.
  OPEN seat_cursor;
  seat_loop: LOOP
    FETCH seat_cursor INTO v_seat_id;
    IF v_done THEN LEAVE seat_loop; END IF;
    SELECT COUNT(*) INTO v_seat_exists FROM show_seat
      WHERE show_id=p_show_id AND seat_id=v_seat_id;
    IF v_seat_exists=0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='A requested seat is not part of this show'; END IF;
    SELECT seat_status INTO v_seat_status FROM show_seat
      WHERE show_id=p_show_id AND seat_id=v_seat_id FOR UPDATE;
    IF v_seat_status<>'AVAILABLE' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='A requested seat is already booked'; END IF;
  END LOOP;
  CLOSE seat_cursor;

  INSERT INTO booking(customer_id,show_id,booking_status,total_amount)
    VALUES(p_customer_id,p_show_id,'PENDING',0);
  SET p_booking_id=LAST_INSERT_ID();

  -- Premium seats add ₹50; recliners add ₹100 over the show's base price.
  INSERT INTO booking_seat(booking_id,show_id,seat_id,price_at_booking)
  SELECT p_booking_id,p_show_id,s.seat_id,
         sh.base_price + CASE s.seat_type WHEN 'PREMIUM' THEN 50.00 WHEN 'RECLINER' THEN 100.00 ELSE 0.00 END
  FROM seat s JOIN `show` sh ON sh.show_id=p_show_id
  WHERE s.seat_id IN (SELECT jt.seat_id FROM JSON_TABLE(p_seat_list,'$[*]' COLUMNS(seat_id INT PATH '$')) jt);

  SELECT COALESCE(SUM(price_at_booking),0) INTO v_total
  FROM booking_seat WHERE booking_id=p_booking_id;
  UPDATE booking SET total_amount=v_total,booking_status='CONFIRMED' WHERE booking_id=p_booking_id;
  -- Demo payment is simulated. A production app would confirm with a payment provider first.
  INSERT INTO payment(booking_id,amount,payment_method,payment_status,paid_at,transaction_reference)
    VALUES(p_booking_id,v_total,'UPI','SUCCESS',CURRENT_TIMESTAMP,CONCAT('BOOK-',p_booking_id,'-',UNIX_TIMESTAMP()));
  COMMIT;
  SET p_message=CONCAT('Booking confirmed. Total: ₹',FORMAT(v_total,2));
END$$

DROP PROCEDURE IF EXISTS cancel_booking$$
CREATE PROCEDURE cancel_booking(IN p_booking_id BIGINT, IN p_customer_id INT)
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT booking_status INTO v_status FROM booking
    WHERE booking_id=p_booking_id AND customer_id=p_customer_id FOR UPDATE;
  IF v_status IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking not found for this customer'; END IF;
  IF v_status='CANCELLED' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking is already cancelled'; END IF;
  UPDATE booking SET booking_status='CANCELLED' WHERE booking_id=p_booking_id;
  -- Triggers cancel its seat rows, free show inventory, refund status, and write audit records.
  COMMIT;
END$$
DELIMITER ;
