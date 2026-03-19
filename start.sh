#!/usr/bin/env bash
set -e

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 not found. Install with: brew install python"
  exit 1
fi

if [ ! -d "$BACKEND_DIR" ]; then
  echo "backend folder not found at: $BACKEND_DIR"
  exit 1
fi

cd "$BACKEND_DIR"

if [ ! -f ".env" ]; then
  cp .env.example .env
  echo "Created backend/.env from .env.example"
  echo "Please edit backend/.env with your MySQL credentials, then run ./start.sh again."
  exit 1
fi

if [ ! -d ".venv" ]; then
  python3 -m venv .venv
fi

source .venv/bin/activate
pip install -r requirements.txt

echo "Starting EV Charging app at http://localhost:5000"
python app.py
