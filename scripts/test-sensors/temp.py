import sys
import time
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import sensors


print("Temperature sensor")
print(f"{'C':>8}  {'F':>8}")
print("-" * 18)

try:
    while True:
        try:
            temp_c = sensors.read_temperature()
            temp_f = temp_c * 9 / 5 + 32
            print(f"{temp_c:>8.2f}  {temp_f:>8.2f}")
        except Exception as error:
            print(f"{-1.0:>8.2f}  {-1.0:>8.2f}  {error}")
        time.sleep(1)
except KeyboardInterrupt:
    print("\nDone")
