# Glancelet

A tiny desk display for your Mac. Works with Claude Code.

English | [繁體中文](README.zh-TW.md)

Glancelet drives a small OLED on an Arduino Nano over USB. The Mac renders every
frame and the Nano only displays it, so you can change what is shown without
reflashing the board.

> **Status: early release.** Tested with one kind of Nano and display; see
> [known limits](#known-limits) and the [roadmap](docs/roadmap.md).

![Clock, system and Claude Code screens](docs/images/screens.png)

![Claude status looks: waiting, working and done](docs/images/screens-claude.png)

![Claude usage looks](docs/images/screens-usage.png)

![Clock looks at two times of day](docs/images/screens-clock.png)

![System looks, calm, busy and at their limits](docs/images/screens-system.png)

## Features

- Menu bar app with a live preview, usable without any hardware
- Four clocks, and seven looks for CPU, GPU and memory use
- Claude Code status: waiting for you, working, done or stopped, across several sessions
- Claude usage limits, on their own or in turn with other screens
- Six looks for the Claude screens
- Setup guide that shows the wiring and installs the firmware from the app
- App in English and Traditional Chinese

Planned:

- More styles: desk pet, player, scoreboard

## Hardware

An Arduino Nano (ATmega328P) and a 0.96" 128x64 SSD1306 I2C OLED. See
[hardware](docs/hardware.md) for wiring. Other boards and displays are not supported yet.

## Install

Requires macOS 14 or later.

1. Download the `.dmg` from the [latest release](https://github.com/wly-p/glancelet/releases/latest).
2. Open it and drag Glancelet to Applications.
3. Open Glancelet and follow the setup guide.

The app is signed and notarized by Apple.

## Build the app

Requires macOS 14 or later and Xcode 16.4 or later.

```bash
app/scripts/build-app.sh
```

```bash
open app/build/Glancelet.app
```

`app/scripts/build-app.sh --universal` builds for Apple silicon and Intel. The Intel version has
only been tried through Rosetta.

## Set up

The setup guide opens the first time you start the app, and later from Settings > Device:

1. Connect the display to the Nano with four wires.
2. Plug in the Nano.
3. Choose **Install firmware**. This erases what is on the Nano and takes about ten seconds.
4. Optionally connect Claude Code.

Glancelet has no Dock icon; look for the eyes in the menu bar.

To show Claude Code, open Settings > Claude and choose **Connect Claude Code**. This adds
hooks to your Claude Code settings after saving a backup; the same page removes them.

Usage limits need one more step on that page, **Connect usage limits**. Claude Code reports them only
to a status line, while it runs in a terminal, and only for Pro, Max and Ultra plans. Glancelet never
replaces a status line you already have.

## Troubleshooting

| Problem | Try |
|---|---|
| "No device" | Use a USB cable that carries data, and allow the accessory if macOS asks |
| "The USB chip is stuck" | Unplug the Nano, wait 5 seconds, plug it back in |
| "Another program is using the device" | Close the Arduino serial monitor or any other program using the Nano |
| "The device does not answer" | Install the firmware from Settings > Device |
| "Display not found" | Unplug the Nano and check the four wires |
| The firmware does not install | Replug the Nano and try again; a failed attempt does not damage it |
| Claude's screens stay empty | Open Settings > Claude and connect Claude Code, then start a new session |

## Known limits

- The USB chip on the Nano sometimes stops responding until you replug it. The cause is not known yet.
- Not tested on real hardware: Nanos with the new bootloader or a CH340 chip, and Intel Macs.

## Try the prototype

Requires [uv](https://docs.astral.sh/uv/) and a flashed Nano.

```bash
uv run prototype/dashboard.py                 # rotate through all pages
uv run prototype/dashboard.py --page clock    # show one page
uv run prototype/dashboard.py --claude-demo   # Claude screens with sample data
uv run prototype/dashboard.py --preview out.png   # no hardware needed
```

## Repository

| Path | Contents |
|---|---|
| `app/` | macOS app; `swift test` in this folder runs the tests |
| `firmware/` | Arduino Nano firmware |
| `prototype/` | Python prototype, kept as a reference |
| `docs/` | [Specification](docs/spec.md), [protocol](docs/protocol.md), [hardware](docs/hardware.md), [roadmap](docs/roadmap.md) |

## License

[MIT](LICENSE). Chinese text uses [Cubic 11](https://github.com/ACh-K/Cubic-11),
under the [SIL Open Font License 1.1](app/Resources/Fonts/Cubic_11-OFL.txt). The bundled firmware
contains [U8g2 and the Arduino core](app/Resources/Firmware/NOTICE.txt). Fonts in
`prototype/fonts/` keep their own licenses.

Glancelet is an independent project and is not affiliated with Anthropic.
