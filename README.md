# Glancelet

A tiny desk display for your Mac. Works with Claude Code.

English | [繁體中文](README.zh-TW.md)

Glancelet drives a small OLED on an Arduino Nano over USB. The Mac renders every
frame and the Nano only displays it, so you can change what is shown without
reflashing the board.

> **Status: early development.** The firmware and a Python prototype work today.
> The macOS menu bar app does not exist yet; see the [roadmap](docs/roadmap.md).

![Prototype system pages](docs/images/system-pages.png)

## Planned

- Menu bar app with a live on-screen preview, usable without any hardware
- Interchangeable styles: desk pet, player, scoreboard, clock, system stats
- Claude Code status: working, waiting for you, done, across several sessions
- Firmware installation from inside the app

## Hardware

An Arduino Nano (ATmega328P) and a 0.96" 128x64 SSD1306 I2C OLED. See
[hardware](docs/hardware.md) for wiring and flashing.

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
| `app/` | macOS app (not started) |
| `firmware/` | Arduino Nano firmware |
| `prototype/` | Python prototype, kept as a reference |
| `docs/` | [Specification](docs/spec.md), [protocol](docs/protocol.md), [hardware](docs/hardware.md), [roadmap](docs/roadmap.md) |

## License

[MIT](LICENSE). Third-party fonts in `prototype/fonts/` keep their own licenses.

Glancelet is an independent project and is not affiliated with Anthropic.
