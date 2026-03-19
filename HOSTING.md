# EV Project Run & Hosting Guide (macOS / MacBook)

This guide explains how to run the project locally on a MacBook and how to host it publicly.

## 1) Run Locally (Quick Start)

## Prerequisites (MacBook)
- MySQL 8+
- Python 3.10+
- Command Line Tools for Xcode

Install dependencies with Homebrew:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew update
brew install python mysql
```

If you get an error like `xcode-select: note: No developer tools were found`, run:

```bash
xcode-select --install
```

## Step A: Create Database
1. Open MySQL shell.
2. Run:

```sql
SOURCE /Users/sabareeshsnair/Documents/projects/ev/schema.sql;
```

## Step B: Configure Backend
```bash
cd /Users/sabareeshsnair/Documents/projects/ev/backend
cp .env.example .env
```

Update `.env` values:
- `DB_HOST`
- `DB_PORT`
- `DB_USER`
- `DB_PASSWORD`
- `DB_NAME=ev_charging`
- `SECRET_KEY`

## Step C: Install and Start
```bash
cd /Users/sabareeshsnair/Documents/projects/ev/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python app.py
```

Or from project root (one command):

```bash
cd /Users/sabareeshsnair/Documents/projects/ev
./start.sh
```

Open:
- `http://localhost:5001`

Default seeded admin:
- Email: `admin@ev.com`
- Password: `admin123`

---

## 2) Host It Publicly (Simple Production Path)

Recommended stack:
- App hosting: Render / Railway / VPS
- Database: Managed MySQL (Railway MySQL, Aiven, PlanetScale, etc.)

On MacBook, prepare `gunicorn` locally first:

```bash
cd /Users/sabareeshsnair/Documents/projects/ev/backend
source .venv/bin/activate
pip install gunicorn
```

## Prepare for production
Use this start command from `backend` folder:

```bash
gunicorn -w 3 -b 0.0.0.0:$PORT app:app
```

If needed, install gunicorn:

```bash
pip install gunicorn
```

## Required environment variables on host
- `PORT` (provided by most platforms)
- `SECRET_KEY`
- `DB_HOST`
- `DB_PORT`
- `DB_USER`
- `DB_PASSWORD`
- `DB_NAME`

## Deployment steps (platform-agnostic)
1. Push project to GitHub.
2. Create a MySQL instance and note connection details.
3. Create a Web Service for `/backend`.
4. Set build command:

```bash
pip install -r requirements.txt
```

5. Set start command:

```bash
gunicorn -w 3 -b 0.0.0.0:$PORT app:app
```

6. Add all environment variables.
7. Import schema into hosted MySQL by running `schema.sql` once.

---

## 3) Optional: Host in Your Local Network

Run Flask so devices on same Wi-Fi can access:

```bash
cd /Users/sabareeshsnair/Documents/projects/ev/backend
source .venv/bin/activate
python -c "from app import app; app.run(host='0.0.0.0', port=5001, debug=True)"
```

Then open from another device:
- `http://YOUR_MAC_LOCAL_IP:5001`

---

## 4) Important Notes
- After first login, change admin password from the DB or add a password-change screen.
- Use a strong `SECRET_KEY` in production.
- Do not run Flask debug mode in production.

---

## 5) macOS Troubleshooting

- `python3: command not found`
	- Run: `brew install python`

- MySQL not running
	- Start: `brew services start mysql`
	- Check: `brew services list`

- MySQL login error
	- Try: `mysql -u root -p`
	- Then ensure `.env` values match your MySQL credentials.
