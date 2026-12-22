"""Claude 狀態與用量畫面。每個函式：f(d, t) → 128x64 圖片，t 是秒數，用來做動畫。
y 0-15 是黃色、y 16-63 是藍色，內容不跨越交界。
d：elapsed 秒、sessions=[(名稱, 狀態, 秒數)]（狀態：work / wait / done）、h5 / week 百分比、reset 如 "2h13m"、reset_at 如 "23:30"
"""
import time
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont
from pixelfont import load

BOLD, TEXT = "helvB08_tr", "helvR08_tr"
SPARK = ["....#....", ".#..#..#.", "..#.#.#..", "...###...", "#########", "...###...", "..#.#.#..", ".#..#..#.", "....#...."]
SPARK2 = [".........", "....#....", "..#.#.#..", "...###...", ".#######.", "...###...", "..#.#.#..", "....#....", "........."]
CHECK = [".........", "........#", ".......##", "......##.", "#....##..", "##..##...", ".####....", "..##.....", "........."]
MOON = ["...###...", ".###.....", ".##......", "###......", "###......", "###.....#", ".###...##", ".#######.", "...###..."]
GLASS = ["#########", ".#.....#.", ".#.....#.", "..#####..", "...###...", "..#.#.#..", ".#..#..#.", ".#.###.#.", "#########"]
BELL = ["....#....", "..#####..", ".#######.", ".#######.", ".#######.", ".#######.", "#########", ".........", "...###..."]
STAR = ["..#..", "..#..", "##.##", "..#..", "..#.."]


def new():
    im = Image.new("1", (128, 64))
    return im, ImageDraw.Draw(im)


def put(im, x, y, rows, fill=1):
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            if c == "#" and 0 <= x + i < 128 and 0 <= y + j < 64:
                im.putpixel((x + i, y + j), fill)


def head(im, icon, left, right="", fill=1):
    put(im, 1, 2, icon, fill)
    load(BOLD).draw(im, 14, 11, left, fill=fill)
    if right:
        load(TEXT).draw(im, 126, 11, right, "r", fill)


def span(s):
    s = int(s)
    return f"{s//3600}h{s%3600//60:02d}m" if s >= 3600 else f"{s//60}m{s%60:02d}s" if s >= 60 else f"{s}s"


