"""Small console client; business rules stay in MySQL procedures and triggers."""
import json
import os

import mysql.connector
from mysql.connector import Error


def connect():
    """Read credentials from environment variables instead of storing passwords in code."""
    return mysql.connector.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", "3306")),
        user=os.getenv("DB_USER", "root"),
        password=os.getenv("DB_PASSWORD", ""),
        database=os.getenv("DB_NAME", "movie_ticket_db"),
    )


def print_rows(cursor):
    rows = cursor.fetchall()
    if not rows:
        print("No records found.")
        return
    print(" | ".join(column[0] for column in cursor.description))
    for row in rows:
        print(" | ".join(str(value) for value in row))


def list_available_seats(cursor, show_id):
    """Show seat IDs and prices so the student can make a booking from this menu."""
    cursor.execute(
        """SELECT s.seat_id,s.row_label,s.seat_number,s.seat_type,
                  sh.base_price + CASE s.seat_type WHEN 'PREMIUM' THEN 50
                    WHEN 'RECLINER' THEN 100 ELSE 0 END AS price_rupees
           FROM show_seat ss JOIN seat s ON s.seat_id=ss.seat_id
           JOIN `show` sh ON sh.show_id=ss.show_id
           WHERE ss.show_id=%s AND ss.seat_status='AVAILABLE'
           ORDER BY s.row_label,s.seat_number""",
        (show_id,),
    )
    print_rows(cursor)


def book_seats(connection):
    try:
        customer_id = int(input("Customer ID: "))
        show_id = int(input("Show ID: "))
        cursor = connection.cursor()
        print("Available seats and current prices:")
        list_available_seats(cursor, show_id)
        raw = input("Seat IDs separated by commas (example: 1,2): ")
        # Keep duplicates in the input so the SQL procedure can reject them clearly.
        seat_ids = [int(part.strip()) for part in raw.split(",") if part.strip()]
        if not seat_ids:
            print("Enter at least one seat ID.")
            cursor.close()
            return
        outputs = cursor.callproc(
            "book_tickets", [customer_id, show_id, json.dumps(seat_ids), 0, ""]
        )
        connection.commit()
        print(f"Booking {outputs[3]}: {outputs[4]}")
        cursor.close()
    except (ValueError, Error) as exc:
        connection.rollback()
        print(f"Booking failed: {exc}")


def cancel_booking(connection):
    try:
        booking_id = int(input("Booking ID: "))
        customer_id = int(input("Your customer ID: "))
        cursor = connection.cursor()
        cursor.callproc("cancel_booking", [booking_id, customer_id])
        connection.commit()
        print("Booking cancelled. MySQL released seats and recorded the cancellation.")
        cursor.close()
    except (ValueError, Error) as exc:
        connection.rollback()
        print(f"Cancellation failed: {exc}")


def admin_reports(connection):
    report = input("1. Daily revenue  2. Theatre occupancy: ").strip()
    cursor = connection.cursor()
    if report == "1":
        cursor.execute(
            "SELECT * FROM vw_daily_revenue ORDER BY show_date DESC,gross_revenue_rupees DESC"
        )
    elif report == "2":
        cursor.execute(
            """SELECT t.name,COUNT(ss.seat_id) AS total_seats,
                      SUM(ss.seat_status='BOOKED') AS booked_seats,
                      ROUND(100*SUM(ss.seat_status='BOOKED')/NULLIF(COUNT(ss.seat_id),0),1) AS occupancy_percent
               FROM theatre t JOIN screen sc ON sc.theatre_id=t.theatre_id
               JOIN `show` sh ON sh.screen_id=sc.screen_id
               JOIN show_seat ss ON ss.show_id=sh.show_id
               GROUP BY t.theatre_id,t.name ORDER BY occupancy_percent DESC"""
        )
    else:
        print("Choose report 1 or 2.")
        cursor.close()
        return
    print_rows(cursor)
    cursor.close()


def main():
    try:
        connection = connect()
    except Error as exc:
        print(f"Could not connect to MySQL: {exc}")
        return

    menu = """
Movie Ticket Booking System
1. View movies
2. View shows
3. Book seats
4. Cancel booking
5. View my bookings
6. Admin reports
0. Exit
Choose: """
    try:
        while True:
            choice = input(menu).strip()
            cursor = connection.cursor()
            if choice == "1":
                cursor.execute(
                    "SELECT movie_id,title,language,duration_minutes,certificate FROM movie ORDER BY title"
                )
                print_rows(cursor)
            elif choice == "2":
                cursor.execute(
                    """SELECT sh.show_id,m.title,t.name AS theatre,sc.screen_name,
                              sh.starts_at,sh.base_price,v.available_seats
                       FROM `show` sh JOIN movie m ON m.movie_id=sh.movie_id
                       JOIN screen sc ON sc.screen_id=sh.screen_id
                       JOIN theatre t ON t.theatre_id=sc.theatre_id
                       LEFT JOIN vw_available_seats v ON v.show_id=sh.show_id
                       WHERE sh.show_status='SCHEDULED' ORDER BY sh.starts_at"""
                )
                print_rows(cursor)
            elif choice == "3":
                cursor.close()
                book_seats(connection)
                continue
            elif choice == "4":
                cursor.close()
                cancel_booking(connection)
                continue
            elif choice == "5":
                customer_id = int(input("Customer ID: "))
                cursor.execute(
                    """SELECT booking_id,title,starts_at,booking_status,total_amount,seats_in_booking
                       FROM vw_customer_booking_history WHERE customer_id=%s ORDER BY booked_at DESC""",
                    (customer_id,),
                )
                print_rows(cursor)
            elif choice == "6":
                cursor.close()
                admin_reports(connection)
                continue
            elif choice == "0":
                cursor.close()
                break
            else:
                print("Choose a number from the menu.")
            cursor.close()
    except (ValueError, Error) as exc:
        print(f"Could not complete that request: {exc}")
    finally:
        connection.close()
        print("Database connection closed.")


if __name__ == "__main__":
    main()
