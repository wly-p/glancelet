# Serial protocol

500000 baud, 8N1. Opening the port resets the Nano.

## Boot

```
GLANCELET fw=1 board=nano-328p oled=128x64 yellow=16 caps=power,contrast
BUS sda=1 scl=1 oled=OK
READY
```

The first line describes the device; firmware without it supports only `D` and `F`.
`oled=FAIL` means the display did not answer at `0x3C`. Wait for `READY` before sending.

## Packets (Mac to device)

```
A5 5A | type a b n | data (n * 8 bytes) | crc8
```

CRC-8 with polynomial `0x07` and initial value `0`, over `type` through `data`.

| Type | a | b | n | Meaning |
|---|---|---|---|---|
| `D` | page 0-7 | first tile 0-15 | tiles 1-16 | Draw tiles; `b + n` must not exceed 16 |
| `F` | sequence | 0 | 0 | End of batch, request an ack |
| `P` | 1 on, 0 off | 0 | 0 | Display power; off also stops the idle animation |
| `C` | contrast | 0 | 0 | Brightness |

A tile is 8x8 pixels: 8 column bytes, least significant bit at the top.

## Ack (device to Mac)

```
A6 | sequence | pages | crc8(sequence, pages)
```

`pages` has a bit set for each page written since the previous ack. Resend the others.

## Sender rules

- Send at most 3 pages (about 400 bytes) per batch: the receive buffer is 512 bytes.
- Send only changed tiles. Redraw everything after a reconnect or a pause over 3 s.
- After 5 s without data the device starts its idle animation.

## Notes

- Measured with the prototype: about 14 full frames per second, over 100 for small changes.
- The old Nano bootloader is nominally 57600 baud, but a 16 MHz AVR runs it at 58824.
  At 57600 about 8% of replies lost bytes; at 58824 none of roughly 4,000 did.
