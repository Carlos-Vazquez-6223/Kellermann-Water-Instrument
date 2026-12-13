# Used by the History screen to browse by settlement and location.
# These only show places that have at least one reading.
# The settlements.json list (see settlements.py) also has places with no readings yet,
# and that list is the one used on the Measure screen.


# each settlement with how many readings it has and the latest time, A to Z
def distinct_settlements(conn):
    # GROUP BY puts the rows of the same settlement together so COUNT and MAX work for each one
    # (Alpha and alpha count as the same settlement)
    cur = conn.execute(
        "SELECT label, COUNT(*) AS count, MAX(timestamp) AS latest "
        "FROM readings WHERE label IS NOT NULL AND label != '' "
        "GROUP BY label COLLATE NOCASE "
        "ORDER BY label COLLATE NOCASE ASC"
    )
    return [dict(r) for r in cur.fetchall()]


# same thing but for the locations inside one settlement
def distinct_locations(conn, settlement):
    # only the rows of this settlement, then group by location
    cur = conn.execute(
        "SELECT location, COUNT(*) AS count, MAX(timestamp) AS latest "
        "FROM readings WHERE label = ? COLLATE NOCASE "
        "AND location IS NOT NULL AND location != '' "
        "GROUP BY location COLLATE NOCASE "
        "ORDER BY location COLLATE NOCASE ASC",
        (settlement,),
    )
    return [dict(r) for r in cur.fetchall()]


# all readings for one settlement and location, newest first
def readings_for(conn, settlement, location):
    cur = conn.execute(
        "SELECT id, timestamp, label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm "
        "FROM readings WHERE label = ? COLLATE NOCASE AND location = ? COLLATE NOCASE "
        "ORDER BY id DESC",
        (settlement, location),
    )
    return [dict(r) for r in cur.fetchall()]
