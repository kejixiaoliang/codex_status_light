#include <FastLED.h>
#include <string.h>

/*
  Codex status light for ESP32-S3 + WS2812B 8x8.

  Hardware:
  - WS2812B data pin: GPIO18
  - Matrix: 8x8, row-major, index = y * WIDTH + x
  - Color order: GRB

  Serial protocol, 115200 baud:
  - PING
  - STATE RUNNING
  - STATE DONE
  - STATE WAITING
  - BRIGHTNESS 1..160
  - CLEAR
*/

#define LED_PIN 18
#define WIDTH 8
#define HEIGHT 8
#define NUM_LEDS (WIDTH * HEIGHT)
#define LED_TYPE WS2812B
#define COLOR_ORDER GRB

const uint32_t kSerialBaud = 115200;
const uint8_t kDefaultBrightness = 48;
const uint8_t kMaxBrightness = 160;
const uint16_t kFrameMs = 33;
const uint16_t kLineBufferSize = 64;

CRGB leds[NUM_LEDS];
char lineBuffer[kLineBufferSize];
uint8_t lineLength = 0;
uint32_t lastFrameMs = 0;
uint8_t phase = 0;

enum StatusState {
  STATE_RUNNING = 0,
  STATE_DONE,
  STATE_WAITING,
  STATE_CLEAR
};

StatusState currentState = STATE_DONE;

int XY(int x, int y) {
  x = constrain(x, 0, WIDTH - 1);
  y = constrain(y, 0, HEIGHT - 1);
  return y * WIDTH + x;
}

void setPixelIfVisible(int x, int y, const CRGB &color) {
  if (x < 0 || x >= WIDTH || y < 0 || y >= HEIGHT) {
    return;
  }
  leds[XY(x, y)] = color;
}

void drawReadyPattern() {
  FastLED.clear();
  leds[XY(0, 0)] = CRGB(28, 0, 0);
  leds[XY(7, 0)] = CRGB(0, 28, 0);
  leds[XY(0, 7)] = CRGB(0, 0, 28);
  leds[XY(7, 7)] = CRGB(28, 28, 28);
  leds[XY(3, 3)] = CRGB(0, 24, 48);
  leds[XY(4, 4)] = CRGB(0, 24, 48);
  FastLED.show();
}

void drawRunning() {
  fadeToBlackBy(leds, NUM_LEDS, 48);

  uint8_t sweep = phase % 32;
  for (uint8_t i = 0; i < 8; ++i) {
    int x = 0;
    int y = 0;
    uint8_t pos = (sweep + i) % 32;

    if (pos < 8) {
      x = pos;
      y = 0;
    } else if (pos < 16) {
      x = 7;
      y = pos - 8;
    } else if (pos < 24) {
      x = 23 - pos;
      y = 7;
    } else {
      x = 0;
      y = 31 - pos;
    }

    uint8_t level = 255 - i * 24;
    leds[XY(x, y)] = CRGB(0, level / 2, level);
  }

  uint8_t centerGlow = beatsin8(18, 20, 110);
  leds[XY(3, 3)] += CRGB(0, centerGlow, centerGlow);
  leds[XY(4, 3)] += CRGB(0, centerGlow, centerGlow);
  leds[XY(3, 4)] += CRGB(0, centerGlow, centerGlow);
  leds[XY(4, 4)] += CRGB(0, centerGlow, centerGlow);
}

void drawDoneCheck(const CRGB &color) {
  setPixelIfVisible(1, 4, color);
  setPixelIfVisible(2, 5, color);
  setPixelIfVisible(3, 6, color);
  setPixelIfVisible(4, 5, color);
  setPixelIfVisible(5, 4, color);
  setPixelIfVisible(6, 3, color);
  setPixelIfVisible(7, 2, color);
}

void drawDone() {
  FastLED.clear();
  drawDoneCheck(CRGB(0, 180, 28));
}

