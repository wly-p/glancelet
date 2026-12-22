# Specification

What the first public release should do. The [roadmap](roadmap.md) tracks what is built.

## Principles

- One screen says one thing. Avoid tiny text and crowded layouts.
- The app is useful without hardware through its on-screen preview.
- Never show estimated numbers as if they were real.
- Ask before writing to the board or to the user's Claude Code settings.

## Architecture

```
Sources (Claude, system, clock) -> State -> Selector -> Style -> Frame -> Link -> Device
                                                                   \-> Preview
```

| Part | Responsibility |
|---|---|
| Sources | Collect data; know nothing about drawing |
| State | One snapshot of everything the styles may show |
| Selector | Pick a scene: waiting > limit reached > limit near > working > done > idle |
| Style | Pure function of state and time to a 1-bit frame; declares supported sizes |
| Link | The only owner of the serial port; runs off the main thread |

## App

- Menu bar only, no Dock icon, single instance, optional launch at login.
- Menu: preview, style, display mode (automatic, fixed, rotating), pause, disconnect, settings, quit.
- Settings tabs: General, Display, Claude, Device.
- Updates are offered, never applied silently. Old firmware keeps working where possible.

## Device link

```
absent -> found -> booting (~2 s) -> connected
  ^                                      |
  +-- stuck: ask the user to replug <- retry <- send failed
```

| Event | Display |
|---|---|
| Pause | Dark, still connected |
| Disconnect | Serial port released for other tools |
| Mac sleeps or locks | Dark, restored on wake |
| Quit | Idle eye animation; if the display was dark, turn it on first |
| App crash | Idle eye animation after a few seconds |

## Claude Code

- Hooks report each session separately: working, waiting, done, ended.
- Hooks return quickly, always succeed, and do nothing when the app is not running.
- Hooks send status to the app over a local connection, not a shared file.
- Finished sessions disappear after 10 minutes; silent sessions expire.
- Session names may come from the session title; fall back to the folder name.
- Usage limits come from Claude Code's status line, which needs a separate step. An existing status
  line is never replaced. The app never reads credentials.
- Old usage numbers show when they arrived, and disappear when their window resets.
- Clock, system and Claude are equal styles: one stays on, or the chosen ones take turns, 15 seconds
  each. Claude sits out while it has nothing to show.
- Claude shows status, usage or both, each with its own look. Both means 10 seconds of status, then 5
  of usage; without a session only usage shows, and nothing hides a session that is waiting.
- Claude may also take over from other styles. Each reason can be turned off, and one switch turns off
  all: waiting (until answered), done and stopped (15 seconds), working (the whole time, off at
  first), and usage from 90% (15 seconds each minute, or of every 30 seconds once spent).
- Installing the hooks shows the change first and backs up the settings. Removing
  the integration deletes only what Glancelet added.

## Hardware support

The device describes itself on connect (board, size, color zones, limits), and the app
adapts. First release: Nano with a 0.96" 128x64 SSD1306. Next: SH1106 and 128x32.
Later: ESP32. Color displays are out of scope.

## Distribution

GitHub releases first, signed and notarized. The Mac App Store is a later option, so
avoid designs that a sandbox would rule out, and do not bundle GPL tools.
