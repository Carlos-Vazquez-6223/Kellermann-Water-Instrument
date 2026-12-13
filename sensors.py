# sensors.py
# main.py talks to this file for everything about the sensors.
# It passes the work on to these files, so main.py didn't need to change:
#   sensor_hardware.py    - reads the probes (voltage and temperature)
#   sensor_config.py      - loads and saves the calibration settings
#   sensor_conversions.py - turns voltage into pH, ORP and TDS
#   sensor_calibration.py - works out new calibration numbers
#   sensor_logs.py        - keeps the calibration log
import glob
import statistics
import time

# these are imported here so the rest of the app can still use sensors.something
from sensor_hardware import (
    ADS_ADDRESSES, TEMPERATURE_GPIO, PH_CHANNEL, ORP_CHANNEL, TDS_CHANNEL,
    median_voltage, read_voltage, ads_channel, ads, find_ads, reset_ads,
    retry_i2c, is_i2c_retry_error, read_raw_temperature, read_raw_voltage,
)
from sensor_config import (
    TDS_CONVERSION_FACTOR, SETTINGS_PATH, sensor_settings, settings_status,
    default_settings, number, save_calibration, _write_settings,
)
from sensor_conversions import (
    voltage_to_ph, voltage_to_orp, voltage_to_conductivity, voltage_to_tds,
)
from sensor_calibration import calibrate_temperature, calibrate_ph, calibrate_orp, calibrate_tds
from sensor_logs import add_log_entry, get_log_entries, get_log_sessions


# reads the temperature a few times, takes the middle value and adds the calibration offset
def read_temperature(samples=5):
    # the DS18B20 temperature sensor shows up as a folder starting with 28- (when 1-Wire is on)
    devices = glob.glob("/sys/bus/w1/devices/28-*")
    if not devices:
        raise RuntimeError(f"No DS18B20 temperature sensor found. Check 1-Wire on GPIO{TEMPERATURE_GPIO}.")
 
    # this file has the sensor reading written as text
    path = devices[0] + "/w1_slave"
    values = []
    for _ in range(samples):
        with open(path) as f:
            lines = f.readlines()
        # the first line ends with YES when the sensor was read correctly
        if lines[0].strip().endswith("YES"):
            # the temperature comes after t= in thousandths of a degree, so divide by 1000
            values.append(int(lines[1].split("t=")[1]) / 1000.0)
        time.sleep(0.05)
    if not values:
        raise RuntimeError("Temperature sensor did not return a valid reading")
    # median ignores odd readings, then add the calibration offset
    return round(statistics.median(values) + sensor_settings()["temperature"]["offset_c"], 1)

# reads the pH probe voltage and converts it to a pH value
def read_ph(samples=5):
    voltage = median_voltage(PH_CHANNEL, samples)
    return round(voltage_to_ph(voltage), 2)

# reads the ORP probe voltage and converts it to mV
def read_orp(samples=5):
    voltage = median_voltage(ORP_CHANNEL, samples)
    return round(voltage_to_orp(voltage), 1)

# reads the TDS probe voltage and converts it to ppm (temperature_c is used to correct it)
def read_tds(samples=5, temperature_c=25.0):
    voltage = median_voltage(TDS_CHANNEL, samples)
    return round(voltage_to_tds(voltage, temperature_c), 0)

# reads the TDS probe once and gives back (tds_ppm, conductivity).
# both come from the same voltage so they always match
def read_tds_with_conductivity(samples=5, temperature_c=25.0):
    voltage = median_voltage(TDS_CHANNEL, samples)
    return (
        round(voltage_to_tds(voltage, temperature_c), 0),
        round(voltage_to_conductivity(voltage, temperature_c), 0),
    )
