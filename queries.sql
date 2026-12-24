-- Fifteen practice queries. Use after schema, trigger setup, and data loading.
USE movie_ticket_db;

-- 1. INNER JOIN: scheduled show with movie, theatre, and screen.
SELECT sh.show_id,m.title,t.name AS theatre,sc.screen_name,sh.starts_at,sh.base_price
FROM `show` sh INNER JOIN movie m ON m.movie_id=sh.movie_id
INNER JOIN screen sc ON sc.screen_id=sh.screen_id INNER JOIN theatre t ON t.theatre_id=sc.theatre_id
ORDER BY sh.starts_at;

-- 2. LEFT JOIN: list every movie, including movies with no scheduled show.
SELECT m.movie_id,m.title,COUNT(sh.show_id) AS show_count
FROM movie m LEFT JOIN `show` sh ON sh.movie_id=m.movie_id
GROUP BY m.movie_id,m.title ORDER BY m.title;

-- 3. Revenue per movie from successful payments, net of refunds.
SELECT m.title,SUM(CASE WHEN p.payment_status='SUCCESS' THEN p.amount WHEN p.payment_status='REFUNDED' THEN -p.amount ELSE 0 END) AS net_revenue_rupees
FROM movie m JOIN `show` sh ON sh.movie_id=m.movie_id
JOIN booking b ON b.show_id=sh.show_id JOIN payment p ON p.booking_id=b.booking_id
GROUP BY m.movie_id,m.title ORDER BY net_revenue_rupees DESC;

-- 4. Top three movies by paid ticket sales (gross successful payments).
SELECT m.title,SUM(p.amount) AS gross_revenue_rupees
FROM movie m JOIN `show` sh ON sh.movie_id=m.movie_id JOIN booking b ON b.show_id=sh.show_id
JOIN payment p ON p.booking_id=b.booking_id WHERE p.payment_status='SUCCESS'
GROUP BY m.movie_id,m.title ORDER BY gross_revenue_rupees DESC LIMIT 3;

-- 5. Available seats for one show; change 1 to the chosen show_id.
SELECT ss.seat_id,s.row_label,s.seat_number,s.seat_type
FROM show_seat ss JOIN seat s ON s.seat_id=ss.seat_id
WHERE ss.show_id=1 AND ss.seat_status='AVAILABLE' ORDER BY s.row_label,s.seat_number;

-- 6. Customers with more than two bookings (HAVING).
SELECT c.customer_id,c.full_name,COUNT(*) AS booking_count
FROM customer c JOIN booking b ON b.customer_id=c.customer_id
GROUP BY c.customer_id,c.full_name HAVING COUNT(*)>2;

-- 7. Show count and average base price by theatre.
SELECT t.name,COUNT(sh.show_id) AS show_count,ROUND(AVG(sh.base_price),2) AS average_base_price
FROM theatre t LEFT JOIN screen sc ON sc.theatre_id=t.theatre_id
LEFT JOIN `show` sh ON sh.screen_id=sc.screen_id GROUP BY t.theatre_id,t.name;

-- 8. Scalar subquery: movies whose duration exceeds the average movie duration.
SELECT title,duration_minutes FROM movie
WHERE duration_minutes>(SELECT AVG(duration_minutes) FROM movie) ORDER BY duration_minutes DESC;

-- 9. Correlated subquery: each show and its number of available seats.
SELECT sh.show_id,m.title,sh.starts_at,
 (SELECT COUNT(*) FROM show_seat ss WHERE ss.show_id=sh.show_id AND ss.seat_status='AVAILABLE') AS available_count
FROM `show` sh JOIN movie m ON m.movie_id=sh.movie_id ORDER BY sh.starts_at;

-- 10. EXISTS: customers with at least one successfully paid booking.
SELECT c.customer_id,c.full_name FROM customer c
WHERE EXISTS (SELECT 1 FROM booking b JOIN payment p ON p.booking_id=b.booking_id
 WHERE b.customer_id=c.customer_id AND p.payment_status='SUCCESS');

-- 11. Theatre occupancy: booked versus total seats across its shows.
SELECT t.name,SUM(ss.seat_status='BOOKED') AS booked_seats,COUNT(*) AS offered_seats,
 ROUND(100*SUM(ss.seat_status='BOOKED')/NULLIF(COUNT(*),0),1) AS occupancy_percent
FROM theatre t JOIN screen sc ON sc.theatre_id=t.theatre_id
JOIN `show` sh ON sh.screen_id=sc.screen_id JOIN show_seat ss ON ss.show_id=sh.show_id
GROUP BY t.theatre_id,t.name;

-- 12. Customers with no bookings (LEFT JOIN anti-join).
SELECT c.customer_id,c.full_name FROM customer c LEFT JOIN booking b ON b.customer_id=c.customer_id
WHERE b.booking_id IS NULL;

-- 13. Payment summary by payment method.
SELECT payment_method,COUNT(*) AS payment_count,
 SUM(CASE WHEN payment_status='SUCCESS' THEN amount ELSE 0 END) AS successful_rupees
FROM payment GROUP BY payment_method ORDER BY successful_rupees DESC;

-- 14. Relational algebra: select scheduled future shows, then project title/time.
-- Algebra: π_title,starts_at ( σ_show_status='SCHEDULED' AND starts_at>NOW (Show ⋈ Movie) )
SELECT m.title,sh.starts_at FROM `show` sh JOIN movie m ON m.movie_id=sh.movie_id
WHERE sh.show_status='SCHEDULED' AND sh.starts_at>NOW();

-- 15. Relational algebra: customers joined with bookings, select confirmed, project customer and booking.
-- Algebra: π_customer_id,full_name,booking_id ( σ_booking_status='CONFIRMED' (Customer ⋈ Booking) )
SELECT c.customer_id,c.full_name,b.booking_id FROM customer c JOIN booking b ON b.customer_id=c.customer_id
WHERE b.booking_status='CONFIRMED' ORDER BY c.customer_id,b.booking_id;
