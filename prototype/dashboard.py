# /// script
# dependencies = ["pyserial", "pillow", "psutil"]
# ///
"""儀表板輪播，按 Ctrl+C 結束。

uv run prototype/dashboard.py                     全部輪播
uv run prototype/dashboard.py --page clock        只顯示一頁
uv run prototype/dashboard.py --claude-demo       Claude 狀態畫面（示範數據）
uv run prototype/dashboard.py --preview out.png   只產生預覽圖，不需要 Nano
"""
import argparse, time
from collections import deque
import psutil
from PIL import Image
import claude_pages
from pages import PAGES


class Stats:
    def __init__(self):
        self.history = deque(maxlen=128)
        psutil.cpu_percent()
        self.net, self.t = psutil.net_io_counters(), time.time()
        self.data = {}

    def update(self):
        cpu, mem = psutil.cpu_percent(), psutil.virtual_memory()
        net, t = psutil.net_io_counters(), time.time()
        dt = max(t - self.t, 1e-3)
        self.history.append(cpu)
        self.data = dict(
            cpu=cpu, history=list(self.history),
            mem=mem.percent, mem_used=mem.total * mem.percent / 100 / 2**30, mem_total=mem.total / 2**30,
            disk=psutil.disk_usage("/System/Volumes/Data").percent,
            down=max(0, net.bytes_recv - self.net.bytes_recv) / dt,
            up=max(0, net.bytes_sent - self.net.bytes_sent) / dt)
        self.net, self.t = net, t
        return self.data


def preview(path, data):
    S = 4
    sheet = Image.new("RGB", (2 * 128 * S + 30, 3 * 64 * S + 40), (70, 70, 70))
    for i, f in enumerate(PAGES.values()):
        im = f(data).convert("L")
        color = Image.new("RGB", im.size, (60, 200, 255))
        color.paste((255, 225, 40), (0, 0, 128, 16))
        tile = Image.composite(color, Image.new("RGB", im.size), im).resize((128 * S, 64 * S), 0)
        sheet.paste(tile, (10 + i % 2 * (128 * S + 10), 10 + i // 2 * (64 * S + 10)))
    sheet.save(path)


DEMO_SESSIONS = [("Fix login redirect on staging", "work", 135),
                 ("整理旅行照片並重新命名檔案", "wait", 40),
                 ("Update docs", "done", 242),
                 ("Refactor OLED dashboard pages", "work", 3700),
                 ("Write release notes", "work", 75)]


def claude_demo(name, t):
    """示範數據，不是真實用量。"""
    d = dict(elapsed=135 + t, sessions=[("oled", "work", 135 + t)], h5=42, week=68, reset="2h13m", reset_at="23:30")
    if name == "sessions":
        d["sessions"] = DEMO_SESSIONS
    if name == "low":
        d["h5"] = 95
    if name == "out":
        d["h5"] = 100
    if name == "done":
        d["elapsed"] = 242
    return claude_pages.PAGES[name](d, t)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--page", choices=PAGES)
    ap.add_argument("--seconds", type=float, default=7, help="每頁停留秒數")
    ap.add_argument("--claude-demo", action="store_true", help="輪播 Claude 狀態畫面，數字是示範用")
    ap.add_argument("--preview")
    a = ap.parse_args()
    stats = Stats()
    if a.preview:
        for _ in range(60):
            time.sleep(0.05); stats.update()
        return preview(a.preview, stats.data)

    from screen import Screen, ScreenError
    names = list(claude_pages.PAGES) if a.claude_demo else [a.page] if a.page else list(PAGES)
    start, due = time.time(), 0
    screen = None
    since, last_error = time.time(), None
    try:
        while True:
            try:
                if screen is None:
                    screen = Screen()
                    log("已連線" if last_error is None else "已恢復連線")
                    since, last_error = time.time(), None
                now = time.time()
                if now >= due:
                    stats.update(); due = now + 0.5
                turn, t = divmod(now - start, a.seconds)
                name = names[int(turn) % len(names)]
                screen.show(claude_demo(name, t) if a.claude_demo else PAGES[name](stats.data))
                time.sleep(0.05 if a.claude_demo else 0.1)
            except ScreenError as e:
                if screen:
                    log(f"連線 {time.time() - since:.0f} 秒後中斷")
                    screen.close(); screen = None
                if str(e) != last_error:      # 同樣的錯誤只印一次
                    last_error = str(e)
                    log(f"{e}（持續重試中，Ctrl+C 結束）")
                time.sleep(2)
    except KeyboardInterrupt:
        pass


def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)


if __name__ == "__main__":
    main()
