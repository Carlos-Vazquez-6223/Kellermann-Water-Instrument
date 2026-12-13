import sys
import time
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import sensors


print("pH sensor")
print(f"{'Voltage':>10}  {'pH':>8}")
print("-" * 22)

try:
    while True:
        try:
            voltage = sensors.median_voltage(sensors.PH_CHANNEL)
            ph = sensors.voltage_to_ph(voltage)
            print(f"{voltage:>10.4f}V  {ph:>8.2f}")
        except Exception as error:
            print(f"{-1.0:>10.4f}V  {-1.0:>8.2f}  {error}")
        time.sleep(1)
except KeyboardInterrupt:
    print("\nDone")
