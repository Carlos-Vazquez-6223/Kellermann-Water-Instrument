# Settings for the sensors. Loads and saves the calibration file (config/calibration.json).
import json
import math
from pathlib import Path

# default number used to change conductivity into ppm
TDS_CONVERSION_FACTOR = 0.5
# where the calibration file is saved
SETTINGS_PATH = Path(__file__).resolve().parent / "config" / "calibration.json"

# turns value into a float, gives back fallback if it isn't a proper number
def number(value, fallback):
    try:
        number_value = float(value)
    except (TypeError, ValueError):
        return fallback
    if math.isfinite(number_value):
        return number_value
    return fallback

# the settings used when there is no calibration file yet
def default_settings():
    # starting guess: 2.745 V is pH 0 and 0.265 V is pH 14 (straight line between them)
    ph_slope = 14.0 / (0.265 - 2.745)
    return {
        "temperature": {"offset_c": 0.0},
        "ph": {
            "slope": ph_slope,
            "intercept": -ph_slope * 2.745,
            "offset": 0.0,
        },
        "orp": {
            "zero_voltage": 1.5,
            "mv_per_volt": 1000.0,
            "offset_mv": 0.0,
        },
        "tds": {
            "factor": 1.0,
            "offset_ppm": 0.0,
            "temperature_compensation": True,
            "conversion_factor": TDS_CONVERSION_FACTOR,
        },
    }

# loads the calibration file, anything missing gets the default value
def sensor_settings():
    settings = default_settings()
    try:
        raw = json.loads(SETTINGS_PATH.read_text())
    except Exception:
        # no file or a broken file, so just use the defaults
        return settings
 
    # the file has to be a JSON object (like {...})
    if not isinstance(raw, dict):
        return settings
 
    # copy the saved values over the defaults
    for section in ("temperature", "ph", "orp", "tds"):
        if isinstance(raw.get(section), dict):
            settings[section].update(raw[section])
 
    # check that every value is a real number, if not go back to the default
    settings["temperature"]["offset_c"] = number(settings["temperature"].get("offset_c"), 0.0)
    settings["ph"]["slope"] = number(settings["ph"].get("slope"), default_settings()["ph"]["slope"])
    settings["ph"]["intercept"] = number(settings["ph"].get("intercept"), default_settings()["ph"]["intercept"])
    settings["ph"]["offset"] = number(settings["ph"].get("offset"), 0.0)
    settings["orp"]["zero_voltage"] = number(settings["orp"].get("zero_voltage"), 1.5)
    settings["orp"]["mv_per_volt"] = number(settings["orp"].get("mv_per_volt"), 1000.0)
    settings["orp"]["offset_mv"] = number(settings["orp"].get("offset_mv"), 0.0)
    settings["tds"]["factor"] = number(settings["tds"].get("factor"), 1.0)
    settings["tds"]["offset_ppm"] = number(settings["tds"].get("offset_ppm"), 0.0)
    settings["tds"]["temperature_compensation"] = bool(settings["tds"].get("temperature_compensation", True))
    settings["tds"]["conversion_factor"] = number(settings["tds"].get("conversion_factor"), TDS_CONVERSION_FACTOR)
    return settings

# the file path and current settings as text, for showing on screen
def settings_status():
    return {
        "path": str(SETTINGS_PATH),
        "json": json.dumps(sensor_settings(), indent=2),
    }

# checks that the text is valid JSON and saves it.
# returns '' if it worked, or an error message if it didn't
def save_calibration(json_str):
    try:
        data = json.loads(json_str)
    except json.JSONDecodeError as e:
        return f"Invalid JSON: {e}"
    if not isinstance(data, dict):
        return "Calibration must be a JSON object"
    try:
        SETTINGS_PATH.write_text(json.dumps(data, indent=2))
    except OSError as e:
        return f"Could not write file: {e}"
    return ""

# saves the settings dict into the calibration file
def _write_settings(settings):
    SETTINGS_PATH.write_text(json.dumps(settings, indent=2))
