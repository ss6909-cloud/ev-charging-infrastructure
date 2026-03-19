import os
from datetime import datetime, timedelta

from dotenv import load_dotenv
from flask import Flask, jsonify, request, session, send_from_directory
from werkzeug.security import check_password_hash, generate_password_hash

from db import get_db_connection


load_dotenv()

_frontend_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "../frontend"))

app = Flask(
    __name__,
    static_folder=_frontend_dir,
    static_url_path="",
)
app.secret_key = os.getenv("SECRET_KEY", "dev-secret-key")


def verify_password(stored_password, incoming_password):
    try:
        return check_password_hash(stored_password, incoming_password)
    except ValueError:
        return stored_password == incoming_password


def query_all(sql, params=None):
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    cursor.execute(sql, params or ())
    rows = cursor.fetchall()
    cursor.close()
    conn.close()
    return rows


def query_one(sql, params=None):
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    cursor.execute(sql, params or ())
    row = cursor.fetchone()
    cursor.close()
    conn.close()
    return row


def execute(sql, params=None):
    conn = get_db_connection()
    cursor = conn.cursor()
    cursor.execute(sql, params or ())
    conn.commit()
    last_id = cursor.lastrowid
    cursor.close()
    conn.close()
    return last_id


def require_login():
    if "user" not in session:
        return False
    return True


def require_admin():
    if not require_login():
        return False
    return session["user"]["role"] == "admin"


def timedelta_to_timestr(t):
    """Convert a timedelta or time object from MySQL to HH:MM:SS string."""
    if isinstance(t, timedelta):
        total = int(t.total_seconds())
        return f"{total // 3600:02d}:{(total % 3600) // 60:02d}:{total % 60:02d}"
    return str(t)


def overlap_exists(station_id, booking_date, start_time, end_time, exclude_booking_id=None):
    station = query_one("SELECT total_slots FROM charging_stations WHERE id = %s", (station_id,))
    if not station:
        return True

    sql = """
        SELECT COUNT(*) AS overlap_count
        FROM bookings
        WHERE station_id = %s
          AND booking_date = %s
          AND status <> 'cancelled'
          AND start_time < %s
          AND end_time > %s
    """
    params = [station_id, booking_date, end_time, start_time]

    if exclude_booking_id is not None:
        sql += " AND id <> %s"
        params.append(exclude_booking_id)

    overlap = query_one(sql, tuple(params))
    return overlap["overlap_count"] >= station["total_slots"]


@app.route("/")
def root_page():
    frontend_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "../frontend"))
    return send_from_directory(frontend_dir, "login.html")


@app.route("/<path:path>")
def serve_frontend(path):
    frontend_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "../frontend"))
    file_path = os.path.join(frontend_dir, path)
    if os.path.exists(file_path):
        return send_from_directory(frontend_dir, path)
    return jsonify({"error": "Not found"}), 404


@app.post("/api/auth/register")
def register():
    data = request.get_json(force=True)
    name = data.get("name", "").strip()
    email = data.get("email", "").strip().lower()
    password = data.get("password", "")

    if not name or not email or not password:
        return jsonify({"error": "name, email and password are required"}), 400

    existing = query_one("SELECT id FROM users WHERE email = %s", (email,))
    if existing:
        return jsonify({"error": "Email already registered"}), 400

    hashed = generate_password_hash(password)
    user_id = execute(
        "INSERT INTO users (name, email, password, role) VALUES (%s, %s, %s, 'user')",
        (name, email, hashed),
    )
    return jsonify({"message": "Registered successfully", "user_id": user_id}), 201


@app.post("/api/auth/login")
def login():
    data = request.get_json(force=True)
    email = data.get("email", "").strip().lower()
    password = data.get("password", "")

    user = query_one(
        "SELECT id, name, email, password, role FROM users WHERE email = %s",
        (email,),
    )
    if not user or not verify_password(user["password"], password):
        return jsonify({"error": "Invalid email or password"}), 401

    session["user"] = {
        "id": user["id"],
        "name": user["name"],
        "email": user["email"],
        "role": user["role"],
    }
    return jsonify({"message": "Login successful", "user": session["user"]})


@app.post("/api/auth/logout")
def logout():
    session.clear()
    return jsonify({"message": "Logged out"})


@app.get("/api/auth/me")
def me():
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401
    return jsonify(session["user"])


