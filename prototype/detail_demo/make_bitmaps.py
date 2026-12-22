"""產生 prototype/detail_demo/bitmaps.h。執行：uv run --with pillow prototype/detail_demo/make_bitmaps.py [預覽圖.png]"""
import math, sys
from PIL import Image, ImageDraw, ImageFont
W, H = 128, 48
FONT = "/System/Library/Fonts/STHeiti Medium.ttc"

def chinese():
    im = Image.new("1", (W, H)); d = ImageDraw.Draw(im); d.fontmode = "1"
    d.text((0, 0), "你好，小螢幕", 1, ImageFont.truetype(FONT, 20))
    d.text((0, 25), "十二點中文字也能看", 1, ImageFont.truetype(FONT, 12))
    d.text((0, 38), "一行約十個字", 1, ImageFont.truetype(FONT, 10))
    return im

def sphere():
    im = Image.new("L", (W, H))
    for y in range(H):
        for x in range(W):
            dx, dy = (x - 34) / 22, (y - 24) / 22
            r = dx * dx + dy * dy
            if r < 1:
                z = math.sqrt(1 - r)
                v = max(0, -dx * .5 - dy * .5 + z * .7) ** 1.4 * 255
            elif x >= 66:
                v = (x - 66) / 61 * 255      # 右側漸層
            else:
                v = 0
            im.putpixel((x, y), int(min(255, v)))
    return im.convert("1")                   # Floyd-Steinberg 抖色

def emit(name, im):
    out = []
    for y in range(H):
        for bx in range(0, W, 8):
            out.append(sum(1 << i for i in range(8) if im.getpixel((bx + i, y))))
    body = ",\n  ".join(",".join(f"0x{b:02x}" for b in out[i:i+16]) for i in range(0, len(out), 16))
    return f"static const uint8_t {name}[] PROGMEM = {{\n  {body}\n}};\n"

a, b = chinese(), sphere()
open("prototype/detail_demo/bitmaps.h", "w").write("// 由 prototype/detail_demo/make_bitmaps.py 產生，128x48\n#pragma once\n#include <Arduino.h>\n" + emit("bmp_chinese", a) + emit("bmp_sphere", b))
if len(sys.argv) > 1:
    p = Image.new("1", (W, H * 2 + 4)); p.paste(a, (0, 0)); p.paste(b, (0, H + 4))
    p.resize((W * 6, (H * 2 + 4) * 6), 0).save(sys.argv[1])
