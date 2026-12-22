# /// script
# dependencies = ["pyserial", "pillow"]
# ///
"""測速與檢查錯誤處理：uv run prototype/bench.py"""
import os, time
from PIL import Image, ImageDraw
from screen import Screen, packet

s = Screen()
def run(name, frames):
    f, r, b, t = s.frames, s.resent, s.bytes, time.time()
    for im in frames: s.show(im)
    dt, n = time.time() - t, s.frames - f
    print(f"{name}: {n / dt:.1f} fps, {(s.bytes - b) / n:.0f} bytes/frame, resent {s.resent - r}/{n}")

run("full random", [Image.frombytes("1", (128, 64), os.urandom(1024)) for _ in range(100)])
def ball(i):
    im = Image.new("1", (128, 64)); x = i % 110
    ImageDraw.Draw(im).ellipse((x, 30, x + 16, 46), fill=1); return im
run("moving ball", [ball(i) for i in range(150)])

# 壞掉的封包必須被拒收：列 2 檢查碼錯，列 3 正常
bad = bytearray(packet("D", 2, 0, 1, b"\xff" * 8)); bad[-1] ^= 1
s.seq = 200; s.s.write(bytes(bad) + packet("D", 3, 0, 1, bytes(8)) + packet("F", 200))
m = s._ack(); print("corrupt packet rejected:", m == 0b1000, bin(m))
