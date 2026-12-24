# Movie Ticket Booking System

A DBMS course project using **MySQL 8.0.21+** and a small **Python console app** with `mysql-connector-python`. The database owns booking rules, seat inventory, cancellation, and audit behavior. This guide covers the model and all eight project stages.

## Project files

- `schema.sql` — database tables, keys, constraints, and foreign keys.
- `data.sql` — sample Indian movies, theatres, screens, seats, shows, customers, bookings, and payments.
- `queries.sql` — 15 explained practice queries.
- `views_triggers.sql` — 3 views and integrity, inventory, and audit triggers.
- `procedures.sql` — transactional booking and cancellation routines.
- `app.py` — menu-driven Python client.
- `requirements.txt` — Python connector dependency.
- `.gitignore` — excludes local Python caches and secrets.
- `README.md` — this report, setup guide, normalization explanation, concurrency demo, and viva prep.

## Interview-ready features

- **Per-show seat inventory:** the same physical seat can be available for one show and booked for another.
- **Concurrency safety:** the booking routine locks seat inventory in ascending order and a unique active-ticket constraint protects against duplicate sales.
- **Price snapshot:** each ticket keeps the final price paid, including seat-tier pricing, even if a show's listed price changes later.
- **Schedule integrity:** a trigger rejects overlapping screenings on the same screen.
- **Cancellation history:** triggers release inventory, mark a successful demo payment refunded, and retain an audit trail.
- **Useful database reporting:** views provide availability, daily revenue/refunds, and booking history; the console also reports theatre occupancy.
- **Safe configuration:** the Python app reads database credentials from environment variables.

## Stage 1: requirements and ER diagram

### Scope and rules

- A theatre has screens; each screen has physical seats.
- A show displays one movie on one screen, with a start and end time. Two scheduled shows on one screen must not overlap.
- A customer can place bookings. A booking is for one show and contains one or more seats.
- A physical seat may be sold for different shows. For a particular show, an active seat can be booked only once. Cancellation preserves its booking record and frees that show’s seat for resale.
- One booking has at most one payment record. Booking and payment statuses distinguish pending, confirmed, cancelled, successful, failed, and refunded activity.
- Store money in `DECIMAL` rupees, never floating point. Premium seats cost ₹50 over base; recliners cost ₹100 over base.

### Entities and attributes

`PK` = primary key, `FK` = foreign key, `UQ` = unique constraint.

| Entity | Main attributes |
|---|---|
| Customer | `customer_id` PK, full_name, email UQ, phone UQ, created_at |
| Movie | `movie_id` PK, title, language, duration_minutes, certificate, release_date, genre |
| Theatre | `theatre_id` PK, name, address, city, phone UQ |
| Screen | `screen_id` PK, `theatre_id` FK, screen_name, capacity; theatre/name unique |
| Seat | `seat_id` PK, `screen_id` FK, row_label, seat_number, seat_type; screen/row/number unique |
| Show | `show_id` PK, `movie_id` FK, `screen_id` FK, starts_at, ends_at, base_price, show_status |
| Booking | `booking_id` PK, `customer_id` FK, `show_id` FK, booked_at, booking_status, total_amount |
| Booking_Seat | `booking_seat_id` PK, `booking_id` and `show_id` FKs, `seat_id` FK, price_at_booking, seat_booking_status |
| Payment | `payment_id` PK, `booking_id` FK and UQ, amount, payment_method, payment_status, paid_at, transaction_reference UQ |
| Show_Seat | (`show_id`,`seat_id`) composite PK, `screen_id`, seat_status; inventory for a physical seat at one show |
| Cancellation_Audit | `audit_id` PK, booking_id FK, optional booking_seat_id/seat_id, cancellation time, old/new status, note |

The two added tables support correct database behavior: `Show_Seat` stores per-show availability so rows can be locked during booking; `Cancellation_Audit` preserves a readable history when bookings or seats are cancelled.

### Relationships and cardinalities

- Theatre 1:N Screen. One venue has screens; each screen belongs to one venue.
- Screen 1:N Seat. Each physical seat belongs to one screen.
- Movie 1:N Show. A movie may have no scheduled shows or many; each show has one movie.
- Screen 1:N Show. A screen hosts shows over time; each show uses one screen.
- Customer 1:N Booking. A customer can make many bookings; each booking has one owner.
- Show 1:N Booking. A show can receive many bookings; each booking refers to one show.
- Booking 1:N Booking_Seat and Seat 1:N Booking_Seat. These resolve Booking's many-to-many relationship with physical seats; each ticket line identifies one seat for that booking/show.
- Booking 1:0..1 Payment. A booking can await payment or have its one payment record.

