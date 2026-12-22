"""各種頁面。每個函式拿到資料 d，回傳 128x64 圖片。y 0-15 是黃色、y 16-63 是藍色。"""
import math, time
from datetime import datetime
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont

ZH = "/System/Library/Fonts/STHeiti Medium.ttc"   # 要顯示中文時，text() 傳 path=ZH
NUM = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"


@lru_cache(None)
def font(path, size):
    return ImageFont.truetype(path, size)


def canvas():
    im = Image.new("1", (128, 64))
    d = ImageDraw.Draw(im)
    d.fontmode = "1"      # 不做反鋸齒，單色螢幕才清楚
    return im, d


def text(d, xy, s, size=12, path=NUM, anchor="lt", fill=1):
    d.text(xy, s, fill, font(path, size), anchor=anchor)


def header(d, left, right=""):
    text(d, (0, 7), left, 12, anchor="lm")
    text(d, (127, 7), right, 12, NUM, "rm")


def clock(data):
    im, d = canvas()
    now = datetime.now()
    header(d, f"{now:%a}, {now:%b} {now.day}")
    text(d, (64, 37), now.strftime("%H:%M"), 40, NUM, "mm")
    d.rectangle((0, 61, 127 * now.second // 59, 63), fill=1)   # 秒數進度
    return im


def bars(data):
    im, d = canvas()
    header(d, "System", datetime.now().strftime("%H:%M"))
    for i, (name, v) in enumerate((("CPU", data["cpu"]), ("MEM", data["mem"]), ("DISK", data["disk"]))):
        y = 25 + i * 16
        text(d, (0, y), name, 10, anchor="lm")
        d.rectangle((29, y - 5, 98, y + 5), outline=1)
        d.rectangle((31, y - 3, 31 + round(65 * v / 100), y + 3), fill=1)
        text(d, (127, y), f"{v:.0f}%", 11, NUM, "rm")
    return im


def trend(data):
    im, d = canvas()
    h = data["history"][-128:]
    header(d, "CPU Trend", f"{data['cpu']:.0f}%")
    for x in range(0, 128, 4):
        for y in (17, 40, 63):
            d.point((x, y), 1)
    pts = [(128 - len(h) + i, 63 - round(v * 46 / 100)) for i, v in enumerate(h)]
    for x, y in pts:                                  # 線下方用疏點填滿
        for yy in range(y, 64):
            if (x + yy) % 2 == 0 and yy % 2 == 0:
                d.point((x, yy), 1)
    if len(pts) > 1:
        d.line(pts, fill=1)
    return im


def gauge(data):
    im, d = canvas()
    header(d, "Memory", f"{data['mem_used']:.0f}/{data['mem_total']:.0f}G")
    cx, cy, v = 64, 63, data["mem"]
    d.arc((cx - 42, cy - 42, cx + 42, cy + 42), 180, 360, fill=1)
    d.arc((cx - 40, cy - 40, cx + 40, cy + 40), 180, 180 + 180 * v / 100, fill=1, width=8)
    for p in range(0, 101, 25):
        a = math.pi * (1 + p / 100)
        d.line((cx + 44 * math.cos(a), cy + 44 * math.sin(a), cx + 46 * math.cos(a), cy + 46 * math.sin(a)), fill=1)
    text(d, (cx, 55), f"{v:.0f}%", 18, NUM, "mm")
    return im


def rate(v):
    return f"{v/1e6:.1f} MB/s" if v >= 1e6 else f"{v/1e3:.0f} KB/s"


def network(data):
    im, d = canvas()
    header(d, "Network")
    for y, up, v in ((29, False, data["down"]), (52, True, data["up"])):
        tip, base = (y - 7, y + 1) if up else (y + 7, y - 1)
        d.polygon([(1, base), (15, base), (8, tip)], fill=1)
        d.rectangle((6, min(y, y + (7 if up else -7)), 10, max(y, y + (7 if up else -7))), fill=1)
        text(d, (127, y), rate(v), 18, NUM, "rm")
    return im


def message(data):
    im, d = canvas()
    d.rectangle((0, 0, 127, 14), fill=1)
    text(d, (3, 7), "Message (demo)", 12, anchor="lm", fill=0)
    text(d, (0, 19), "Hello, World!", 16)
    text(d, (0, 36), "Sent live from Mac,", 12)
    text(d, (0, 51), "no reflash needed.", 12)
    return im


PAGES = dict(clock=clock, bars=bars, trend=trend, gauge=gauge, network=network, message=message)
