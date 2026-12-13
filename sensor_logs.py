# Keeps a log of every calibration (who, where, when) in config/calibration_log.json.
import json
from datetime import datetime
from pathlib import Path

# where the log is saved
LOG_PATH = Path(__file__).resolve().parent / "config" / "calibration_log.json"
# nicer names to show on screen
SENSOR_DISPLAY_NAMES = {
    "temperature": "Temperature",
    "ph": "pH",
    "orp": "ORP",
    "tds": "TDS",
}

# reads the log file, gives an empty list if the file is missing or broken
def _read_log():
    try:
        return json.loads(LOG_PATH.read_text())
    except Exception:
        return []

# saves the whole log to the file (makes the config folder if needed)
def _write_log(entries):
    LOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    LOG_PATH.write_text(json.dumps(entries, indent=2))

# adds one calibration to the log. session_id is the same for every sensor calibrated in one go
# (like 'Calibrate All') so they can be shown together as one entry
def add_log_entry(session_id, operator, settlement, location, sensor, pre_calibration, post_calibration, true_values):
    entries = _read_log()
    entries.append({
        "session_id": session_id,
        "timestamp": datetime.now().isoformat(timespec="seconds"),
        "operator": operator,
        "settlement": settlement,
        "location": location,
        "sensor": sensor,
        "sensor_display": SENSOR_DISPLAY_NAMES.get(sensor, sensor),
        "pre_calibration": pre_calibration,
        "post_calibration": post_calibration,
        "true_values": true_values,
    })
    _write_log(entries)

# every log entry, newest first
def get_log_entries():
    entries = _read_log()
    return sorted(entries, key=lambda e: e.get("timestamp", ""), reverse=True)

# log entries grouped by session_id, newest first.
# 'Calibrate All' shows up as 1 session instead of 4 separate entries
def get_log_sessions():
    entries = _read_log()
    sessions = {}
    for e in entries:
        # old entries don't have a session_id, so make one from the time and sensor
        sid = e.get("session_id") or (e.get("timestamp", "") + "_" + e.get("sensor", ""))
        # first time we see this session, so make a new one
        if sid not in sessions:
            sessions[sid] = {
                "session_id": sid,
                "timestamp": e.get("timestamp", ""),
                "operator": e.get("operator", ""),
                "settlement": e.get("settlement", ""),
                "location": e.get("location", ""),
                "sensors": [],
                "entries": [],
            }
        session = sessions[sid]
        session["sensors"].append(e.get("sensor_display", e.get("sensor", "")))
        session["entries"].append(e)
        # keep the earliest time of the session
        if e.get("timestamp", "") < session["timestamp"]:
            session["timestamp"] = e.get("timestamp", "")

    result = list(sessions.values())
    # newest session first
    result.sort(key=lambda s: s["timestamp"], reverse=True)
    return result
