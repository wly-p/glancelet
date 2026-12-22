#include <Arduino.h>
#include <U8g2lib.h>
#include <Wire.h>
#include "bitmaps.h"

// 0.96 吋 128x64 I2C OLED（0x3C），雙色：y 0-15 黃，y 16-63 藍。
// 分頁緩衝，節省 Nano 的 2KB RAM
U8G2_SSD1306_128X64_NONAME_2_HW_I2C oled(U8G2_R0, U8X8_PIN_NONE);

const uint8_t SCENES = 6;
const uint8_t EYES = 5;
uint8_t scene = 0;
unsigned long sceneStart = 0;
uint16_t frames = 0;
uint8_t wave[128];

void title(const __FlashStringHelper *text) {
  oled.setFont(u8g2_font_6x12_tr);
  oled.setCursor(0, 11);
  oled.print(text);
  oled.setCursor(110, 11);
  oled.print(scene + 1);
  oled.print('/');
  oled.print(SCENES);
}

// 1px 線，間隔 1、2、3px，以及 1px 棋盤格
void drawPixels() {
  for (uint8_t g = 0; g < 3; g++)
    for (uint8_t x = 0; x < 28; x += g + 2) oled.drawVLine(g * 33 + x, 18, 46);
  for (uint8_t y = 18; y < 64; y++)
    for (uint8_t x = 99 + (y & 1); x < 128; x += 2) oled.drawPixel(x, y);
}

void drawSmallText() {
  oled.setFont(u8g2_font_micro_tr);
  oled.drawStr(0, 23, "3X5 THE QUICK BROWN FOX 0123456");
  oled.setFont(u8g2_font_5x7_tr);
  oled.drawStr(0, 34, "5x7 The quick brown fox");
  oled.setFont(u8g2_font_6x12_tr);
  oled.drawStr(0, 46, "6x12 The quick brown");
  oled.setFont(u8g2_font_ncenB14_tr);
  oled.drawStr(0, 63, "14px Hello");
}

void drawWave() {
  for (uint8_t x = 1; x < 128; x++) oled.drawLine(x - 1, wave[x - 1], x, wave[x]);
  for (uint8_t x = 0; x < 128; x += 4) oled.drawPixel(x, 40);
}

// 眼睛：先看正面、左、右，再回正面；每段開頭眨一次眼
void drawEyes(unsigned long t) {
  static const int8_t look[] = {0, -14, 14, 0};
  uint16_t inStep = t % 1500;
  uint8_t step = (t / 1500) % 4;
  int8_t from = look[(step + 3) % 4], to = look[step];
  int8_t dx = inStep < 200 ? from + (to - from) * (int16_t)inStep / 200 : to;
  uint8_t h = 38;
  if (inStep < 100) h = 38 - 34 * inStep / 100;
  else if (inStep < 200) h = 4 + 34 * (inStep - 100) / 100;
  uint8_t r = h / 2 < 9 ? h / 2 - 1 : 9;
  oled.drawRBox(26 + dx, 40 - h / 2, 30, h, r);
  oled.drawRBox(72 + dx, 40 - h / 2, 30, h, r);
}

void startScene(uint8_t n) {
  if (frames) {
    Serial.print(F("  ms/frame="));
    Serial.println((millis() - sceneStart) / frames);
  }
  scene = n;
  frames = 0;
  sceneStart = millis();
  Serial.print(F("scene "));
  Serial.println(scene + 1);
}

void setup() {
  Serial.begin(115200);
  oled.begin();
  Wire.setWireTimeout(25000, true);  // 線路異常時不要卡死
  startScene(0);
}

void loop() {
  unsigned long t = millis() - sceneStart;
  // 每頁 6 秒，眼睛 12 秒；序列埠收到 n 就跳下一頁
  if (Serial.read() == 'n' || t > (scene == EYES ? 12000UL : 6000UL)) {
    startScene((scene + 1) % SCENES);
    t = 0;
  }
  if (scene == 4)
    for (uint8_t x = 0; x < 128; x++)
      wave[x] = 40 + (int8_t)(22 * sin(x * 0.07 + t * 0.004) * cos(x * 0.02));

  oled.firstPage();
  do {
    switch (scene) {
      case 0: title(F("1px lines")); drawPixels(); break;
      case 1: title(F("Small text")); drawSmallText(); break;
      case 2: title(F("Chinese")); oled.drawXBMP(0, 16, 128, 48, bmp_chinese); break;
      case 3: title(F("Dithered")); oled.drawXBMP(0, 16, 128, 48, bmp_sphere); break;
      case 4: title(F("Live curve")); drawWave(); break;
      case EYES: drawEyes(t); break;
    }
  } while (oled.nextPage());
  frames++;

  Wire.beginTransmission(0x3C);
  if (Wire.endTransmission()) Serial.println(F("i2c error"));
}
