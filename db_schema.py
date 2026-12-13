# Sets up the database: the table, opening the file and upgrading old databases.
# Saving and reading the data is done in db_readings.py, not here.
import os
import sqlite3

# the readings table. timestamp fills itself in with the current time
SCHEMA = """
CREATE TABLE IF NOT EXISTS readings (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp   TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
    label       TEXT,
    location    TEXT,
    temp_c      REAL,
    ph          REAL,
    orp_mv      REAL,
    tds_ppm     REAL,
    conductivity_us_cm REAL
);
CREATE INDEX IF NOT EXISTS idx_readings_timestamp ON readings(timestamp);
CREATE INDEX IF NOT EXISTS idx_readings_label     ON readings(label);
"""


# opens the database file and makes sure the table is ready to use
def connect(path):
    parent = os.path.dirname(path)
    if parent:
        # make the folder (like data/) if it isn't there yet
        os.makedirs(parent, exist_ok=True)
    conn = sqlite3.connect(path)
    # this lets us get columns by name, like row['ph']
    conn.row_factory = sqlite3.Row
    # makes the table only if it doesn't exist already
    conn.executescript(SCHEMA)
    # add any columns that older databases are missing
    migrate(conn)
    conn.commit()
    return conn


# old databases don't have the conductivity column, so add it if it's missing.
# (CREATE TABLE IF NOT EXISTS only works for brand new databases)
def migrate(conn):
    # PRAGMA table_info gives one row per column, row['name'] is the column name
    existing = {row["name"] for row in conn.execute("PRAGMA table_info(readings)")}
    if "conductivity_us_cm" not in existing:
        conn.execute("ALTER TABLE readings ADD COLUMN conductivity_us_cm REAL")
