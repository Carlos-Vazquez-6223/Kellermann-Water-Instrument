# Works out new calibration numbers from known samples and saves them.
# It doesn't read the sensors itself, the voltage is given to it.
from sensor_config import sensor_settings, _write_settings
from sensor_conversions import voltage_to_tds

# works out the offset so that raw_temp + offset = known_temp, then saves it
def calibrate_temperature(raw_temp, known_temp):
    offset = round(known_temp - raw_temp, 3)
    settings = sensor_settings()
    settings["temperature"]["offset_c"] = offset
    _write_settings(settings)
    return offset

# 3 point pH calibration. We measure the voltage in 3 solutions with a known pH (like 4, 7 and 10)
# and fit a straight line through the points (least squares).
# The slope and intercept are saved for the temperature we calibrated at.
# voltages: the 3 measured voltages, ph_values: the 3 known pH values
# temperature_c: water temperature, it is only saved, not used in the math
def calibrate_ph(voltages, ph_values, temperature_c=25.0):
    if len(voltages) != 3 or len(ph_values) != 3:
        raise ValueError("Exactly 3 calibration points required")
    # almost the same voltages means the probe probably isn't connected or isn't in the liquid
    if max(voltages) - min(voltages) < 0.005:
        raise ValueError("Voltages too similar — check probe connection")
 
    # Least-squares linear fit: pH = slope * voltage + intercept
    n = 3
    sum_v  = sum(voltages)
    sum_p  = sum(ph_values)
    sum_vv = sum(v * v for v in voltages)
    sum_vp = sum(v * p for v, p in zip(voltages, ph_values))
 
    # if this is 0 we can't calculate the line
    denom = n * sum_vv - sum_v ** 2
    if abs(denom) < 1e-12:
        raise ValueError("Degenerate calibration points — voltages must differ")
 
    slope     = (n * sum_vp - sum_v * sum_p) / denom
    intercept = (sum_p - slope * sum_v) / n
 
    settings = sensor_settings()
    settings["ph"]["slope"]        = round(slope, 6)
    settings["ph"]["intercept"]    = round(intercept, 6)
    settings["ph"]["offset"]       = 0.0
    settings["ph"]["calibrated_temp_c"] = round(temperature_c, 1)
    _write_settings(settings)
    return {"slope": slope, "intercept": intercept, "temp_c": temperature_c}

# 1 point ORP calibration. We know the ORP of the solution, so we can work out zero_voltage.
# Needs to be done again if the water temperature changes a lot.
def calibrate_orp(voltage, known_orp_mv, temperature_c=25.0):
    settings = sensor_settings()
    mv_per_volt = settings["orp"]["mv_per_volt"]
 
    # Solve: known_orp_mv = (voltage - zero_voltage) * mv_per_volt
    zero_voltage = round(voltage - known_orp_mv / mv_per_volt, 4)
    settings["orp"]["zero_voltage"] = zero_voltage
    settings["orp"]["offset_mv"] = 0.0
    settings["orp"]["calibrated_temp_c"] = round(temperature_c, 1)
    _write_settings(settings)
    return zero_voltage

# 1 point TDS calibration. Finds a correction factor so the reading matches the known ppm of the solution.
def calibrate_tds(voltage, known_ppm, temperature_c=25.0):
    settings = sensor_settings()
    # what the formula gives at this voltage with factor = 1 and offset = 0
    # work on a copy so the real settings don't change while we test
    temp_settings = dict(settings)
    temp_settings["tds"] = dict(settings["tds"])
    temp_settings["tds"]["factor"] = 1.0
    temp_settings["tds"]["offset_ppm"] = 0.0
    raw_ppm = voltage_to_tds(voltage, temperature_c, temp_settings)
    if raw_ppm < 1.0:
        raise ValueError("Voltage too low to compute a TDS factor")
    factor = round(known_ppm / raw_ppm, 6)
    settings["tds"]["factor"] = factor
    settings["tds"]["offset_ppm"] = 0.0
    _write_settings(settings)
    return factor
