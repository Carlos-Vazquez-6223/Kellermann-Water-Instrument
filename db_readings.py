# Saving and finding readings.
# Every function here gets the open database connection (conn) as the first argument.


# saves a new reading, time is set automatically. returns the new id
def insert(conn, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm=None):
    # the ? are filled in by the values at the bottom, safer than putting the values into the text
    cur = conn.execute(
        "INSERT INTO readings (label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
        (label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm),
    )
    # commit = really write it to the file
    conn.commit()
    # the id of the row we just added
    return cur.lastrowid


# same as insert but we give the time ourselves (used for CSV import)
def insert_with_timestamp(conn, timestamp, temp_c, ph, orp_mv, tds_ppm, label, location, conductivity_us_cm=None):
    cur = conn.execute(
        "INSERT INTO readings (timestamp, label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (timestamp, label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm),
    )
    conn.commit()
    return cur.lastrowid


# checks if a reading with the same time and values is already saved
def exists(conn, timestamp, temp_c, ph, orp_mv, tds_ppm):
    # IFNULL changes an empty (None) value to '' so two empty values count as equal
    # LIMIT 1 because we only need to know if there is at least one match
    cur = conn.execute(
        "SELECT 1 FROM readings WHERE timestamp = ? "
        "AND IFNULL(temp_c,'')  = IFNULL(?, '') "
        "AND IFNULL(ph,'')      = IFNULL(?, '') "
        "AND IFNULL(orp_mv,'')  = IFNULL(?, '') "
        "AND IFNULL(tds_ppm,'') = IFNULL(?, '') "
        "LIMIT 1",
        (timestamp, temp_c, ph, orp_mv, tds_ppm),
    )
    return cur.fetchone() is not None


# all readings, newest first
def get_all(conn):
    cur = conn.execute(
        "SELECT id, timestamp, label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm "
        "FROM readings ORDER BY id DESC"
    )
    return [dict(r) for r in cur.fetchall()]


# readings where settlement or location contains the text (capital letters don't matter)
def search(conn, query):
    # no text typed means show everything
    if not query:
        return get_all(conn)
    # % means 'anything', so %well% matches 'Old well 2'
    like = f"%{query}%"
    # COLLATE NOCASE makes it ignore capital letters
    cur = conn.execute(
        "SELECT id, timestamp, label, location, temp_c, ph, orp_mv, tds_ppm, conductivity_us_cm "
        "FROM readings "
        "WHERE label LIKE ? COLLATE NOCASE OR location LIKE ? COLLATE NOCASE "
        "ORDER BY id DESC",
        (like, like),
    )
    return [dict(r) for r in cur.fetchall()]
