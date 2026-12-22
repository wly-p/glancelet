"""把 128x64 的 PIL 圖片經 USB 注入 Nano 上的 OLED。只傳有變動的部分，傳錯會重送。"""
import array, fcntl, glob, termios, time
import serial
from PIL import Image

W, H = 128, 64


def _crc8(data):
    c = 0
    for b in data:
        c ^= b
        for _ in range(8):
            c = (c << 1 ^ 0x07) & 0xFF if c & 0x80 else c << 1
    return c


def packet(kind, a, b=0, n=0, data=b""):
    body = bytes([ord(kind), a, b, n]) + data
    return b"\xA5\x5A" + body + bytes([_crc8(body)])


def to_rows(im):
    """轉成 8 列，每列 128 bytes（每 byte 是直向 8 點，最低位元在上）。"""
    px = im.convert("1", dither=Image.Dither.NONE).load()
    return [bytes(sum(1 << b for b in range(8) if px[x, r * 8 + b]) for x in range(W)) for r in range(8)]


class ScreenError(Exception):
    """連不上或中途斷線；重新建立 Screen 即可重試。"""


class Screen:
    def __init__(self, port=None):
        ports = [port] if port else glob.glob("/dev/cu.usbserial-*")
        if not ports:
            raise ScreenError("找不到 Nano：確認 USB 已插上，且 Mac 已允許連接配件")
        try:
            self.s = serial.Serial(ports[0], 500000, timeout=0.15, write_timeout=2)
        except termios.error:
            raise ScreenError("USB 晶片卡住，請拔掉 Nano 的 USB，等 5 秒再插回") from None
        except (OSError, ValueError) as e:
            raise ScreenError(f"無法開啟序列埠（可能有別的程式在用）：{e}") from None
        try:
            self._wait_boot()
        except BaseException:
            self.close()
            raise

    def close(self):
        try:
            self.s.close()
        except (OSError, termios.error):
            pass

    def _wait_boot(self):
        try:  # 降低 macOS 的接收延遲（IOSSDATALAT，單位微秒）；不支援就算了
            fcntl.ioctl(self.s.fd, 0x80085400, array.array("L", [1000]))
        except OSError:
            pass
        self.rows, self.seq, self.last = [None] * 8, 0, 0.0
        self.frames = self.resent = self.bytes = 0
        # 開啟序列埠會重置 Nano，等它開好機
        end, buf = time.time() + 5, b""
        while b"READY" not in buf:
            if time.time() > end:
                raise ScreenError("Nano 沒有回應：確認已燒錄接收程式")
            try:
                buf += self.s.read(32)
            except OSError as e:
                raise ScreenError(f"USB 中斷：{e}") from None
        self.boot = buf.decode(errors="replace").strip()
        if "oled=FAIL" in self.boot:
            raise ScreenError("Nano 正常，但找不到 OLED：檢查四條線有沒有鬆脫")

    def show(self, im):
        try:
            self._show(im)
        except (OSError, termios.error) as e:
            raise ScreenError(f"USB 中斷：{e}") from None

    def _show(self, im):
        if time.time() - self.last > 3:   # Nano 可能已切到眼睛動畫，整張重送
            self.rows = [None] * 8
        new = to_rows(im)
        todo = {}
        for r in range(8):
            old = self.rows[r]
            tiles = [t for t in range(16) if old is None or old[t*8:t*8+8] != new[r][t*8:t*8+8]]
            if tiles:
                todo[r] = (tiles[0], tiles[-1] - tiles[0] + 1)
        fails = 0
        while True:
            # 每批最多 3 列（約 400 bytes），不超過 Nano 的 512 bytes 接收緩衝
            batch = list(todo.items())[:3]
            self.seq = (self.seq + 1) & 0xFF
            out = b"".join(packet("D", r, x, n, new[r][x*8:(x+n)*8]) for r, (x, n) in batch)
            out += packet("F", self.seq)
            self.s.write(out)
            self.bytes += len(out)
            got = self._ack()
            for r, _ in batch:
                if got is not None and got >> r & 1:
                    self.rows[r] = new[r]
                    del todo[r]
            if got is None or any(r in todo for r, _ in batch):
                self.resent += 1
                fails += 1
                if fails >= 8:
                    why = "Nano 沒有回覆" if got is None else f"OLED 寫入失敗（收到 {got:08b}）"
                    raise ScreenError(f"連續傳送失敗：{why}")
            elif not todo:
                self.frames += 1
                self.last = time.time()
                return

    def _ack(self):
        """回傳收到的列 bitmask；沒收到回覆則為 None。"""
        buf, end = b"", time.time() + 0.3
        while time.time() < end:
            buf += self.s.read(max(1, 4 - len(buf)))
            while (i := buf.find(b"\xA6")) >= 0 and len(buf) - i >= 4:
                p = buf[i:i+4]
                if p[1] == self.seq and p[3] == _crc8(p[1:3]):
                    return p[2]
                buf = buf[i+1:]
        return None
