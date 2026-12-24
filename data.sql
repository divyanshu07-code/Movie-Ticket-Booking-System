-- Sample dataset for movie_ticket_db. Load after schema.sql and views_triggers.sql.
USE movie_ticket_db;
INSERT INTO customer(full_name,email,phone) VALUES
('Aarav Sharma','aarav@example.in','9000000001'),('Diya Patel','diya@example.in','9000000002'),('Kabir Singh','kabir@example.in','9000000003'),('Ananya Iyer','ananya@example.in','9000000004'),('Rohan Gupta','rohan@example.in','9000000005'),('Meera Nair','meera@example.in','9000000006'),('Arjun Rao','arjun@example.in','9000000007'),('Isha Khan','isha@example.in','9000000008'),('Vivaan Das','vivaan@example.in','9000000009'),('Sana Joshi','sana@example.in','9000000010');
INSERT INTO movie(title,language,duration_minutes,certificate,release_date,genre) VALUES
('Jawan','Hindi',169,'UA','2023-09-07','Action'),('12th Fail','Hindi',147,'UA','2023-10-27','Drama'),('Kalki 2898 AD','Telugu',181,'UA','2024-06-27','Sci-Fi'),('Manjummel Boys','Malayalam',135,'UA','2024-02-22','Thriller'),('Stree 2','Hindi',149,'UA','2024-08-15','Comedy Horror'),('The Goat Life','Malayalam',173,'A','2024-03-28','Drama'),('Amaran','Tamil',169,'UA','2024-10-31','Action'),('Sita Ramam','Telugu',163,'U','2022-08-05','Romance');
INSERT INTO theatre(name,address,city,phone) VALUES
('PVR Orion','Brigade Gateway, Dr Rajkumar Road','Bengaluru','08040000001'),('INOX R City','LBS Marg, Ghatkopar West','Mumbai','02240000002'),('Cinepolis Nexus','Koramangala, Hosur Road','Bengaluru','08040000003');
INSERT INTO screen(theatre_id,screen_name,capacity) VALUES
(1,'Screen 1',8),(1,'Screen 2',8),(2,'Screen 1',8),(2,'Screen 2',8),(3,'Screen 1',8),(3,'Screen 2',8);
-- Eight sample seats per screen; seat types illustrate different prices.
INSERT INTO seat(screen_id,row_label,seat_number,seat_type)
SELECT s.screen_id,r.row_label,n.seat_number,
 CASE WHEN r.row_label='B' AND n.seat_number<=2 THEN 'PREMIUM' ELSE 'REGULAR' END
FROM screen s CROSS JOIN (SELECT 'A' row_label UNION ALL SELECT 'B') r
CROSS JOIN (SELECT 1 seat_number UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4) n;
INSERT INTO `show`(movie_id,screen_id,starts_at,ends_at,base_price) VALUES
(1,1,'2027-01-10 10:00:00','2027-01-10 12:49:00',220),(2,1,'2027-01-10 14:00:00','2027-01-10 16:27:00',200),(3,2,'2027-01-10 11:00:00','2027-01-10 14:01:00',280),
(4,3,'2027-01-10 10:30:00','2027-01-10 12:45:00',190),(5,3,'2027-01-10 15:00:00','2027-01-10 17:29:00',240),(6,4,'2027-01-10 11:00:00','2027-01-10 13:53:00',210),
(7,5,'2027-01-10 10:00:00','2027-01-10 12:49:00',230),(8,5,'2027-01-10 14:00:00','2027-01-10 16:43:00',180),(1,6,'2027-01-10 11:00:00','2027-01-10 13:49:00',250),
(2,2,'2027-01-11 10:00:00','2027-01-11 12:27:00',210),(3,1,'2027-01-11 14:00:00','2027-01-11 17:01:00',290),(4,4,'2027-01-11 15:00:00','2027-01-11 17:15:00',200),
(5,5,'2027-01-12 10:00:00','2027-01-12 12:29:00',250),(6,6,'2027-01-12 14:00:00','2027-01-12 16:53:00',220),(7,3,'2027-01-12 18:00:00','2027-01-12 20:49:00',240);
-- Three sample confirmed bookings. Use seat-type-aware prices and the show-seat inventory.
INSERT INTO booking(customer_id,show_id,booking_status,total_amount) VALUES
(1,1,'CONFIRMED',440),(2,1,'CONFIRMED',440),(3,3,'CONFIRMED',560);
INSERT INTO booking_seat(booking_id,show_id,seat_id,price_at_booking)
SELECT 1,1,seat_id,220 FROM seat WHERE screen_id=1 AND row_label='A' AND seat_number=1
UNION ALL SELECT 1,1,seat_id,220 FROM seat WHERE screen_id=1 AND row_label='A' AND seat_number=2
UNION ALL SELECT 2,1,seat_id,220 FROM seat WHERE screen_id=1 AND row_label='A' AND seat_number=3
UNION ALL SELECT 2,1,seat_id,220 FROM seat WHERE screen_id=1 AND row_label='A' AND seat_number=4
UNION ALL SELECT 3,3,seat_id,280 FROM seat WHERE screen_id=2 AND row_label='A' AND seat_number=1
UNION ALL SELECT 3,3,seat_id,280 FROM seat WHERE screen_id=2 AND row_label='A' AND seat_number=2;
INSERT INTO payment(booking_id,amount,payment_method,payment_status,paid_at,transaction_reference) VALUES
(1,440,'UPI','SUCCESS','2027-01-09 18:00:00','SAMPLE-TXN-001'),(2,440,'CARD','SUCCESS','2027-01-09 19:00:00','SAMPLE-TXN-002'),(3,560,'UPI','SUCCESS','2027-01-09 20:00:00','SAMPLE-TXN-003');
