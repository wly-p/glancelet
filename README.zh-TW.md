# Glancelet（瞄瞄）

放在桌上、瞄一眼就懂的 Mac 小螢幕，支援 Claude Code。

[English](README.md) | 繁體中文

Glancelet 透過 USB 驅動 Arduino Nano 上的小型 OLED。畫面由 Mac 產生，Nano 只負責顯示，所以換內容不用重新燒錄。

> **目前狀態：開發初期。** 韌體和 Python 原型已經可以使用，macOS 選單列 App 還沒開始做，進度請看[開發計畫](docs/roadmap.md)（英文）。

![原型的系統頁面](docs/images/system-pages.png)

## 預計功能

- 選單列 App，內建即時預覽，沒有硬體也能用
- 可切換的樣式：桌面寵物、播放器、記分板、時鐘、系統狀態
- Claude Code 狀態：工作中、等你回覆、完成，支援多個對話
- 直接在 App 裡安裝韌體

## 硬體

Arduino Nano（ATmega328P）和 0.96 吋 128x64 SSD1306 I2C OLED。接線與燒錄方式請看[硬體說明](docs/hardware.md)（英文）。

## 試用原型

需要 [uv](https://docs.astral.sh/uv/) 和已燒錄的 Nano。

```bash
uv run prototype/dashboard.py                 # 輪播全部頁面
uv run prototype/dashboard.py --page clock    # 只顯示一頁
uv run prototype/dashboard.py --claude-demo   # Claude 畫面（示範數據）
uv run prototype/dashboard.py --preview out.png   # 只產生預覽圖，不需要硬體
```

## 授權

[MIT](LICENSE)。`prototype/fonts/` 內的第三方字型依各自的授權。

Glancelet 是獨立專案，與 Anthropic 無關。
