"""SQLite storage for the Voltix API (standard library sqlite3 only).

Tables:
    households (id, name)
    readings   (id, household_id, date, kwh)            one row per household per day
    appliances (id, household_id, name, watts, hours_per_day)
    profiles   (household_id, slots)                     optional 48-slot profile (JSON list)

Dates are stored as ISO text (YYYY-MM-DD).
"""

import json
import sqlite3

import pandas as pd

SCHEMA = """
CREATE TABLE IF NOT EXISTS households (
    id    INTEGER PRIMARY KEY AUTOINCREMENT,
    name  TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS readings (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    household_id  INTEGER NOT NULL REFERENCES households(id) ON DELETE CASCADE,
    date          TEXT NOT NULL,
    kwh           REAL NOT NULL CHECK (kwh >= 0),
    UNIQUE (household_id, date)
);
CREATE TABLE IF NOT EXISTS appliances (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    household_id   INTEGER NOT NULL REFERENCES households(id) ON DELETE CASCADE,
    name           TEXT NOT NULL,
    watts          REAL NOT NULL CHECK (watts > 0),
    hours_per_day  REAL NOT NULL CHECK (hours_per_day >= 0 AND hours_per_day <= 24)
);
CREATE TABLE IF NOT EXISTS profiles (
    household_id  INTEGER PRIMARY KEY REFERENCES households(id) ON DELETE CASCADE,
    slots         TEXT NOT NULL
);
"""


class Database:
    """Small wrapper: every method opens a connection, does its work and closes it."""

    def __init__(self, path):
        self.path = str(path)
        self._execute_script(SCHEMA)

    def _connect(self):
        connection = sqlite3.connect(self.path)
        connection.row_factory = sqlite3.Row
        connection.execute("PRAGMA foreign_keys = ON")
        return connection

    def _execute_script(self, script):
        connection = self._connect()
        try:
            connection.executescript(script)
            connection.commit()
        finally:
            connection.close()

    def _query(self, sql, parameters=(), many=False, write=False):
        connection = self._connect()
        try:
            if many:
                cursor = connection.executemany(sql, parameters)
            else:
                cursor = connection.execute(sql, parameters)
            if write:
                connection.commit()
                return cursor.lastrowid, cursor.rowcount
            return [dict(row) for row in cursor.fetchall()]
        finally:
            connection.close()

    def ping(self):
        return self._query("SELECT 1 AS ok")[0]["ok"] == 1

    # ------------------------------------------------------------ households

    def create_household(self, name):
        household_id, _ = self._query("INSERT INTO households (name) VALUES (?)", (name,), write=True)
        return {"id": household_id, "name": name}

    def get_household(self, household_id):
        rows = self._query("SELECT id, name FROM households WHERE id = ?", (household_id,))
        return rows[0] if rows else None

    def find_household_by_name(self, name):
        rows = self._query("SELECT id, name FROM households WHERE name = ? ORDER BY id LIMIT 1", (name,))
        return rows[0] if rows else None

    def list_households(self):
        return self._query("""
            SELECT h.id, h.name, COUNT(r.id) AS reading_count,
                   MIN(r.date) AS first_date, MAX(r.date) AS last_date
            FROM households h LEFT JOIN readings r ON r.household_id = h.id
            GROUP BY h.id ORDER BY h.id""")

    # ------------------------------------------------------------ readings

    def upsert_readings(self, household_id, readings):
        """Insert or replace readings given as (date "YYYY-MM-DD", kwh) pairs."""
        rows = [(household_id, date, float(kwh)) for date, kwh in readings]
        self._query("""
            INSERT INTO readings (household_id, date, kwh) VALUES (?, ?, ?)
            ON CONFLICT (household_id, date) DO UPDATE SET kwh = excluded.kwh""", rows, many=True, write=True)
        return len(rows)

    def reading_count(self, household_id):
        return self._query("SELECT COUNT(*) AS n FROM readings WHERE household_id = ?", (household_id,))[0]["n"]

    def list_readings(self, household_id, month=None):
        """Readings as [{"date", "kwh"}] in date order, optionally only one month ("YYYY-MM")."""
        if month:
            return self._query("SELECT date, kwh FROM readings WHERE household_id = ? AND substr(date, 1, 7) = ? "
                               "ORDER BY date", (household_id, month))
        return self._query("SELECT date, kwh FROM readings WHERE household_id = ? ORDER BY date", (household_id,))

    def delete_reading(self, household_id, date):
        """Delete one day's reading. Returns True when a reading was deleted."""
        _, count = self._query("DELETE FROM readings WHERE household_id = ? AND date = ?",
                               (household_id, date), write=True)
        return count > 0

    def readings_series(self, household_id):
        """All readings of a household as a pandas Series of kWh indexed by date (sorted)."""
        rows = self._query("SELECT date, kwh FROM readings WHERE household_id = ? ORDER BY date", (household_id,))
        index = pd.DatetimeIndex([row["date"] for row in rows])
        return pd.Series([row["kwh"] for row in rows], index=index, dtype=float)

    # ------------------------------------------------------------ appliances

    def add_appliance(self, household_id, name, watts, hours_per_day):
        appliance_id, _ = self._query(
            "INSERT INTO appliances (household_id, name, watts, hours_per_day) VALUES (?, ?, ?, ?)",
            (household_id, name, watts, hours_per_day), write=True)
        return {"id": appliance_id, "name": name, "watts": watts, "hours_per_day": hours_per_day}

    def list_appliances(self, household_id):
        return self._query(
            "SELECT id, name, watts, hours_per_day FROM appliances WHERE household_id = ? ORDER BY id",
            (household_id,))

    def delete_appliance(self, household_id, appliance_id):
        """Delete one appliance. Returns True when an appliance was deleted."""
        _, count = self._query("DELETE FROM appliances WHERE household_id = ? AND id = ?",
                               (household_id, appliance_id), write=True)
        return count > 0

    # ------------------------------------------------------------ profile

    def set_profile(self, household_id, slots):
        self._query("""
            INSERT INTO profiles (household_id, slots) VALUES (?, ?)
            ON CONFLICT (household_id) DO UPDATE SET slots = excluded.slots""",
            (household_id, json.dumps([float(value) for value in slots])), write=True)

    def get_profile(self, household_id):
        rows = self._query("SELECT slots FROM profiles WHERE household_id = ?", (household_id,))
        return json.loads(rows[0]["slots"]) if rows else None
