# Kellermann Water Instrument
tests

## Pi setup

Install Git LFS for the Raspberry Pi, to ensure Calibration instruction video is cloned properly:

```bash
sudo apt update
sudo apt install git-lfs -y
git lfs install
```

Clone Installation of Instrument Application:

```bash
git clone https://github.com/Carlos-Vazquez-6223/Kellermann-Water-Instrument.git ~/kellermann-dev
```

Install the Pi packages:

```bash
sudo apt update
sudo apt install -y curl git python3-pyside6.qtcore python3-pyside6.qtgui python3-pyside6.qtwidgets python3-pyside6.qtqml python3-pyside6.qtquick qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtmultimedia
sudo usermod -aG video,input,render,i2c "$USER"
```

Use `sudo raspi-config` to enable I2C and 1-Wire. 

The temperature probe uses GPIO13, physical pin 33. Use `sudo nano /boot/firmware/config.txt` to then add `dtoverlay=w1-gpio,gpiopin=13` to the bottom of the \[all\] section and then do Ctrl+X and Enter to save the new config.txt. This should make the temperature probe be readable for the instrument.

Install uv first: https://docs.astral.sh/uv/getting-started/installation/

Run once:

```bash
cd ~/kellermann-dev
chmod +x scripts/*.sh
scripts/run-pi.sh
```

## Start on boot

```bash
cd ~/kellermann-dev
chmod +x scripts/*.sh
scripts/install-autostart.sh
sudo reboot
```

## Sensor values

Manual sensor values are in:

```bash
config/calibration.json
```

Change the JSON, then restart the app.

The temperature probe uses 1-Wire on GPIO13:

```bash
dtoverlay=w1-gpio,gpiopin=13
```

## Local run (Mock Usage on machines other than Raspberry Pi)

```bash
uv sync
uv run python main.py
```

