# Turns a probe voltage into a pH, ORP, conductivity or TDS value using the calibration settings.
from sensor_config import sensor_settings, number, TDS_CONVERSION_FACTOR

# pH = slope * voltage + intercept + offset, kept between 0 and 14
def voltage_to_ph(voltage, settings=None):
    # if no settings are given, load them from the file
    settings = settings or sensor_settings()
    ph = settings["ph"]["slope"] * voltage + settings["ph"]["intercept"] + settings["ph"]["offset"]
    # pH can only be between 0 and 14
    return max(0.0, min(14.0, ph))

# ORP (mV) = (voltage - zero_voltage) * mv_per_volt + offset
def voltage_to_orp(voltage, settings=None):
    settings = settings or sensor_settings()
    orp = (voltage - settings["orp"]["zero_voltage"]) * settings["orp"]["mv_per_volt"]
    return orp + settings["orp"]["offset_mv"]

# conductivity in uS/cm worked out from the probe voltage. TDS is calculated from this.
# the temperature correction is the same one voltage_to_tds uses
def voltage_to_conductivity(voltage, temperature_c=25.0, settings=None):
    # a negative voltage can't be real, so call it 0
    if voltage < 0:
        return 0.0
 
    settings = settings or sensor_settings()
    adjusted_voltage = voltage
    if settings["tds"]["temperature_compensation"]:
        # conductivity changes about 2% per degree away from 25 C, so we undo that
        compensation = 1.0 + 0.02 * (number(temperature_c, 25.0) - 25.0)
        if compensation > 0.0:
            adjusted_voltage = voltage / compensation
 
    # cubic formula that matches the probe voltage to conductivity
    return max(0.0, (
        133.42 * adjusted_voltage**3
        - 255.86 * adjusted_voltage**2
        + 857.39 * adjusted_voltage
    ))

# TDS (ppm) = conductivity * conversion factor * calibration factor + offset, never below 0
def voltage_to_tds(voltage, temperature_c=25.0, settings=None):
    if voltage < 0:
        return 0.0
 
    settings = settings or sensor_settings()
    # TDS is worked out from the conductivity
    conductivity = voltage_to_conductivity(voltage, temperature_c, settings)
    conversion_factor = settings["tds"].get("conversion_factor", TDS_CONVERSION_FACTOR)
    return max(0.0, conductivity * conversion_factor * settings["tds"]["factor"] + settings["tds"]["offset_ppm"])
