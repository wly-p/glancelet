# Glancelet

A tiny desk display for your Mac. Works with Claude Code.

English | [繁體中文](README.zh-TW.md)

Glancelet drives a small OLED on an Arduino Nano over USB. The Mac renders every
frame and the Nano only displays it, so you can change what is shown without
reflashing the board.

> **Status: early development.** The menu bar app can be built from source. There is no
> download yet; see the [roadmap](docs/roadmap.md).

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
- App in English and Traditional Chinese

Planned:

- More styles: desk pet, player, scoreboard
- Firmware installation from inside the app

## Hardware

An Arduino Nano (ATmega328P) and a 0.96" 128x64 SSD1306 I2C OLED. See
[hardware](docs/hardware.md) for wiring and flashing.

## Build the app

Requires macOS 14 or later and Xcode.

```bash
app/scripts/build-app.sh
```

```bash
open app/build/Glancelet.app
```

To show Claude Code, open Settings > Claude and choose **Connect Claude Code**. This adds
hooks to your Claude Code settings after saving a backup; the same page removes them.

Usage limits need one more step on that page, **Connect usage limits**. Claude Code reports them only
to a status line, while it runs in a terminal, and only for Pro, Max and Ultra plans. Glancelet never
replaces a status line you already have.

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
under the [SIL Open Font License 1.1](app/Resources/Fonts/Cubic_11-OFL.txt). Fonts in
`prototype/fonts/` keep their own licenses.

Glancelet is an independent project and is not affiliated with Anthropic.