### Mermaid ER diagram

```mermaid
erDiagram
    CUSTOMER ||--o{ BOOKING : makes
    MOVIE ||--o{ SHOW : scheduled_as
    THEATRE ||--|{ SCREEN : contains
    SCREEN ||--|{ SEAT : has
    SCREEN ||--o{ SHOW : hosts
    SHOW ||--o{ BOOKING : receives
    BOOKING ||--|{ BOOKING_SEAT : contains
    SEAT ||--o{ BOOKING_SEAT : selected_as
    BOOKING ||--o| PAYMENT : paid_by
    SHOW ||--|{ SHOW_SEAT : offers
    SEAT ||--o{ SHOW_SEAT : inventory_for
    BOOKING ||--o{ CANCELLATION_AUDIT : audited

    CUSTOMER { int customer_id PK string full_name string email UK string phone UK }
    MOVIE { int movie_id PK string title string language int duration_minutes string certificate date release_date string genre }
    THEATRE { int theatre_id PK string name string address string city string phone UK }
    SCREEN { int screen_id PK int theatre_id FK string screen_name int capacity }
    SEAT { int seat_id PK int screen_id FK string row_label int seat_number string seat_type }
    SHOW { int show_id PK int movie_id FK int screen_id FK datetime starts_at datetime ends_at decimal base_price string show_status }
    BOOKING { int booking_id PK int customer_id FK int show_id FK datetime booked_at string booking_status decimal total_amount }
    BOOKING_SEAT { int booking_seat_id PK int booking_id FK int show_id FK int seat_id FK decimal price_at_booking string seat_booking_status }
    PAYMENT { int payment_id PK int booking_id FK decimal amount string payment_method string payment_status }
    SHOW_SEAT { int show_id PK int seat_id PK int screen_id FK string seat_status }
    CANCELLATION_AUDIT { int audit_id PK int booking_id FK datetime cancelled_at string old_status string new_status }
```

## Stage 2: relational schema and normalization

The tables in `schema.sql` are the relational mapping. A one-to-many relationship puts the “one” side's primary key as a foreign key on the “many” side. Booking_Seat resolves the booking/seat many-to-many association. Composite foreign keys ensure a ticket's show matches its booking and that its seat belongs to the screen used by the show. `Show_Seat` makes the show/seat inventory explicit.

### Functional dependencies

In each relation, the listed determinant functionally determines the other attributes in that row:

- Customer: `customer_id → full_name, email, phone, created_at`; also `email → customer_id, ...` and `phone → customer_id, ...` because both are unique.
- Movie: `movie_id → title, language, duration_minutes, certificate, release_date, genre`.
- Theatre: `theatre_id → name, address, city, phone`; `phone → theatre_id, ...`.
- Screen: `screen_id → theatre_id, screen_name, capacity`; `(theatre_id, screen_name) → screen_id, capacity`.
- Seat: `seat_id → screen_id, row_label, seat_number, seat_type`; `(screen_id,row_label,seat_number) → seat_id, seat_type`.
- Show: `show_id → movie_id, screen_id, starts_at, ends_at, base_price, show_status`.
- Show_Seat: `(show_id,seat_id) → screen_id, seat_status`.
- Booking: `booking_id → customer_id, show_id, booked_at, booking_status, total_amount`.
- Booking_Seat: `booking_seat_id → booking_id, show_id, seat_id, price_at_booking, seat_booking_status`; `(booking_id,seat_id) → remaining attributes`; also at most one active sale for `(show_id, seat_id)` via a generated nullable active key and UNIQUE constraint.
- Payment: `payment_id → booking_id, amount, payment_method, payment_status, paid_at, transaction_reference`; `booking_id → payment_id,...` due to UNIQUE.
- Cancellation_Audit: `audit_id → booking_id, booking_seat_id, seat_id, cancelled_at, old_status, new_status, note`.

### Why these tables are in 3NF (and BCNF)

A relation is in 3NF when each non-key attribute depends on a key, the whole key, and nothing but a key. These tables use atomic values, have no repeating groups, and store descriptive attributes alongside the identifier that determines them. No non-key field determines another non-key field within a table: for example, theatre city and address live in Theatre, not repeated on Screen; movie title lives in Movie, not repeated on Show; customer name lives in Customer, not repeated on Booking. Booking_Seat's price is the price agreed for that sale and can differ from today's show price, so it is a transaction fact, not a derivable duplicate.

Every nontrivial determinant listed above is a candidate key (or a declared unique key). Therefore each listed relation is also in BCNF under these dependencies. `Show_Seat.screen_id` is structurally constrained by the matching show and seat composite foreign keys; show and seat together identify the screen. `Booking_Seat` uses a generated `active_seat_id` only to enforce the rule that cancelled records do not block resale; it is not an independently edited fact.

