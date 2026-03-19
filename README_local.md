# EV Charging Scheduling Web Application

A simple EV charging slot scheduling system with **User** and **Admin** roles.

## Tech Stack
- Frontend: HTML, CSS, JavaScript
- Backend: Python Flask
- Database: MySQL

## Project Structure
```
ev/
├── backend/
│   ├── app.py
│   ├── db.py
│   ├── requirements.txt
│   └── .env.example
├── frontend/
│   ├── login.html
│   ├── register.html
│   ├── user-dashboard.html
│   ├── admin-panel.html
│   ├── app.js
│   └── style.css
├── schema.sql
└── README.md
```

## Database (Less than 5 tables)
This app uses exactly 4 MySQL tables:
1. `users`
2. `charging_stations`
3. `bookings`
4. `charging_logs`

## Setup & Run

### 1) Create MySQL schema
Run:
```sql
SOURCE /absolute/path/to/ev/schema.sql;
```

### 2) Configure backend environment
From `backend/`, create `.env` from `.env.example` and set values:
```bash
cp .env.example .env
```

### 3) Install Python dependencies
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

### 4) Start Flask server
```bash
python app.py
```
App runs on `http://localhost:5000`

## Default Admin Login
- Email: `admin@ev.com`
- Password: `admin123`

## Key Features

### User
- Register and login
- View charging stations
- View available hourly time slots by date
- Book charging slots
- Cancel bookings
- View booking history

### Admin
- Login
- Add/Edit/Delete charging stations
- View all bookings
- Approve or cancel bookings
- Mark bookings completed
- View charging usage logs
- Dashboard metrics:
  - total bookings
  - active stations
  - total energy used

## Core REST APIs

### Auth
- `POST /api/auth/register`
- `POST /api/auth/login`
- `POST /api/auth/logout`
- `GET /api/auth/me`

### Stations
- `GET /api/stations`
- `POST /api/stations` (admin)
- `PUT /api/stations/:id` (admin)
- `DELETE /api/stations/:id` (admin)
- `GET /api/stations/:id/availability?date=YYYY-MM-DD`

### Bookings
- `POST /api/bookings` (user)
- `GET /api/bookings/me` (user)
- `PUT /api/bookings/:id/cancel`
- `GET /api/admin/bookings` (admin)
- `PUT /api/admin/bookings/:id/approve` (admin)
- `PUT /api/admin/bookings/:id/status` (admin)

### Logs & Dashboard
- `GET /api/admin/logs` (admin)
- `GET /api/admin/dashboard` (admin)

## Constraint Handling
- Double booking prevention is enforced in backend by checking overlapping bookings for the same station/date and allowing up to station `total_slots` capacity.
- Foreign keys are included in `schema.sql` for referential integrity.