def eye(d, cx, cy, w=24, h=30, look=(0, 0)):
    """圓角眼睛，挖兩個反光點讓它有神；look 讓反光點跟著視線移動。"""
    x, y = cx - w // 2, cy - h // 2
    d.rounded_rectangle((x, y, x + w - 1, y + h - 1), min(9, h // 2 - 1, w // 2 - 1), fill=1)
    if h >= 18:
        hx, hy = cx + 2 + look[0], y + 5 + look[1]
        d.ellipse((hx, hy, hx + 6, hy + 7), fill=0)
        d.rectangle((hx - 6, hy + 11, hx - 4, hy + 13), fill=0)


def cheeks(d, y, gap=47):
    for s in (-1, 1):
        for i in range(3):
            x = 64 + s * gap - 4 + i * 4
            d.line((x + 2, y, x, y + 4), fill=1)


def smile(d, y, w=10):
    d.arc((64 - w // 2, y - w // 2, 64 + w // 2, y + w // 2), 20, 160, fill=1, width=2)


def bar(d, x, y, w, h, pct):
    """已用部分實心，剩餘部分用疏點表示。"""
    n = round(w * pct / 100)
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=0)
    if n:
        d.rectangle((x, y, x + n - 1, y + h - 1), fill=1)
    for yy in range(y, y + h):
        for xx in range(x + n + 1, x + w):
            if (xx + yy) % 2 == 0 and yy % 2 == y % 2:
                d.point((xx, yy), fill=1)


def footer(im, g, d):
    """每個畫面共用的用量列：5 小時、每週。"""
    f = load("micro_tr")
    for x, name, v in ((0, "5H", d["h5"]), (69, "WK", d["week"])):
        f.draw(im, x, 63, name)
        bar(g, x + 10, 59, 31, 3, v)
        f.draw(im, x + 58, 63, f"{v:.0f}%", "r")


ZH = "/System/Library/Fonts/STHeiti Medium.ttc"


@lru_cache(64)
def label(s):
    """把名稱畫成一條 12 點高的圖；英文用點陣字，含中文時用 12px 黑體。"""
    f = load(TEXT)
    if all(ord(c) in f.glyphs for c in s):
        im = Image.new("1", (max(1, f.width(s)), 12))
        f.draw(im, 0, 10, s)
        return im
    zh = ImageFont.truetype(ZH, 12)
    im = Image.new("1", (int(zh.getlength(s)) + 1, 12))
    d = ImageDraw.Draw(im)
    d.fontmode = "1"
    d.text((0, 6), s, 1, zh, anchor="lm")
    return im


def marquee(im, x, y, w, s, t, fill=1):
    """放得下就靜止；放不下就停 1.2 秒再往左捲，循環播放。"""
    src = label(s)
    off = 0
    if src.width > w:
        loop = src.width + 18
        off = int(max(0, t % (loop / 24 + 1.2) - 1.2) * 24)
    px, sp = im.load(), src.load()
    for i in range(w):
        k = i + off
        if src.width > w:
            k %= src.width + 18
        if k < src.width:
            for j in range(12):
                if sp[k, j]:
                    px[x + i, y + j] = fill


def working(d, t):
    im, g = new()
    head(im, SPARK if int(t * 2) % 2 == 0 else SPARK2, "Working", span(d["elapsed"]))
    phase = t % 4.8
    dx = -13 if 1.2 <= phase < 2.4 else 13 if 3.6 <= phase else 0
    h = 4 if phase % 2.4 < 0.15 else 26
    look = (2 if dx > 0 else -3 if dx < 0 else 0, 0)
    for s in (-1, 1):
        eye(g, 64 + s * 19 + dx, 32, 24, h, look)
    for i in range(5):                                # 逐點跑動的進度
        r = 2 if i == int(t * 5) % 5 else 1
        g.rectangle((48 + i * 8 - r + 1, 51 - r + 1, 48 + i * 8 + r - 1, 51 + r - 1), fill=1)
    footer(im, g, d)
    return im


def usage(d, t):
    im, g = new()
    head(im, SPARK, "Claude", d["reset"])
    big = load("logisoso24_tr")
    s = f"{d['h5']:.0f}"
    big.draw(im, 0, 44, s)
    load("helvB12_tr").draw(im, big.width(s) + 4, 44, "%")
    load(TEXT).draw(im, big.width(s) + 5, 29, "5h")
    g.line((74, 21, 74, 43), fill=1)
    load(TEXT).draw(im, 82, 29, "Week")
    load("helvB12_tr").draw(im, 82, 44, f"{d['week']:.0f}%")
    bar(g, 0, 49, 128, 7, d["h5"])
    bar(g, 0, 59, 128, 3, d["week"])
    return im


def need_you(d, t):
    im, g = new()
    lit = int(t * 2) % 2 == 0
    if lit:
        g.rectangle((0, 0, 127, 14), fill=1)
    waiting = [s for s in d["sessions"] if s[1] == "wait"]
    if len(d["sessions"]) > 1 and waiting:            # 多個對話：標題改成是哪個在等
        put(im, 1, 2, BELL, 0 if lit else 1)
        turn, at = divmod(t, 6)
        marquee(im, 14, 1, 112, waiting[int(turn) % len(waiting)][0], at, 0 if lit else 1)
    else:
        head(im, BELL, "Need you", span(d["elapsed"]), 0 if lit else 1)
    hop = 0 if lit else 1
    for s in (-1, 1):
        eye(g, 50 + s * 18, 36 - hop, 28, 34, (1, -1))
    # 對話泡泡
    g.rounded_rectangle((98, 19, 125, 47), 7, fill=1)
    g.polygon([(98, 40), (92, 50), (107, 46)], fill=1)
    g.rectangle((110, 25, 113, 35), fill=0)
    g.rectangle((110, 38, 113, 41), fill=0)
    footer(im, g, d)
    return im


def done(d, t):
    im, g = new()
    head(im, CHECK, "Done", span(d["elapsed"]))
    hop = 1 if int(t * 3) % 2 else 0
    for s in (-1, 1):
        cx = 64 + s * 20
        g.arc((cx - 12, 21 - hop, cx + 12, 49 - hop), 200, 340, fill=1, width=5)
    smile(g, 43, 14)
    cheeks(g, 40, 38)
    for i, (x, y) in enumerate(((6, 22), (117, 24), (12, 50), (110, 50))):
        if (i + int(t * 3)) % 2:
            put(im, x, y, STAR)
        else:
            g.point((x + 2, y + 2), fill=1)
    footer(im, g, d)
    return im


def low(d, t):
    """額度快用完：眼皮半垂、冒汗，還能繼續用。"""
    im, g = new()
    head(im, GLASS, f"5h {d['h5']:.0f}%", d["reset_at"])
    lid = 14 if t % 2.8 < 2.1 else 20                 # 越來越撐不住，又睜回來
    for s in (-1, 1):
        cx = 64 + s * 19
        eye(g, cx, 33, 24, 30, (-1, 9))
        g.rectangle((cx - 12, 17, cx + 11, 18 + lid - 3), fill=0)
        g.rectangle((cx - 13, 18 + lid - 2, cx + 12, 18 + lid - 1), fill=1)
    y = 22 + int(t * 5) % 14                          # 汗滴往下滑
    g.line((106, y, 106, y + 1), fill=1)
    g.ellipse((104, y + 2, 108, y + 6), fill=1)
    footer(im, g, d)
    return im


def out(d, t):
    """額度用完：睡著，顯示還要多久恢復。"""
    im, g = new()
    head(im, MOON, "Limit hit", d["reset_at"])
    for s in (-1, 1):
        cx = 52 + s * 19
        g.arc((cx - 11, 11, cx + 11, 33), 20, 160, fill=1, width=3)
    g.ellipse((49, 36, 55, 42), outline=1)
    k = int(t * 1.5) % 3                              # z 依序飄出
    for i, (x, y, f) in enumerate(((88, 42, TEXT), (97, 35, BOLD), (107, 29, "helvB12_tr"))):
        if i <= k:
            load(f).draw(im, x, y, "z")
    load(TEXT).draw(im, 64, 60, f"Back in {d['reset']}", "c")
    return im


def idle(d, t):
    im, g = new()
    now = d.get("now") or time.localtime()
    head(im, SPARK, time.strftime("%a", now), time.strftime("%b ", now) + str(now.tm_mday))
    f = load("logisoso32_tr")
    f.draw(im, 64, 53, time.strftime("%H:%M", now), "c")
    footer(im, g, d)
    return im


ROWS, PAGE_SEC = 3, 6


def mini(g, x, y, state, t, fill):
    """清單左邊的小臉，13x11 點。"""
    if state == "done":
        for k in (0, 7):
            g.line([(x + k, y + 6), (x + k + 2, y + 4), (x + k + 4, y + 6)], fill=fill)
        g.line((x + 5, y + 9, x + 7, y + 9), fill=fill)
        return
    dx = 0 if state == "wait" else (-1, 0, 1, 0)[int(t / 0.8) % 4]
    if state == "work" and t % 2.9 < 0.15:
        for k in (0, 7):
            g.line((x + k, y + 6, x + k + 4, y + 6), fill=fill)
        return
    for k in (0, 7):
        g.rounded_rectangle((x + k + dx, y + 1, x + k + 4 + dx, y + 9), 2, fill=fill)
        g.rectangle((x + k + 2 + dx, y + 3, x + k + 3 + dx, y + 4), fill=1 - fill)


def pages_of(every):
    """等你的固定在最上面，其他輪流換頁；等你的太多時全部一起換頁。"""
    order = {"wait": 0, "work": 1, "done": 2}
    every = sorted(every, key=lambda s: order[s[1]])
    pin = [s for s in every if s[1] == "wait"]
    if len(pin) >= ROWS:
        pin = []
    rest, n = every[len(pin):], ROWS - len(pin)
    return [pin + rest[i:i + n] for i in range(0, len(rest), n)] or [pin]


def sessions(d, t):
    """多個對話：一列一個，名稱太長會捲動，超過 3 個自動換頁。"""
    im, g = new()
    every = d["sessions"]
    pages = pages_of(every)
    turn, at = divmod(t, PAGE_SEC)
    page = int(turn) % len(pages)
    wait = sum(s[1] == "wait" for s in every)
    head(im, SPARK if int(t * 2) % 2 == 0 else SPARK2, f"{len(every)} sessions",
         f"{page + 1}/{len(pages)}" if len(pages) > 1 else f"{wait} wait" if wait else "")
    small = load("micro_tr")
    for i, (name, state, sec) in enumerate(pages[page]):
        y, lit = 17 + i * 13, state == "wait"
        if lit:                                       # 等你的整列反白
            g.rounded_rectangle((0, y, 127, y + 12), 2, fill=1)
        ink = 0 if lit else 1
        mini(g, 3, y + 1, state, t + i * 0.7, ink)
        short = f"{int(sec)//3600}H" if sec >= 3600 else f"{int(sec)//60}M" if sec >= 60 else f"{int(sec)}S"
        small.draw(im, 124, y + 9, "OK" if state == "done" else short, "r", ink)
        marquee(im, 20, y, 88, name, at, ink)
    footer(im, g, d)
    return im


PAGES = dict(working=working, sessions=sessions, usage=usage, need_you=need_you, done=done, low=low, out=out, idle=idle)
