# database.py
# main.py uses this file to talk to the database.
# It doesn't do much itself, it just passes each call to one of these files:
#   db_schema.py   - makes the table and opens the database
#   db_readings.py - save, check and search readings
#   db_history.py  - settlements and locations for the history screen
import db_history
import db_readings
import db_schema
from db_schema import SCHEMA  # SCHEMA used to be in this file, so it is still imported here


# main.py makes one Database and uses it for all the saving and loading
class Database:
    # opens the database file (and creates it if it isn't there yet)
    def __init__(self, path="data/readings.db"):
        # one connection is kept and every method below uses it
        self._conn = db_schema.connect(path)

    # saves a new reading, the time is set automatically
    def insert(self, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm=None):
        return db_readings.insert(
            self._conn, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm
        )

    # saves a reading with a time we give it (used when importing a CSV)
    def insert_with_timestamp(self, timestamp, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm=None):
        return db_readings.insert_with_timestamp(
            self._conn, timestamp, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm
        )

    # True if this reading is already saved (used to skip duplicates when importing)
    def exists(self, timestamp, temp_c, ph, orp_mv, tds_ppm):
        return db_readings.exists(self._conn, timestamp, temp_c, ph, orp_mv, tds_ppm)

    # all readings, newest first
    def get_all(self):
        return db_readings.get_all(self._conn)

    # readings where the settlement or location matches the text
    def search(self, query):
        return db_readings.search(self._conn, query)

    # list of settlements that have readings
    def distinct_settlements(self):
        return db_history.distinct_settlements(self._conn)

    # list of locations inside one settlement
    def distinct_locations(self, settlement):
        return db_history.distinct_locations(self._conn, settlement)

    # readings for one settlement + location
    def readings_for(self, settlement, location):
        return db_history.readings_for(self._conn, settlement, location)

    # closes the database
    def close(self):
        self._conn.close()
