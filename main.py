# main.py
# Description:
#   Code handling the UI/UX interfacing meant to help non-technical users interact with
#   the instrument. 

import random
import sys
import os
import site
import platform
import subprocess
import uuid
from pathlib import Path


# Force Qt Quick Controls to the simple "Basic" style rather than a
# platform-native style, so the UI looks/behaves consistently across
# Raspberry Pi (touchscreen) and desktop dev machines.
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")


def setup_windows_qt_paths():
    """On Windows dev machines, PySide6's bundled Qt DLLs/QML modules
    aren't always found automatically — locate the installed PySide6
    package and add its folders to the DLL search path / QML import path
    before Qt is imported. No-op on Linux (the Raspberry Pi target), where
    this isn't needed."""
    if os.name != "nt":
        return

    for package_dir in site.getsitepackages():
        pyside_dir = Path(package_dir) / "PySide6"
        if pyside_dir.exists():
            os.add_dll_directory(str(pyside_dir))
            os.environ["PATH"] = str(pyside_dir) + os.pathsep + os.environ.get("PATH", "")
            os.environ.setdefault("QML2_IMPORT_PATH", str(pyside_dir / "qml"))
            return


setup_windows_qt_paths()

from PySide6.QtCore import QObject, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

from database import Database
import export
import sensors
import settlements


