# Glancelet（瞄瞄）

放在桌上、瞄一眼就懂的 Mac 小螢幕，支援 Claude Code。

[English](README.md) | 繁體中文

Glancelet 透過 USB 驅動 Arduino Nano 上的小型 OLED。畫面由 Mac 產生，Nano 只負責顯示，所以換內容不用重新燒錄。

> **目前狀態：早期版本。** 目前只用一種 Nano 和螢幕測試過，請看[已知限制](#已知限制)和[開發計畫](docs/roadmap.md)（英文）。

![時鐘、系統與 Claude Code 畫面](docs/images/screens.zh-TW.png)

![Claude 狀態樣式：等你、工作中、完成](docs/images/screens-claude.zh-TW.png)

![Claude 用量樣式](docs/images/screens-usage.zh-TW.png)

![時鐘樣式：早上與晚上](docs/images/screens-clock.zh-TW.png)

![系統樣式：平常、忙碌與極限值](docs/images/screens-system.zh-TW.png)

## 功能

- 選單列 App，內建即時預覽，沒有硬體也能用
- 四種時鐘，以及七種 CPU、GPU、記憶體用量樣式
- Claude Code 狀態：等你回覆、工作中、完成、中止，支援多個對話
- Claude 用量額度：可以單獨顯示，也能和其他畫面輪流
- 六種 Claude 樣式
- 設定引導：顯示接線方式，並直接從 App 安裝韌體
- App 支援英文與繁體中文

預計加入：

- 更多樣式：桌面寵物、播放器、記分板

## 硬體

Arduino Nano（ATmega328P）和 0.96 吋 128x64 SSD1306 I2C OLED。接線方式請看[硬體說明](docs/hardware.md)（英文）。目前還不支援其他板子和螢幕。

## 安裝

需要 macOS 14 以上。

1. 從[最新版本](https://github.com/wly-p/glancelet/releases/latest)下載 `.dmg`。
2. 打開後，把 Glancelet 拖進「應用程式」。
3. 打開 Glancelet，照設定引導操作。

App 已簽署，並通過 Apple 公證。

## 編譯 App

需要 macOS 14 以上和 Xcode 16.4 以上。

```bash
app/scripts/build-app.sh
```

```bash
open app/build/Glancelet.app
```

`app/scripts/build-app.sh --universal` 會編譯 Apple 晶片與 Intel 通用版本。Intel 版目前只透過 Rosetta 試過。

## 設定

第一次開啟 App 會出現設定引導，之後也可以從「設定 > 裝置」打開：

1. 用四條線把螢幕接到 Nano。
2. 插上 Nano。
3. 按「**安裝韌體**」。這會清除 Nano 上原本的程式，大約需要 10 秒。
4. 需要的話，連接 Claude Code。

Glancelet 不會出現在 Dock，請看上方選單列的眼睛圖示。

要顯示 Claude Code，請到「設定 > Claude」按「**連接 Claude Code**」。App 會先備份，再把 hooks 加進 Claude Code 設定；同一頁也可以移除。

用量額度要在同一頁另外按「**連接用量額度**」。Claude Code 只會把這些數字傳給終端機裡的狀態列，而且限 Pro、Max、Ultra 方案。如果你已經有自己的狀態列，Glancelet 不會取代它。

## 常見問題

| 問題 | 解決方式 |
|---|---|
| 出現「沒有裝置」 | 換一條可以傳資料的 USB 線；如果 macOS 詢問配件，請選「允許」 |
| 出現「USB 晶片卡住了」 | 拔掉 Nano，等 5 秒再插回去 |
| 出現「其他程式正在使用裝置」 | 關閉 Arduino 序列埠監控視窗，或其他正在使用 Nano 的程式 |
| 出現「裝置沒有回應」 | 從「設定 > 裝置」安裝韌體 |
| 出現「找不到螢幕」 | 拔掉 Nano，檢查四條線 |
| 韌體裝不進去 | 重插 Nano 再試一次；安裝失敗不會弄壞板子 |
| Claude 畫面沒有內容 | 到「設定 > Claude」連接 Claude Code，再開一個新對話 |

## 已知限制

- Nano 的 USB 晶片偶爾會停止回應，需要重插。原因還沒找到。
- 還沒有實機測過：新版 bootloader 或 CH340 晶片的 Nano，以及 Intel Mac。

## 試用原型

需要 [uv](https://docs.astral.sh/uv/) 和已燒錄的 Nano。

```bash
uv run prototype/dashboard.py                 # 輪播全部頁面
uv run prototype/dashboard.py --page clock    # 只顯示一頁
uv run prototype/dashboard.py --claude-demo   # Claude 畫面（示範數據）
uv run prototype/dashboard.py --preview out.png   # 只產生預覽圖，不需要硬體
```

## 授權

[MIT](LICENSE)。中文使用[俐方體 11 號](https://github.com/ACh-K/Cubic-11)，採 [SIL OFL 1.1](app/Resources/Fonts/Cubic_11-OFL.txt) 授權；內附韌體包含 [U8g2 與 Arduino 核心程式](app/Resources/Firmware/NOTICE.txt)；`prototype/fonts/` 內的字型依各自的授權。

Glancelet 是獨立專案，與 Anthropic 無關。
