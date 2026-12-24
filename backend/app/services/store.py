"""Durable metadata only: never persist raw messages, credentials or URL queries."""
import json
import sqlite3
import time
import uuid
from pathlib import Path
from app.config import settings
from app.services.url_normalize import registered_domain_of

DB_PATH = Path(settings.BASE_DIR) / "data" / "satark.db"


def connect():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(DB_PATH), timeout=10)
    conn.row_factory = sqlite3.Row
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS scans (
            id TEXT PRIMARY KEY, verdict TEXT NOT NULL, domain TEXT, created REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS reports (
            id TEXT PRIMARY KEY, scan_id TEXT NOT NULL, kind TEXT NOT NULL,
            created REAL NOT NULL, domain TEXT, UNIQUE(scan_id,kind)
        );
        CREATE TABLE IF NOT EXISTS blocklist (domain TEXT PRIMARY KEY, entry TEXT NOT NULL);
    """)
    if "domain" not in {row[1] for row in conn.execute("PRAGMA table_info(reports)")}:
        conn.execute("ALTER TABLE reports ADD COLUMN domain TEXT")
    return conn


def remember_scan(scan_id, verdict, target=None):
    domain = registered_domain_of(target) if target else None
    with connect() as conn:
        conn.execute("INSERT OR REPLACE INTO scans VALUES (?,?,?,?)", (scan_id, verdict, domain, time.time()))
        conn.execute("DELETE FROM scans WHERE created < ?", (time.time() - 86400,))


def get_scan(scan_id):
    with connect() as conn:
        row = conn.execute("SELECT * FROM scans WHERE id=? AND created>?", (scan_id, time.time() - 86400)).fetchone()
    return dict(row) if row else None


def submit_report(scan_id, kind):
    with connect() as conn:
        scan=conn.execute("SELECT domain FROM scans WHERE id=?",(scan_id,)).fetchone()
        conn.execute("INSERT OR IGNORE INTO reports (id,scan_id,kind,created,domain) VALUES (?,?,?,?,?)", (f"rep_{uuid.uuid4().hex}", scan_id, kind, time.time(),scan["domain"] if scan else None))
        row = conn.execute("SELECT id FROM reports WHERE scan_id=? AND kind=?", (scan_id, kind)).fetchone()
    return row["id"]


def read_blocklist(domain):
    with connect() as conn:
        row = conn.execute("SELECT entry FROM blocklist WHERE domain=?", (domain,)).fetchone()
    return json.loads(row["entry"]) if row else None


def save_blocklist(domain, entry):
    with connect() as conn:
        conn.execute("INSERT OR REPLACE INTO blocklist VALUES (?,?)", (domain, json.dumps(entry)))
