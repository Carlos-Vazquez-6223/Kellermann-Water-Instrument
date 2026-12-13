# settlements.py
# Description:
#   File for database construction and searching, allowing settlements to be added
#   into the database and to be searched for later.

"""App-writable master list of settlements and their locations, used to
populate the picker on the Measure screen (see main.py's settlementNames /
locationsForSettlement / addSettlement / addLocation slots).

This is deliberately separate from database.py's distinct_settlements() /
distinct_locations(), which only surface settlements/locations that already
have readings. A settlement can exist here — and show up in the Measure
picker — before it has ever been tested.

Stored as config/settlements.json:
    {
        "Rio Verde": ["Well 1", "Well 2", "River crossing"],
        "Santa Ana": ["Main well"]
    }
"""

import json
from pathlib import Path

# config/settlements.json, resolved relative to this file so it works no
# matter what directory the app is launched from.
SETTLEMENTS_PATH = Path(__file__).resolve().parent / "config" / "settlements.json"


def load():
    """Return the settlement -> [locations] mapping. Missing or corrupt
    file both quietly resolve to an empty mapping — this list is additive
    and the app should keep working even before it's ever been written."""
    try:
        raw = json.loads(SETTLEMENTS_PATH.read_text())
        if isinstance(raw, dict):
            return raw
    except Exception:
        # File doesn't exist yet, or isn't valid JSON — treat both the same
        # as "no settlements saved yet" rather than crashing the app.
        pass
    return {}


def save(data):
    # Ensure config/ exists before writing (first run won't have it yet).
    SETTLEMENTS_PATH.parent.mkdir(parents=True, exist_ok=True)
    SETTLEMENTS_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def settlement_names(data=None):
    """Alphabetical (case-insensitive) list of settlement names, for the
    Measure screen's settlement picker. `data` can be passed in to reuse
    an already-loaded mapping instead of hitting disk again."""
    data = data if data is not None else load()
    return sorted(data.keys(), key=str.casefold)


def locations_for(settlement, data=None):
    """Alphabetical (case-insensitive) list of locations under one
    settlement, for the Measure screen's location picker. Unknown
    settlement -> empty list rather than an error."""
    data = data if data is not None else load()
    key = _find_key(data, settlement)
    if key is None:
        return []
    return sorted(data[key], key=str.casefold)


def add_settlement(name):
    """Add a settlement if it doesn't already exist (trimmed, case-insensitive
    match against existing entries). Returns the canonical (as-stored) name —
    either the newly saved name, or the existing entry's original casing if
    it was already present."""
    name = (name or "").strip()
    if not name:
        raise ValueError("Settlement name cannot be empty")

    data = load()
    existing = _find_key(data, name)
    if existing is not None:
        # Already present (maybe with different casing/whitespace) — hand
        # back the original stored name rather than creating a duplicate.
        return existing

    data[name] = []
    save(data)
    return name


def add_location(settlement, location):
    """Add a location under a settlement (creating the settlement if it
    doesn't exist yet). Trimmed, case-insensitive duplicate check on both
    the settlement key and the location name. Returns the canonical
    (settlement_name, location_name) pair as stored."""
    settlement = (settlement or "").strip()
    location = (location or "").strip()
    if not settlement:
        raise ValueError("Settlement is required")
    if not location:
        raise ValueError("Location name cannot be empty")

    data = load()
    key = _find_key(data, settlement)
    if key is None:
        # Settlement doesn't exist yet — create it on the fly rather than
        # requiring a separate add_settlement() call first.
        key = settlement
        data[key] = []

    for existing_location in data[key]:
        if existing_location.casefold() == location.casefold():
            # Location already exists under this settlement — return the
            # existing (canonically-cased) entry instead of adding a duplicate.
            return key, existing_location

    data[key].append(location)
    save(data)
    return key, location


def _find_key(data, name):
    """Case-insensitive lookup of an existing settlement key."""
    for key in data:
        if key.casefold() == name.casefold():
            return key
    return None