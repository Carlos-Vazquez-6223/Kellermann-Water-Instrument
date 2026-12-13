import sys
import time
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import sensors


print("ORP sensor")
print(f"{'Voltage':>10}  {'ORP mV':>10}")
print("-" * 24)

try:
    while True:
        try:
            voltage = sensors.median_voltage(sensors.ORP_CHANNEL)
            orp = sensors.voltage_to_orp(voltage)
            print(f"{voltage:>10.4f}V  {orp:>10.1f}")
        except Exception as error:
            print(f"{-1.0:>10.4f}V  {-1.0:>10.1f}  {error}")
        time.sleep(1)
except KeyboardInterrupt:
    print("\nDone")
