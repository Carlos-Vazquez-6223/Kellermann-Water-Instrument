import sys
import time
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import sensors


def temperature_c():
    if len(sys.argv) > 1:
        return sensors.number(sys.argv[1], 25.0)
    try:
        return sensors.read_temperature()
    except Exception:
        return 25.0


print("TDS sensor")
print(f"{'Voltage':>10}  {'Temp C':>8}  {'TDS ppm':>10}")
print("-" * 34)

try:
    while True:
        temp = temperature_c()
        try:
            voltage = sensors.median_voltage(sensors.TDS_CHANNEL)
            tds = sensors.voltage_to_tds(voltage, temp)
            print(f"{voltage:>10.4f}V  {temp:>8.1f}  {tds:>10.0f}")
        except Exception as error:
            print(f"{-1.0:>10.4f}V  {temp:>8.1f}  {-1.0:>10.0f}  {error}")
        time.sleep(1)
except KeyboardInterrupt:
    print("\nDone")
