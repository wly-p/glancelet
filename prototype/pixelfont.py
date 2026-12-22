"""讀取 U8g2 點陣字型，畫到 PIL 圖片。字型檔在 prototype/fonts/。

重新匯出字型：python3 prototype/pixelfont.py <u8g2_fonts.c> <字型名>...
"""
import os, re, sys
from functools import lru_cache

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fonts")


class Font:
    def __init__(self, data):
        self.d, self.glyphs = data, {}
        p = 23
        while p + 1 < len(data) and data[p + 1]:
            self.glyphs[data[p]] = p + 2
            p += data[p + 1]

    @lru_cache(None)
    def glyph(self, code):
        """回傳 (寬, 高, x 位移, y 位移, 前進量, 亮點列表)；y 位移以基線為 0、向上為正。"""
        d, pos = self.d, self.glyphs[code] * 8

        def bits(n):
            nonlocal pos
            v = sum((d[(pos + i) >> 3] >> ((pos + i) & 7) & 1) << i for i in range(n))
            pos += n
            return v

        signed = lambda n: bits(n) - (1 << (n - 1))
        w, h = bits(d[4]), bits(d[5])
        x, y, dx = signed(d[6]), signed(d[7]), signed(d[8])
        on, i = [], 0
        while w and i < w * h:
            zeros, ones = bits(d[2]), bits(d[3])
            while True:
                i += zeros
                on += [(k % w, k // w) for k in range(i, i + ones)]
                i += ones
                if not bits(1):
                    break
        return w, h, x, y, dx, on

    def width(self, s):
        gs = [self.glyph(ord(c)) for c in s]
        return sum(g[4] for g in gs[:-1]) + gs[-1][2] + gs[-1][0] if gs else 0

    def draw(self, im, x, base, s, align="l", fill=1):
        """base 是文字基線的 y。align：l 靠左、r 靠右（x 為最右一點）、c 置中。"""
        px = im.load()
        x -= {"l": 0, "r": self.width(s) - 1, "c": self.width(s) // 2}[align]
        for c in s:
            w, h, ox, oy, dx, on = self.glyph(ord(c))
            for gx, gy in on:
                X, Y = x + ox + gx, base - oy - h + gy
                if 0 <= X < im.width and 0 <= Y < im.height:
                    px[X, Y] = fill
            x += dx


@lru_cache(None)
def load(name):
    with open(os.path.join(DIR, name + ".bin"), "rb") as f:
        return Font(f.read())


def _export(source, names):
    src = open(source, encoding="latin-1").read()
    for n in names:
        m = re.search(r"const uint8_t u8g2_font_%s\[(\d+)\][^=]*=\s*((?:\"(?:\\.|[^\"\\])*\"\s*)+);" % n, src)
        if not m:
            print("找不到", n); continue
        out = bytearray()
        for lit in re.findall(r'"((?:\\.|[^"\\])*)"', m[2]):
            for t in re.finditer(r"\\([0-7]{1,3})|\\x([0-9a-fA-F]+)|\\(.)|(.)", lit, re.S):
                if t[1]: out.append(int(t[1], 8))
                elif t[2]: out.append(int(t[2], 16))
                elif t[3]: out.append(ord({"n": "\n", "t": "\t", "r": "\r"}.get(t[3], t[3])))
                else: out.append(ord(t[4]))
        out.append(0)
        open(os.path.join(DIR, n + ".bin"), "wb").write(out)
        print(n, len(out), "宣告", m[1])


if __name__ == "__main__":
    _export(sys.argv[1], sys.argv[2:])