### Keys, checks, and deletion policy

`schema.sql` uses primary and foreign keys, `NOT NULL`, `UNIQUE`, and `CHECK` constraints for positive durations/capacity/seat numbers, valid time order, and nonnegative amounts. Status and method columns use `ENUM`. Transaction history uses `ON DELETE RESTRICT`; it should not disappear when a customer, show, or booking is referenced. Show inventory uses `ON DELETE CASCADE` because it is derived from a show. Screen and seat relationships restrict deletion while dependent records exist. Updates to identifiers cascade.

## Stage 3: sample data

`data.sql` inserts 8 Indian films, 3 theatres, 6 screens, 48 physical seats, 15 scheduled shows, 10 customers, 3 bookings, 6 ticket lines, and 3 payments. Prices are rupees. The shows use January 2027 dates so they remain in the future for the project setup on 8 December 2026; if you run it much later, change the sample dates before loading because the booking trigger correctly refuses past shows.

## Stage 4: SQL queries

Run `queries.sql` after importing the data. Each query has a short comment and demonstrates joins, subqueries, aggregates, `GROUP BY`, `HAVING`, anti-joins, and relational-algebra translations. The query list includes movie revenue, top 3 movies, available seats, repeat customers, occupancy, and customer history patterns. For a real full dataset, change show IDs and dates as needed.

## Stage 5: views, triggers, stored procedures

Run `views_triggers.sql` after creating tables and before loading sample shows. The show-insert trigger creates one `Show_Seat` row per physical seat on its screen. Other triggers reject overlapping shows and bookings for started shows; they keep per-show inventory aligned with ticket sales, mark payments refunded on cancellation, and add cancellation audit rows. Views expose available-seat counts, daily movie revenue/refunds, and customer booking history.

`procedures.sql` provides:

- `book_tickets(customer_id, show_id, seat_list, OUT booking_id, OUT message)`: accepts a JSON array of seat IDs, locks inventory rows in ascending order, verifies customer/show/availability, inserts booking and ticket lines, calculates prices, records a successful UPI payment, and commits. Any SQL error rolls the transaction back.
- `cancel_booking(booking_id, customer_id)`: checks ownership and status, then updates booking status. Triggers release seats, mark successful payment refunded, and log the cancellation.

This educational routine records payment as successful to keep the demo self-contained; a real payment gateway must confirm payment before the booking is finalized. The console app is a classroom prototype: it accepts a customer ID and does not implement authentication or role-based access control, so the admin report is not protected.

## Stage 6: transactions and concurrency

Use two MySQL terminals connected to `movie_ticket_db`. Pick a future show and one currently available seat ID from the `show_seat` query. The unsafe pattern is a read-then-write check with no transaction/lock and no uniqueness constraint:

**Session A**

```sql
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT seat_status FROM show_seat WHERE show_id=1 AND seat_id=5;
-- It says AVAILABLE. Pause before writing.
```

**Session B**

```sql
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT seat_status FROM show_seat WHERE show_id=1 AND seat_id=5;
-- It also says AVAILABLE because A has not changed/committed it.
```

If both applications now proceed based only on their reads and write separate booking records, both can think they sold that seat. Roll back both demo transactions (`ROLLBACK;`) and do not use this unsafe method in the app. The schema's unique active-seat key is an additional safeguard against duplicate sales.

**Locked version, Session A**

```sql
START TRANSACTION;
SELECT seat_status FROM show_seat
 WHERE show_id=1 AND seat_id=5 FOR UPDATE;
-- Check AVAILABLE, then emulate the reservation:
UPDATE show_seat SET seat_status='BOOKED' WHERE show_id=1 AND seat_id=5;
-- Leave this transaction open briefly.
```

**Locked version, Session B** (run while A is open)

```sql
START TRANSACTION;
SELECT seat_status FROM show_seat
 WHERE show_id=1 AND seat_id=5 FOR UPDATE;
-- This waits for A's row lock. Once A commits, B reads BOOKED and must reject the seat.
```

Then in Session A run `COMMIT;`. Session B's query completes and sees the committed state. Run `ROLLBACK;` in B to end its read-only demo transaction. After both sessions finish, restore the demo row with `UPDATE show_seat SET seat_status='AVAILABLE' WHERE show_id=1 AND seat_id=5;` only if no booking_seat row exists for that show and seat. Otherwise choose a fresh available row for another demonstration.