class Backend(QObject):
    """The QML frontend's single point of contact with Python. Every method
    the QML UI calls into is exposed here as a @Slot; QML never talks to
    database.py / sensors.py / export.py / settlements.py directly."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self._db = Database()
        # Most-recent live reading from each sensor, kept here so
        # saveReading() can persist "whatever the Measure screen is
        # currently showing" without QML having to pass the values back.
        self._temp = -1.0
        self._ph = 0.0
        self._orp = 0.0
        self._tds = 0.0
        self._conductivity = 0.0
        # Use fake/simulated sensor data instead of real hardware when
        # explicitly requested, or automatically on any non-Linux dev
        # machine (Windows/macOS) where the real GPIO/I2C hardware doesn't exist.
        self._mock_sensors = os.environ.get("KELLERMANN_MOCK_SENSORS") == "1" or platform.system() != "Linux"
        self._ph_points = []  # accumulates (voltage, known_ph) during a 3-point pH calibration
        # Operator/settlement/location entered once at the start of a
        # calibration run (see startCalibrationSession), applied to every
        # sensor calibrated during that run.
        self._session_operator = ""
        self._session_settlement = ""
        self._session_location = ""
        self._session_id = ""
        self._seed_settlements_from_history()

    def _seed_settlements_from_history(self):
        """One-time migration: if settlements.json doesn't exist yet, seed
        it from whatever settlement/location names are already sitting in
        the readings table, so pre-existing free-typed entries still show
        up in the new picker instead of disappearing."""
        if settlements.SETTLEMENTS_PATH.exists():
            return
        seed = {}
        for row in self._db.distinct_settlements():
            name = row["label"]
            seed[name] = [loc["location"] for loc in self._db.distinct_locations(name)]
        if seed:
            settlements.save(seed)

    # ------------------------------------------------------------------
    # Measure screen — normal (calibrated) live readings.
    # Each of these both stores the value on self (so saveReading() can
    # persist it later) and returns it directly for immediate display.
    # ------------------------------------------------------------------

    @Slot(result=float)
    def takeTempReading(self):
        self._temp = self._read_sensor(sensors.read_temperature, self._mock_temp)
        return self._temp

    @Slot(result=float)
    def takePhReading(self):
        self._ph = self._read_sensor(sensors.read_ph, self._mock_ph)
        return self._ph

    @Slot(result=float)
    def takeOrpReading(self):
        self._orp = self._read_sensor(sensors.read_orp, self._mock_orp)
        return self._orp

    @Slot(result=float)
    def takeTdsReading(self):
        # TDS is temperature-compensated, so use whatever temperature
        # reading is on hand; fall back to a 25°C assumption if the
        # temperature sensor hasn't been read yet this session.
        temperature = self._temp if self._temp != -1.0 else 25.0
        if self._mock_sensors:
            self._tds, self._conductivity = self._mock_tds_with_conductivity(temperature)
        else:
            try:
                self._tds, self._conductivity = sensors.read_tds_with_conductivity(temperature_c=temperature)
            except Exception:
                self._tds, self._conductivity = -1.0, -1.0
        return self._tds

    @Slot(result=float)
    def lastConductivity(self):
        """Conductivity computed alongside the most recent TDS reading —
        exposed separately since QML's takeTdsReading() call site only
        gets one return value (the TDS ppm)."""
        return self._conductivity

    # ------------------------------------------------------------------
    # Guided calibration — internal raw-reading helpers.
    # These never touch QML directly: the frontend only ever asks for a
    # "current" calibrated reading or hands over a known reference value
    # to lock in. Reading the ADC / temperature sensor stays entirely
    # inside the backend so the UI layer has no concept of "raw" data.
    # ------------------------------------------------------------------

    def _read_temp_c(self):
        if self._mock_sensors:
            # Return a plausible temperature reading in °C, with a small random variation each time so the UI doesn't look frozen. The
            # range is deliberately narrower than the full 10-25°C range of _mock_temp() to avoid confusing the user during calibration
            return round(20.0 + random.uniform(-0.3, 0.3), 1)
        return sensors.read_raw_temperature()

    def _read_voltage(self, channel):
        if self._mock_sensors:
            # Rough voltage ranges chosen to make mocked calibration flows
            # behave plausibly per-channel (pH ~1.2-1.8V, ORP ~1.5-2.8V,
            # TDS ~0.5-1.5V), rather than one generic range for all three.
            ranges = {0: (1.5, 2.8), 1: (1.2, 1.8), 3: (0.5, 1.5)}
            lo, hi = ranges.get(channel, (0.5, 2.5))
            return round(random.uniform(lo, hi), 4)
        return sensors.read_raw_voltage(channel)

    # ------------------------------------------------------------------
    # Guided calibration — current actual reading (raw value run through
    # whatever calibration is already saved), so the user can see how
    # accurate the instrument's existing calibration is before they
    # overwrite it.
    # ------------------------------------------------------------------

    @Slot(result=float)
    def currentTemperature(self):
        try:
            raw = self._read_temp_c()
            settings = sensors.sensor_settings()

            # The temperature sensor is calibrated by a single offset value (in °C) that is added to the raw reading. 
            # This is simpler than the other sensors, which require a linear fit (slope/intercept) because their readings 
            #   are more complex functions of the underlying physical quantity.
            return round(raw + settings["temperature"]["offset_c"], 2)
        except Exception:
            # -999.0 is a QML-visible sentinel meaning "reading failed" —
            # distinguishable from any plausible real temperature.
            return -999.0

    @Slot(result=float)
    def currentPh(self):
        try:
            voltage = self._read_voltage(0)
            return round(sensors.voltage_to_ph(voltage), 2)
        except Exception:
            return -999.0

    @Slot(result=float)
    def currentOrp(self):
        try:
            voltage = self._read_voltage(1)
            return round(sensors.voltage_to_orp(voltage), 1)
        except Exception:
            return -999.0

    @Slot(result=float)
    def currentTds(self):
        try:
            voltage = self._read_voltage(3)
            temp = self._read_temp_c()
            return round(sensors.voltage_to_tds(voltage, temp), 0)
        except Exception:
            return -999.0

    # ------------------------------------------------------------------
    # Guided calibration — computing/saving calibration values.
    # Each slot reads whatever raw signal it needs itself; QML only ever
    # supplies the known reference value the user typed in.
    # ------------------------------------------------------------------

    # ------------------------------------------------------------------
    # Calibration log session — the operator types their name, settlement,
    # and location once before a calibration run (whether "Calibrate One"
    # or "Calibrate All"); every sensor calibrated during that run is
    # logged under this same operator/settlement/location.
    # ------------------------------------------------------------------

    @Slot(str, str, str)
    def startCalibrationSession(self, operator, settlement, location):
        self._session_operator = operator
        self._session_settlement = settlement
        self._session_location = location
        # New id per session so "Calibrate All" groups all four sensors'
        # log entries together, instead of each showing up as a separate
        # entry in the log list.
        self._session_id = uuid.uuid4().hex

    @Slot(result="QVariantList")
    def getCalibrationLogs(self):
        return sensors.get_log_entries()

    @Slot(result="QVariantList")
    def getCalibrationSessions(self):
        """Log entries grouped by calibration session — a single "Calibrate
        All" run shows up as one entry here, not four."""
        return sensors.get_log_sessions()

    @Slot(float, result=float)
    def calibrateTemperature(self, known_temp):
        try:
            # Capture the pre-calibration reading (under the OLD settings)
            # before actually calibrating, so the log shows a true
            # before/after comparison.
            pre_settings = sensors.sensor_settings()
            raw_temp = self._read_temp_c()
            pre_value = raw_temp + pre_settings["temperature"]["offset_c"]

            offset = sensors.calibrate_temperature(raw_temp, known_temp)

            post_settings = sensors.sensor_settings()
            post_value = raw_temp + post_settings["temperature"]["offset_c"]

            sensors.add_log_entry(
                self._session_id, self._session_operator, self._session_settlement, self._session_location,
                "temperature",
                {"value_c": round(pre_value, 2)},
                {"value_c": round(post_value, 2)},
                {"reference_temp_c": known_temp}
            )
            return offset
        except Exception:
            return -999.0

    @Slot(float, result=str)
    def lockPhPoint(self, known_ph):
        """Capture one pH calibration point. Called once per buffer (3
        times total). Returns "OK:<msg>" for points 1-2, or
        "DONE:<msg>" once the 3rd point triggers the actual save, or
        "ERROR:<msg>" on failure."""
        try:
            voltage = self._read_voltage(0)
            self._ph_points.append((voltage, known_ph))
            if len(self._ph_points) < 3:
                # Not enough points yet to fit a line — just acknowledge
                # and wait for the next buffer.
                return f"OK:Point {len(self._ph_points)} locked"

            pre_settings = sensors.sensor_settings()
            voltages = [p[0] for p in self._ph_points]
            ph_values = [p[1] for p in self._ph_points]
            temp = self._read_temp_c() if not self._mock_sensors else 25.0

            # What each buffer point WOULD have read under the calibration
            # that was in place before this one, for comparison.
            pre_computed = [sensors.voltage_to_ph(v, pre_settings) for v in voltages]

            result = sensors.calibrate_ph(voltages, ph_values, temp)

            post_settings = sensors.sensor_settings()
            post_computed = [sensors.voltage_to_ph(v, post_settings) for v in voltages]

            # Build per-buffer before/after dicts for the log, keyed by
            # buffer value (e.g. "buffer 7") so the log entry is readable
            # without cross-referencing indices.
            pre_log = {}
            post_log = {}
            for i in range(3):
                label = f"buffer {ph_values[i]:g}"
                pre_log[label] = round(pre_computed[i], 2)
                post_log[label] = round(post_computed[i], 2)
            pre_log["temp_c"] = temp
            post_log["temp_c"] = temp

            sensors.add_log_entry(
                self._session_id, self._session_operator, self._session_settlement, self._session_location,
                "ph", pre_log, post_log,
                {"buffer_1": ph_values[0], "buffer_2": ph_values[1], "buffer_3": ph_values[2]}
            )
            self._ph_points = []
            return f"DONE:slope={result['slope']:.4f}, intercept={result['intercept']:.4f} (at {temp:.1f}\u00b0C)"
        except Exception as e:
            # Clear any partially-collected points on failure so a bad
            # attempt doesn't corrupt the next calibration try.
            self._ph_points = []
            return f"ERROR: {e}"

    @Slot()
    def resetPhCalibration(self):
        """Discard any in-progress (not yet 3-point-complete) pH
        calibration, e.g. if the user cancels partway through."""
        self._ph_points = []

    # ------------------------------------------------------------------
    # Device-level actions — safe shutdown and repository update.
    # Both are destructive/disruptive enough that the QML side always
    # confirms with the user before calling these.
    # ------------------------------------------------------------------

    @Slot()
    def shutdownDevice(self):
        """Safely power off the Raspberry Pi. On a non-Linux dev machine
        (or in mock-sensor mode) there's no real device to shut down, so
        this just closes the app instead."""
        if platform.system() == "Linux" and not self._mock_sensors:
            try:
                # Detached so the shutdown command survives this process
                # exiting; the OS handles the actual clean power-off,
                # including unmounting filesystems safely.
                subprocess.Popen(["sudo", "shutdown", "-h", "now"])
            except Exception:
                pass
        QGuiApplication.instance().quit()

    @Slot(result=str)
    def updateRepository(self):
        """Pull the latest code via git. Returns a short human-readable
        status string — QML displays it, never raw exceptions."""
        repo_dir = Path(__file__).resolve().parent
        try:
            result = subprocess.run(
                ["git", "pull"],
                cwd=str(repo_dir),
                capture_output=True,
                text=True,
                timeout=30,
            )
        except FileNotFoundError:
            return "ERROR: git is not installed on this device"
        except subprocess.TimeoutExpired:
            return "ERROR: Update timed out — check the network connection"
        except Exception as e:
            return f"ERROR: {e}"

        if result.returncode != 0:
            message = result.stderr.strip() or "git pull failed"
            return f"ERROR: {message}"

        output = result.stdout.strip()
        if "Already up to date" in output or "Already up-to-date" in output:
            return "Already up to date."
        return "Updated successfully \u2014 restart the app to apply changes.\n\n" + output

    # ------------------------------------------------------------------
    # TDS conversion factor — this is a property of the WATER being
    # measured (its ionic composition), not the probe, so it's kept
    # separate from the guided sensor calibrations above. Adjusted
    # directly by number, not derived from a live reading.
    #
    # NOTE for future maintenance: this is currently a single global
    # value in calibration.json (settings["tds"]["conversion_factor"]).
    # If the client decides they don't want per-region/per-water-source
    # TDS calibration after all, this whole block (plus the matching
    # QML dialog in CalibrateScreen.qml and the conversion_factor field
    # in sensors.py's default_settings/sensor_settings/voltage_to_tds)
    # can be removed without touching the rest of the calibration system.
    # ------------------------------------------------------------------

    @Slot(result=float)
    def getTdsConversionFactor(self):
        try:
            return sensors.sensor_settings()["tds"]["conversion_factor"]
        except Exception:
            return sensors.TDS_CONVERSION_FACTOR

    @Slot(float, result=str)
    def setTdsConversionFactor(self, factor):
        try:
            if factor <= 0 or factor > 2.0:
                return "ERROR: Enter a value between 0 and 2.0"
            settings = sensors.sensor_settings()
            settings["tds"]["conversion_factor"] = round(factor, 3)
            sensors._write_settings(settings)
            return ""
        except Exception as e:
            return f"ERROR: {e}"

    @Slot(float, result=str)
    def calibrateOrp(self, known_orp_mv):
        try:
            pre_settings = sensors.sensor_settings()
            voltage = self._read_voltage(1)
            # Mock mode has no real temperature sensor behavior worth
            # simulating here, so just assume 25°C rather than calling
            # into the mocked temperature reader.
            temp = self._read_temp_c() if not self._mock_sensors else 25.0
            pre_value = sensors.voltage_to_orp(voltage, pre_settings)

            zero_v = sensors.calibrate_orp(voltage, known_orp_mv, temp)

            post_settings = sensors.sensor_settings()
            post_value = sensors.voltage_to_orp(voltage, post_settings)

            sensors.add_log_entry(
                self._session_id, self._session_operator, self._session_settlement, self._session_location,
                "orp",
                {"value_mv": round(pre_value, 1), "temp_c": temp},
                {"value_mv": round(post_value, 1), "temp_c": temp},
                {"known_orp_mv": known_orp_mv}
            )
            return f"zero_voltage={zero_v:.4f} (at {temp:.1f}\u00b0C)"
        except Exception as e:
            return f"ERROR: {e}"

    @Slot(float, result=str)
    def calibrateTds(self, known_ppm):
        try:
            pre_settings = sensors.sensor_settings()
            voltage = self._read_voltage(3)
            temp = self._read_temp_c()
            pre_value = sensors.voltage_to_tds(voltage, temp, pre_settings)

            factor = sensors.calibrate_tds(voltage, known_ppm, temp)

            post_settings = sensors.sensor_settings()
            post_value = sensors.voltage_to_tds(voltage, temp, post_settings)

            sensors.add_log_entry(
                self._session_id, self._session_operator, self._session_settlement, self._session_location,
                "tds",
                {"value_ppm": round(pre_value, 0), "temp_c": temp},
                {"value_ppm": round(post_value, 0), "temp_c": temp},
                {"known_ppm": known_ppm}
            )
            return f"factor={factor:.4f}"
        except Exception as e:
            return f"ERROR: {e}"

    @Slot(str, result=str)
    def setCalibration(self, json_str):
        """Advanced/manual override: overwrite the whole calibration file
        from a raw JSON string typed/pasted in QML (e.g. a settings
        screen's "edit raw calibration" option), bypassing the guided
        per-sensor calibration flows above."""
        return sensors.save_calibration(json_str)

    @Slot(result="QVariantMap")
    def getCalibration(self):
        return sensors.settings_status()

    @Slot(str, str)
    def saveReading(self, label, location):
        """Persist the Measure screen's current in-memory readings
        (self._temp/_ph/_orp/_tds/_conductivity) as one row, tagged with
        the settlement/location the user picked."""
        self._db.insert(self._temp, self._ph, self._orp, self._tds, label, location, self._conductivity)

    # ------------------------------------------------------------------
    # Settlement / location picker — Measure screen
    # ------------------------------------------------------------------

    @Slot(result="QVariantList")
    def settlementNames(self):
        return settlements.settlement_names()

    @Slot(str, result="QVariantList")
    def locationsForSettlement(self, settlement):
        return settlements.locations_for(settlement)

    @Slot(str, result=str)
    def addSettlement(self, name):
        try:
            return settlements.add_settlement(name)
        except ValueError as e:
            return "ERROR: " + str(e)

    @Slot(str, str, result=str)
    def addLocation(self, settlement, location):
        try:
            _, canonical_location = settlements.add_location(settlement, location)
            return canonical_location
        except ValueError as e:
            return "ERROR: " + str(e)

    # ------------------------------------------------------------------
    # Settlement / location drill-down — History screen
    # ------------------------------------------------------------------

    @Slot(result="QVariantList")
    def historySettlements(self):
        return self._db.distinct_settlements()

    @Slot(str, result="QVariantList")
    def historyLocations(self, settlement):
        return self._db.distinct_locations(settlement)

    @Slot(str, str, result="QVariantList")
    def historyReadings(self, settlement, location):
        return self._db.readings_for(settlement, location)

    @Slot(result="QVariantList")
    def getHistory(self):
        return self._db.get_all()

    @Slot(str, result="QVariantList")
    def searchHistory(self, query):
        return self._db.search(query)

    # ------------------------------------------------------------------
    # Export / import — USB drive detection plus CSV/PDF writing and CSV
    # reading. All the actual file/format logic lives in export.py; these
    # slots just wire it up to QML and translate results into
    # QML-friendly return values (empty string / dict on failure rather
    # than a raised exception).
    # ------------------------------------------------------------------

    @Slot(result="QVariantList")
    def getUsbDrives(self):
        return export.detect_usb_drives()

    @Slot(result="QVariantList")
    def getUsbCsvFiles(self):
        return export.find_csv_files()

    @Slot(str, str, result=str)
    def exportCsv(self, ids, dest):
        try:
            return export.export_csv(self._rows_for_export(ids), dest)
        except Exception:
            return ""

    @Slot(str, str, result=str)
    def exportPdf(self, ids, dest):
        try:
            return export.export_pdf(self._rows_for_export(ids), dest)
        except Exception:
            return ""

    @Slot(str, result="QVariantMap")
    def importCsv(self, path):
        """Import readings from a CSV file (typically one previously
        written by exportCsv), skipping any rows that already exist in the
        database (see Database.exists) so re-importing the same file
        twice doesn't create duplicates."""
        try:
            rows = export.parse_csv(path)
        except Exception:
            return {"imported": 0, "skipped": 0, "error": "Could not read file"}

        imported = 0
        skipped = 0
        for row in rows:
            exists = self._db.exists(
                row["timestamp"], row["temp_c"], row["ph"], row["orp_mv"], row["tds_ppm"]
            )
            if exists:
                skipped += 1
            else:
                self._db.insert_with_timestamp(
                    row["timestamp"], row["temp_c"], row["ph"], row["orp_mv"],
                    row["tds_ppm"], row["label"], row["location"],
                    row["conductivity_us_cm"],
                )
                imported += 1
        return {"imported": imported, "skipped": skipped, "error": ""}

    def _rows_for_export(self, ids):
        """`ids` is a comma-separated string of row ids from QML (e.g.
        "3,7,12"), or empty/falsy to mean "export everything". Returns the
        matching rows from the database."""
        rows = self._db.get_all()
        if not ids:
            return rows
        wanted = {int(x) for x in ids.split(",") if x}
        return [row for row in rows if row["id"] in wanted]

    def _read_sensor(self, real_reader, mock_reader):
        """Shared dispatch used by the takeXReading() slots: call the mock
        reader in mock-sensor mode, otherwise call the real hardware
        reader — but treat any real-hardware failure as a -1.0 reading
        rather than letting the exception reach QML."""
        if self._mock_sensors:
            return mock_reader()
        try:
            return real_reader()
        except Exception:
            return -1.0

    # ------------------------------------------------------------------
    # Mock sensor readings — used instead of real hardware in
    # mock-sensor mode (see self._mock_sensors), so the UI can be
    # developed/demoed on a machine with no probes attached.
    # ------------------------------------------------------------------

    def _mock_temp(self):
        return round(random.uniform(10.0, 25.0), 1)

    def _mock_ph(self):
        return round(random.uniform(6.0, 9.0), 2)

    def _mock_orp(self):
        return round(random.uniform(150.0, 750.0), 1)

    def _mock_tds_with_conductivity(self, temperature_c=25.0):
        tds = round(random.uniform(50.0, 800.0), 0)
        # Keep the mock roughly consistent with the real relationship
        # (TDS ppm \u2248 conductivity \u00b5S/cm * TDS_CONVERSION_FACTOR) instead
        # of an unrelated random value.
        conductivity = round(tds / sensors.TDS_CONVERSION_FACTOR, 0)
        return tds, conductivity


if __name__ == "__main__":
    app = QGuiApplication(sys.argv)
    engine = QQmlApplicationEngine()
    backend = Backend()
    # Expose the Backend instance to QML as the global "backend" object,
    # so any .qml file can call e.g. backend.takeTempReading().
    engine.rootContext().setContextProperty("backend", backend)
    engine.load("ui/main.qml")

    if not engine.rootObjects():
        # QML failed to load (e.g. syntax error, missing file) — exit
        # rather than run with a blank/broken window.
        sys.exit(-1)
    sys.exit(app.exec())
