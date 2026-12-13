# Only talks to the sensor hardware. No converting or calibration in this file.
import glob
import time
import statistics

# addresses to try for the ADS1115 (the chip that reads the analog probes)
ADS_ADDRESSES = (0x4A, 0x48, 0x49, 0x4B)
# pin the temperature sensor is connected to
TEMPERATURE_GPIO = 13
# which ADS1115 channel each probe is plugged into
PH_CHANNEL = 0
ORP_CHANNEL = 1
TDS_CHANNEL = 3
# remember the connection so it only gets set up once
_ads = None
_channels = {}

# reads the voltage a few times and returns the middle one, so one bad reading doesn't matter
def median_voltage(channel, samples=5):
    values = []
    last_error = None
    # try up to twice as many times as we need, in case some reads fail
    for _ in range(samples * 2):
        try:
            values.append(read_voltage(channel))
        except Exception as error:
            last_error = error
        # got enough readings, stop
        if len(values) >= samples:
            break
        time.sleep(0.05)
    if not values:
        # nothing worked, so raise the last error we saw
        raise last_error or RuntimeError("No voltage readings returned")
    return statistics.median(values)

# reads one voltage. if the read fails it resets the connection and tries again
def read_voltage(channel):
    last_error = None
    for _ in range(3):
        try:
            # try 3 times to read the voltage
            return retry_i2c(lambda: ads_channel(channel).voltage)
        except Exception as error:
            if not is_i2c_retry_error(error):
                raise
            last_error = error
            # connect again from scratch before the next try
            reset_ads()
            time.sleep(0.2)
    raise last_error

# gets the channel for a probe (made once, then reused)
def ads_channel(channel):
    if channel not in _channels:
        # imported here so this file still loads on a computer without the Pi libraries
        from adafruit_ads1x15.analog_in import AnalogIn
 
        _channels[channel] = AnalogIn(ads(), channel)
    return _channels[channel]

# sets up the ADS1115 the first time it is needed
def ads():
    global _ads
    if _ads is None:
        import board
        import busio
        import adafruit_ads1x15.ads1115 as ADS
 
        # the two I2C wires on the Pi
        i2c = busio.I2C(board.SCL, board.SDA)
        _ads = find_ads(i2c, ADS)
    return _ads

# tries each address until an ADS1115 answers
def find_ads(i2c, ADS):
    last_error = None
    for address in ADS_ADDRESSES:
        try:
            return retry_i2c(lambda: ADS.ADS1115(i2c, address=address))
        except Exception as error:
            if not is_i2c_retry_error(error):
                raise
            last_error = error
    raise last_error or RuntimeError("No ADS1115 found")

# forgets the saved connection so it gets set up again next time
def reset_ads():
    global _ads
    _ads = None
    _channels.clear()

# runs action and tries again a few times if the I2C connection fails
def retry_i2c(action, attempts=8, delay=0.15):
    last_error = None
    for _ in range(attempts):
        try:
            return action()
        except (BlockingIOError, OSError) as error:
            if not is_i2c_retry_error(error):
                raise
            last_error = error
            time.sleep(delay)
    raise last_error

# True if the error is a normal I2C problem that is worth trying again
def is_i2c_retry_error(error):
    # these error numbers are the normal I2C problems (busy or input/output error)
    if getattr(error, "errno", None) in (5, 11, 16, 121):
        return True
    # this message also means it is worth trying again
    return "No I2C device at address" in str(error)

# temperature in C with no calibration offset added (used when calibrating)
def read_raw_temperature():
    devices = glob.glob("/sys/bus/w1/devices/28-*")
    if not devices:
        raise RuntimeError("No DS18B20 found")
    path = devices[0] + "/w1_slave"
    values = []
    for _ in range(5):
        with open(path) as f:
            lines = f.readlines()
        if lines[0].strip().endswith("YES"):
            values.append(int(lines[1].split("t=")[1]) / 1000.0)
        time.sleep(0.05)
    if not values:
        raise RuntimeError("No valid temperature reading")
    return round(statistics.median(values), 1)

# median voltage of a channel with no calibration math (used when calibrating)
def read_raw_voltage(channel, samples=3):
    return round(median_voltage(channel, samples), 4)
