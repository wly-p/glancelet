# /// script
# dependencies = ["pyserial", "pillow"]
# ///
"""在寫螢幕的途中重置 Nano，確認每次都能恢復：uv run prototype/stress.py"""
import os, time
from PIL import Image
from screen import Screen, packet

N = 24
s = Screen()
ok = stuck = 0
for i in range(N):
    s.s.dtr = s.s.rts = False              # 先放開，之後拉回的瞬間就會重置
    time.sleep(0.15)
    s.s.write(b"".join(packet("D", r, 0, 16, os.urandom(128)) for r in range(3)))
    time.sleep(0.004 + 0.00037 * i)        # 每次停在不同位置
    s.s.reset_input_buffer()
    s.s.dtr = s.s.rts = True
    buf, end = b"", time.time() + 4
    while b"READY" not in buf and time.time() < end:
        buf += s.s.read(16)
    held = b"sda=0" in buf
    stuck += held
    alive = b"READY" in buf and b"oled=OK" in buf
    if alive:
        s.rows = [None] * 8
        s.show(Image.frombytes("1", (128, 64), os.urandom(1024)))
        ok += 1
    if held or not alive:
        print(i, buf, flush=True)
print(f"recovered {ok}/{N}, SDA was held low {stuck} times")
