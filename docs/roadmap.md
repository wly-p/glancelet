# Roadmap

Each stage is usable on its own and accepted before the next one starts.

| Stage | Scope | Done when |
|---|---|---|
| 0 | Repository, specification | Documents reviewed |
| 1 | Swift device link, firmware version and display off | Replug and sleep recover; runs for hours |
| 2 | Menu bar app, preview, settings, clock and system styles | A day of use without a terminal |
| 3 | Claude Code status; investigate a usage source | Status is right during normal work |
| 4 | Desk pet, player and scoreboard styles | The styles look good |
| 5 | Firmware installer and first-run guide | A blank Nano is set up from the app alone |
| 6 | Public release | Installs on a second Mac |

![Style directions](images/style-directions.png)

Stages 1 and 2 are built, along with receiving Claude Code events from stage 3. They still
need testing on the device: replug, sleep, and a day of use.

## Before going public

- Check the license of every bundled font
- Check for personal data in the files and the Git history
- Check the name for trademark conflicts

## Open questions

- Why the USB serial device sometimes stops accepting settings until it is replugged