`book_tickets` follows this pattern and locks seats in ascending ID order to reduce deadlocks. InnoDB provides atomic commit/rollback and durable committed data; foreign keys and checks enforce consistency; row locks isolate competing bookings. The demo explicitly uses **READ COMMITTED**: after waiting, a locking read sees the latest committed row. In MySQL's default **REPEATABLE READ**, `SELECT ... FOR UPDATE` is a current locking read as well; the explicit level makes this classroom example easier to reason about.

## Stage 7: Python console app

Install Python and MySQL Server, then install the connector:

```text
python -m pip install -r requirements.txt
```

Create/load the database in order from a MySQL client (or Workbench):

```text
SOURCE C:/path/to/outputs/schema.sql;
SOURCE C:/path/to/outputs/views_triggers.sql;
SOURCE C:/path/to/outputs/data.sql;
SOURCE C:/path/to/outputs/procedures.sql;
```

Configure connection settings with environment variables, then run `python app.py`. The app shows seat IDs and current prices before asking which seats to book:

```powershell
$env:DB_HOST='localhost'
$env:DB_PORT='3306'
$env:DB_USER='root'
$env:DB_PASSWORD='your-local-password'
$env:DB_NAME='movie_ticket_db'
python app.py
```

The menu can list movies/shows, call the booking/cancellation routines, display a customer's bookings, and show a revenue report. For booking, first find a show ID and available seat IDs using menu output plus query 5. The Python client handles input and displays results; MySQL enforces the booking and cancellation rules.

## Stage 8: report and viva preparation

### Suggested report outline

1. **Title page** — project name, course, student details, instructor.
2. **Abstract** — one paragraph on the booking problem and database solution.
3. **Objectives and scope** — MySQL relational design, seat availability, payment and cancellation records.
4. **Requirements and assumptions** — business rules and constraints.
5. **ER diagram** — include the Mermaid diagram above and explain cardinalities.
6. **Relational schema** — tables, primary/foreign keys, checks, unique rules, deletion policies.
7. **Normalization** — functional dependencies and 3NF/BCNF reasoning.
8. **Implementation** — explain triggers, views, procedures, transaction isolation and Python-to-MySQL calls.
9. **Queries and output** — select representative joins, aggregates, subqueries, and relational algebra.
10. **Testing evidence/screenshots** — schema/table structure; sample data; query outputs; available seats before and after booking; booking procedure success and duplicate-seat failure; cancellation plus audit/refund; two-session lock wait; console menu and report.
11. **Conclusion and future work** — gateway integration, seat-map UI, discounts, and role-based admin permissions.
12. **References** — MySQL documentation and course materials used.

### 20 likely viva questions and short answers

1. **Why use a relational database?** Related entities have clear keys and constraints, and SQL can join them reliably.
2. **What is a primary key?** A column or column set that uniquely identifies each row and cannot be NULL.
3. **Why is email unique?** It represents a customer login/contact identifier that should not repeat.
4. **Why separate Movie and Show?** One movie can have many screenings at different times and screens.
5. **Why have Screen between Theatre and Seat?** A venue can have multiple auditoriums, each with its own seat layout.
6. **Why does Booking_Seat exist?** It resolves the many-to-many booking-to-seat relationship and stores each ticket's sale price/status.
7. **What does Show_Seat store?** Availability of a physical seat for one particular show, which is the row that gets locked.
8. **Why store price_at_booking?** It preserves the amount charged even if the show price changes later.
9. **What is a foreign key?** A constraint that requires a referenced row to exist and protects relationships.
10. **What is 1NF?** Each cell holds one atomic value and there are no repeating groups.
11. **How do you justify 3NF here?** Every non-key value depends on the key, the whole key, and no other non-key attribute.
12. **Where does BCNF apply?** In these relations, declared functional determinants are candidate keys, so they satisfy the stronger BCNF condition.
13. **Why use DECIMAL for rupees?** It stores exact decimal amounts; floating-point can introduce rounding errors.
14. **What does the show-insert trigger do?** It creates inventory rows for every physical seat on that screen.
15. **How is a double booking prevented?** The procedure locks requested show-seat rows, verifies availability, and a unique active-sale constraint backs it up.
16. **Why use SELECT FOR UPDATE?** It locks matching rows until commit/rollback so another transaction cannot make the same availability decision concurrently.
17. **What does rollback do?** It cancels all uncommitted changes in the current transaction.
18. **What is a view?** A saved SELECT definition that presents useful rows/columns without copying the source data.
19. **Why audit cancellation instead of deleting?** It preserves accountability and transaction history.
20. **What does Python do versus MySQL?** Python collects input and displays output; MySQL procedures and triggers enforce the data rules and transaction logic.