@app.get("/api/stations")
def get_stations():
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401
    stations = query_all("SELECT id, station_name, location, total_slots FROM charging_stations ORDER BY id DESC")
    return jsonify(stations)


@app.post("/api/stations")
def add_station():
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    data = request.get_json(force=True)
    station_name = data.get("station_name", "").strip()
    location = data.get("location", "").strip()
    total_slots = int(data.get("total_slots", 0))

    if not station_name or not location or total_slots <= 0:
        return jsonify({"error": "station_name, location and valid total_slots are required"}), 400

    station_id = execute(
        "INSERT INTO charging_stations (station_name, location, total_slots) VALUES (%s, %s, %s)",
        (station_name, location, total_slots),
    )
    return jsonify({"message": "Station added", "id": station_id}), 201


@app.put("/api/stations/<int:station_id>")
def update_station(station_id):
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    data = request.get_json(force=True)
    station_name = data.get("station_name", "").strip()
    location = data.get("location", "").strip()
    total_slots = int(data.get("total_slots", 0))

    if not station_name or not location or total_slots <= 0:
        return jsonify({"error": "station_name, location and valid total_slots are required"}), 400

    execute(
        "UPDATE charging_stations SET station_name = %s, location = %s, total_slots = %s WHERE id = %s",
        (station_name, location, total_slots, station_id),
    )
    return jsonify({"message": "Station updated"})


@app.delete("/api/stations/<int:station_id>")
def delete_station(station_id):
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403
    execute("DELETE FROM charging_stations WHERE id = %s", (station_id,))
    return jsonify({"message": "Station deleted"})


