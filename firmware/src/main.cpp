#include <Arduino.h>
#include <U8g2lib.h>
#include <Wire.h>
#include <util/crc16.h>

// The Mac renders every frame and streams it over USB; the Nano forwards it to the
// OLED and stores nothing. After IDLE_MS without data it plays an idle eye animation.
//
// Packet (Mac -> Nano): A5 5A type a b n data[n*8] crc8(type..data)
//   'D': a=page (0-7) b=first tile (0-15) n=tile count; a tile is 8x8 px, 8 bytes
//   'F': a=sequence b=0 n=0; end of a batch, requests an ack
//   'P': a=1 display on, a=0 off; b=0 n=0. Off also suppresses the idle animation.
//   'C': a=contrast b=0 n=0
// Ack (Nano -> Mac): A6 seq pages(bitmask written since the last ack) crc8(seq,pages)

U8G2_SSD1306_128X64_NONAME_1_HW_I2C oled(U8G2_R0, U8X8_PIN_NONE);

#define FW_VERSION "1"

const unsigned long IDLE_MS = 5000;
const uint8_t HEAD = 4;
uint8_t pkt[HEAD + 128 + 1];
uint8_t pos = 0;       // bytes collected in pkt
uint8_t sync = 0;      // 0: want A5  1: want 5A  2: in packet
uint8_t rowsOk = 0;
unsigned long lastData = 0;
bool idle = true;
bool powered = true;
uint8_t contrast = 0xCF;

uint8_t crc8(const uint8_t *p, uint8_t n) {
  uint8_t c = 0;
  while (n--) c = _crc8_ccitt_update(c, *p++);
  return c;
}

// A reset in the middle of a transfer can leave the OLED holding SDA low.
// Clock it until it lets go, then send a STOP.
void freeBus() {
  Wire.end();
  pinMode(SDA, INPUT_PULLUP);
  pinMode(SCL, INPUT_PULLUP);
  delayMicroseconds(10);
  for (uint8_t i = 0; i < 18 && (i < 9 || !digitalRead(SDA)); i++) {
    digitalWrite(SCL, LOW); pinMode(SCL, OUTPUT); delayMicroseconds(5);
    pinMode(SCL, INPUT_PULLUP); delayMicroseconds(5);
  }
  digitalWrite(SDA, LOW); pinMode(SDA, OUTPUT); delayMicroseconds(5);
  pinMode(SDA, INPUT_PULLUP); delayMicroseconds(5);
}

void handlePacket() {
  uint8_t a = pkt[1], b = pkt[2], n = pkt[3];
  if (pkt[0] == 'D') {
    u8x8_DrawTile(oled.getU8x8(), b, a, n, pkt + HEAD);
    if (Wire.getWireTimeoutFlag()) {   // write failed: recover the bus and leave the page unacked
      Wire.clearWireTimeoutFlag();
      freeBus();
      oled.initDisplay();
      oled.setContrast(contrast);
      oled.setPowerSave(!powered);
    } else {
      rowsOk |= 1 << a;
    }
  } else if (pkt[0] == 'P') {
    powered = a;
    oled.setPowerSave(!powered);
  } else if (pkt[0] == 'C') {
    contrast = a;
    oled.setContrast(contrast);
  } else {
    uint8_t reply[4] = {0xA6, a, rowsOk, 0};
    reply[3] = crc8(reply + 1, 2);
    Serial.write(reply, 4);
    rowsOk = 0;
  }
}

bool headerValid() {
  if (pkt[0] == 'F' || pkt[0] == 'P' || pkt[0] == 'C') return pkt[2] == 0 && pkt[3] == 0;
  return pkt[0] == 'D' && pkt[1] < 8 && pkt[3] >= 1 && pkt[3] <= 16 && pkt[2] + pkt[3] <= 16;
}

void feed(uint8_t c) {
  if (sync == 0) { sync = c == 0xA5; return; }
  if (sync == 1) { sync = c == 0x5A ? 2 : c == 0xA5; pos = 0; return; }
  pkt[pos++] = c;
  if (pos == HEAD && !headerValid()) { sync = 0; return; }
  if (pos > HEAD) {
    uint8_t body = HEAD + pkt[3] * 8;
    if (pos == body + 1) {
      sync = 0;
      if (crc8(pkt, body) == pkt[body]) handlePacket();
    }
  }
}

// Look ahead, left, right, ahead; blink at the start of each step.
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

  oled.firstPage();
  do {
    if (Serial.available()) return;  // yield as soon as data arrives
    oled.drawRBox(26 + dx, 40 - h / 2, 30, h, r);
    oled.drawRBox(72 + dx, 40 - h / 2, 30, h, r);
  } while (oled.nextPage());
}

void setup() {
  Serial.begin(500000);
  pinMode(SDA, INPUT_PULLUP);
  pinMode(SCL, INPUT_PULLUP);
  delay(1);
  Serial.print(F("GLANCELET fw=" FW_VERSION " board=nano-328p oled=128x64 yellow=16 caps=power,contrast\n"));
  Serial.print(F("BUS sda="));       // both should read 1
  Serial.print(digitalRead(SDA));
  Serial.print(F(" scl="));
  Serial.print(digitalRead(SCL));
  freeBus();
  Wire.setWireTimeout(25000, true);  // must precede begin(), or a bad bus hangs forever
  oled.begin();
  oled.setContrast(contrast);
  Wire.beginTransmission(0x3C);
  Serial.println(Wire.endTransmission() ? F(" oled=FAIL") : F(" oled=OK"));
  Wire.clearWireTimeoutFlag();
  Serial.print(F("READY\n"));
}

void loop() {
  while (Serial.available()) {
    feed(Serial.read());
    lastData = millis();
    idle = false;
  }
  if (!idle && millis() - lastData > IDLE_MS) { idle = true; sync = 0; }
  if (idle && powered) drawEyes(millis());
}