void drawWaiting() {
  FastLED.clear();
  uint8_t pulse = beatsin8(6, 60, 220);
  CRGB edge = CRGB(pulse, pulse / 3, 0);

  for (uint8_t x = 0; x < WIDTH; ++x) {
    leds[XY(x, 0)] = edge;
    leds[XY(x, 7)] = edge;
  }
  for (uint8_t y = 0; y < HEIGHT; ++y) {
    leds[XY(0, y)] = edge;
    leds[XY(7, y)] = edge;
  }

  CRGB mark = CRGB(255, 120, 0);
  leds[XY(3, 1)] = mark;
  leds[XY(4, 1)] = mark;
  leds[XY(3, 2)] = mark;
  leds[XY(4, 2)] = mark;
  leds[XY(3, 3)] = mark;
  leds[XY(4, 3)] = mark;
  leds[XY(3, 5)] = mark;
  leds[XY(4, 5)] = mark;
}

void renderState() {
  switch (currentState) {
    case STATE_RUNNING:
      drawRunning();
      break;
    case STATE_DONE:
      drawDone();
      break;
    case STATE_WAITING:
      drawWaiting();
      break;
    case STATE_CLEAR:
      FastLED.clear();
      break;
  }

  FastLED.show();
  ++phase;
}

void setState(StatusState state) {
  currentState = state;
  phase = 0;
  FastLED.clear();
  renderState();
}

void sendStateAck(const char *stateName) {
  Serial.print("OK STATE ");
  Serial.println(stateName);
}

void handleLine(char *line) {
  if (line[0] == '\0') {
    return;
  }

  if (strcmp(line, "PING") == 0) {
    Serial.println("PONG CODEX_STATUS_LIGHT");
    return;
  }

  if (strcmp(line, "STATE RUNNING") == 0) {
    setState(STATE_RUNNING);
    sendStateAck("RUNNING");
    return;
  }

  if (strcmp(line, "STATE DONE") == 0) {
    setState(STATE_DONE);
    sendStateAck("DONE");
    return;
  }

  if (strcmp(line, "STATE WAITING") == 0) {
    setState(STATE_WAITING);
    sendStateAck("WAITING");
    return;
  }

  if (strncmp(line, "BRIGHTNESS ", 11) == 0) {
    int value = atoi(line + 11);
    value = constrain(value, 1, kMaxBrightness);
    FastLED.setBrightness((uint8_t)value);
    Serial.print("OK BRIGHTNESS ");
    Serial.println(value);
    return;
  }

  if (strcmp(line, "CLEAR") == 0) {
    setState(STATE_CLEAR);
    Serial.println("OK CLEAR");
    return;
  }

  Serial.print("ERR UNKNOWN ");
  Serial.println(line);
}

void readSerialLines() {
  while (Serial.available() > 0) {
    char c = Serial.read();

    if (c == '\r') {
      continue;
    }

    if (c == '\n') {
      lineBuffer[lineLength] = '\0';
      handleLine(lineBuffer);
      lineLength = 0;
      continue;
    }

    if (lineLength < kLineBufferSize - 1) {
      lineBuffer[lineLength++] = c;
    } else {
      lineLength = 0;
      Serial.println("ERR LINE_TOO_LONG");
    }
  }
}

void setup() {
  Serial.begin(kSerialBaud);
  delay(300);

  FastLED.addLeds<LED_TYPE, LED_PIN, COLOR_ORDER>(leds, NUM_LEDS);
  FastLED.setBrightness(kDefaultBrightness);
  FastLED.setCorrection(TypicalLEDStrip);
  FastLED.clear();
  FastLED.show();

  drawReadyPattern();
  delay(650);
  setState(STATE_DONE);
  Serial.println("READY CODEX_STATUS_LIGHT");
}

void loop() {
  readSerialLines();

  uint32_t now = millis();
  if (now - lastFrameMs < kFrameMs) {
    return;
  }

  lastFrameMs = now;
  renderState();
}