@app.get("/api/stations/<int:station_id>/availability")
def station_availability(station_id):
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401

    date_str = request.args.get("date")
    if not date_str:
        return jsonify({"error": "date query param required"}), 400

    try:
        booking_date = datetime.strptime(date_str, "%Y-%m-%d").date()
    except ValueError:
        return jsonify({"error": "Invalid date format. Use YYYY-MM-DD"}), 400

    station = query_one("SELECT id, total_slots FROM charging_stations WHERE id = %s", (station_id,))
    if not station:
        return jsonify({"error": "Station not found"}), 404

    rows = query_all(
        """
        SELECT start_time, end_time
        FROM bookings
        WHERE station_id = %s AND booking_date = %s AND status <> 'cancelled'
        """,
        (station_id, booking_date),
    )

    def to_datetime(booking_date, t):
        """MySQL TIME columns arrive as timedelta or time objects."""
        if isinstance(t, timedelta):
            total_seconds = int(t.total_seconds())
            from datetime import time as dt_time
            t = dt_time(total_seconds // 3600, (total_seconds % 3600) // 60, total_seconds % 60)
        return datetime.combine(booking_date, t)

    slots = []
    base = datetime.combine(booking_date, datetime.strptime("06:00", "%H:%M").time())
    for hour in range(16):
        start = base + timedelta(hours=hour)
        end = start + timedelta(hours=1)
        overlap_count = 0
        for row in rows:
            row_start = to_datetime(booking_date, row["start_time"])
            row_end = to_datetime(booking_date, row["end_time"])
            if row_start < end and row_end > start:
                overlap_count += 1
        available = overlap_count < station["total_slots"]
        slots.append(
            {
                "start_time": start.strftime("%H:%M:%S"),
                "end_time": end.strftime("%H:%M:%S"),
                "available": available,
            }
        )

    return jsonify(slots)


@app.post("/api/bookings")
def create_booking():
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401
    if session["user"]["role"] != "user":
        return jsonify({"error": "Only users can create bookings"}), 403

    data = request.get_json(force=True)
    station_id = data.get("station_id")
    booking_date = data.get("booking_date")
    start_time = data.get("start_time")
    end_time = data.get("end_time")

    if not station_id or not booking_date or not start_time or not end_time:
        return jsonify({"error": "station_id, booking_date, start_time, end_time required"}), 400

    if start_time >= end_time:
        return jsonify({"error": "start_time must be less than end_time"}), 400

    if overlap_exists(station_id, booking_date, start_time, end_time):
        return jsonify({"error": "Time slot is fully booked for this station"}), 409

    booking_id = execute(
        """
        INSERT INTO bookings (user_id, station_id, booking_date, start_time, end_time, status)
        VALUES (%s, %s, %s, %s, %s, 'booked')
        """,
        (session["user"]["id"], station_id, booking_date, start_time, end_time),
    )
    return jsonify({"message": "Booking created", "id": booking_id}), 201


@app.get("/api/bookings/me")
def my_bookings():
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401
    if session["user"]["role"] != "user":
        return jsonify({"error": "Only users can view this"}), 403

    rows = query_all(
        """
        SELECT b.id, s.station_name, s.location, b.booking_date, b.start_time, b.end_time, b.status
        FROM bookings b
        JOIN charging_stations s ON s.id = b.station_id
        WHERE b.user_id = %s
        ORDER BY b.booking_date DESC, b.start_time DESC
        """,
        (session["user"]["id"],),
    )
    for row in rows:
        row["start_time"] = timedelta_to_timestr(row["start_time"])
        row["end_time"] = timedelta_to_timestr(row["end_time"])
    return jsonify(rows)


@app.put("/api/bookings/<int:booking_id>/cancel")
def cancel_booking(booking_id):
    if not require_login():
        return jsonify({"error": "Unauthorized"}), 401

    booking = query_one("SELECT id, user_id, status FROM bookings WHERE id = %s", (booking_id,))
    if not booking:
        return jsonify({"error": "Booking not found"}), 404

    is_admin = session["user"]["role"] == "admin"
    is_owner = booking["user_id"] == session["user"]["id"]

    if not (is_admin or is_owner):
        return jsonify({"error": "Forbidden"}), 403

    execute("UPDATE bookings SET status = 'cancelled' WHERE id = %s", (booking_id,))
    return jsonify({"message": "Booking cancelled"})


@app.get("/api/admin/bookings")
def all_bookings():
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    rows = query_all(
        """
        SELECT b.id, u.name AS user_name, u.email, s.station_name, s.location,
               b.booking_date, b.start_time, b.end_time, b.status
        FROM bookings b
        JOIN users u ON u.id = b.user_id
        JOIN charging_stations s ON s.id = b.station_id
        ORDER BY b.booking_date DESC, b.start_time DESC
        """
    )
    for row in rows:
        row["start_time"] = timedelta_to_timestr(row["start_time"])
        row["end_time"] = timedelta_to_timestr(row["end_time"])
    return jsonify(rows)


@app.put("/api/admin/bookings/<int:booking_id>/approve")
def approve_booking(booking_id):
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403
    execute("UPDATE bookings SET status = 'booked' WHERE id = %s", (booking_id,))
    return jsonify({"message": "Booking approved"})


@app.put("/api/admin/bookings/<int:booking_id>/status")
def update_booking_status(booking_id):
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    data = request.get_json(force=True)
    status = data.get("status")
    if status not in ("booked", "completed", "cancelled"):
        return jsonify({"error": "Invalid status"}), 400

    execute("UPDATE bookings SET status = %s WHERE id = %s", (status, booking_id))
    return jsonify({"message": "Booking status updated"})


@app.get("/api/admin/logs")
def get_logs():
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    rows = query_all(
        """
        SELECT cl.id, cl.booking_id, cl.energy_used_kwh, cl.charging_start, cl.charging_end,
               u.name AS user_name, s.station_name
        FROM charging_logs cl
        JOIN bookings b ON b.id = cl.booking_id
        JOIN users u ON u.id = b.user_id
        JOIN charging_stations s ON s.id = b.station_id
        ORDER BY cl.charging_start DESC
        """
    )
    for row in rows:
        if isinstance(row["charging_start"], str):
            pass
        else:
            row["charging_start"] = row["charging_start"].isoformat()
        if isinstance(row["charging_end"], str):
            pass
        else:
            row["charging_end"] = row["charging_end"].isoformat()
    return jsonify(rows)


@app.get("/api/admin/dashboard")
def admin_dashboard():
    if not require_admin():
        return jsonify({"error": "Admin only"}), 403

    totals = {
        "total_bookings": query_one("SELECT COUNT(*) AS c FROM bookings")["c"],
        "active_stations": query_one("SELECT COUNT(*) AS c FROM charging_stations WHERE total_slots > 0")["c"],
        "total_energy_used": float(query_one("SELECT COALESCE(SUM(energy_used_kwh), 0) AS e FROM charging_logs")["e"]),
    }
    return jsonify(totals)


if __name__ == "__main__":
    app.run(debug=True, port=int(os.getenv("PORT", "5000")))
