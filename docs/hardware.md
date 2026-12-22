# Hardware

Tested with one combination: an Arduino Nano (ATmega328P, FT232R, old bootloader) and a
0.96" 128x64 SSD1306 I2C OLED at `0x3C`. The panel is two-color: rows 0-15 are yellow and
rows 16-63 are blue, so avoid drawing across that line.

## Wiring

Unplug USB first. Follow the labels printed on the display, because the order of GND and
VCC differs between batches and reversing them can destroy it.

| OLED | Nano |
|---|---|
| GND | GND |
| VCC | 5V |
| SCL | A5 |
| SDA | A4 |

## Flashing

The app installs the firmware itself: Settings > Device > Install firmware. It carries a compiled
copy and works with both the old and the new Nano bootloader, though only the old one has been
tested on a real board.

To build and flash your own changes instead, use PlatformIO and the Arduino AVR package from the Arduino IDE (for avrdude 8.0).
This replaces whatever is on the Nano. Quit anything that uses the serial port first.

```bash
~/.platformio/penv/bin/pio run -d firmware -t upload
```

Set `NANO_PORT` if more than one board is connected.

After changing the firmware, raise `FW_VERSION`, raise `FirmwareImage.currentVersion` in the app to
match, and update the copy the app carries:

```bash
cp firmware/.pio/build/nano/firmware.hex app/Resources/Firmware/nano-328p.hex
```

## Troubleshooting

| Symptom | Try |
|---|---|
| No serial port appears | Allow the accessory when macOS asks, then use a data cable |
| Every port setting fails with `Invalid argument` | Unplug the Nano, wait 5 seconds, plug it back in |
| `oled=FAIL` at boot | Check the four wires |
