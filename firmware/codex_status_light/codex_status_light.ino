#include <FastLED.h>
#include <string.h>

/*
  Codex 状态指示灯：ESP32-S3 + WS2812B 8x8。

  硬件约定：
  - WS2812B 数据输入脚：GPIO18
  - 灯板矩阵：8x8，按行递增，index = y * WIDTH + x
  - 颜色顺序：GRB

  串口协议，波特率 115200：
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
/* 串口按“行”接收命令。电脑端每次发送一行文本，以 \n 结束。 */
char lineBuffer[kLineBufferSize];
uint8_t lineLength = 0;
uint32_t lastFrameMs = 0;
/* phase 是动画相位。切换状态时清零，让每个状态从第一帧开始。 */
uint8_t phase = 0;

enum StatusState {
  STATE_RUNNING = 0,
  STATE_DONE,
  STATE_WAITING,
  STATE_CLEAR
};

StatusState currentState = STATE_DONE;

int XY(int x, int y) {
  /* 当前灯板按行递增走线；如果你的灯板是蛇形走线，只需要改这个函数。 */
  x = constrain(x, 0, WIDTH - 1);
  y = constrain(y, 0, HEIGHT - 1);
  return y * WIDTH + x;
}

void setPixelIfVisible(int x, int y, const CRGB &color) {
  /* 图案坐标越界时直接忽略，方便以后画更复杂的图标。 */
  if (x < 0 || x >= WIDTH || y < 0 || y >= HEIGHT) {
    return;
  }
  leds[XY(x, y)] = color;
}

void drawReadyPattern() {
  /* 上电方向测试：四个角用不同颜色点亮，中间亮两点。 */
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
  /* RUNNING：蓝青色沿外框扫描，表示 Codex 正在执行。 */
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
  /* DONE 状态里的 8x8 对勾图案。 */
  setPixelIfVisible(1, 4, color);
  setPixelIfVisible(2, 5, color);
  setPixelIfVisible(3, 6, color);
  setPixelIfVisible(4, 5, color);
  setPixelIfVisible(5, 4, color);
  setPixelIfVisible(6, 3, color);
  setPixelIfVisible(7, 2, color);
}

void drawDone() {
  /* DONE：只显示静态绿色对勾，避免背景光干扰观察。 */
  FastLED.clear();
  drawDoneCheck(CRGB(0, 180, 28));
}

void drawWaiting() {
  /* WAITING：橙黄色脉冲边框 + 感叹号，表示需要用户输入或批准。 */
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
  /* 根据当前状态渲染一帧。loop() 会按 kFrameMs 节奏持续调用它。 */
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
  /* 切换状态时清空上一状态残影，并立即渲染第一帧，减少肉眼延迟。 */
  currentState = state;
  phase = 0;
  FastLED.clear();
  renderState();
}

void sendStateAck(const char *stateName) {
  /* 给电脑端或串口监视器一个可读确认，方便调试协议。 */
  Serial.print("OK STATE ");
  Serial.println(stateName);
}

void handleLine(char *line) {
  /* 解析一整行串口命令。协议保持文本格式，方便 Arduino 串口监视器手动测试。 */
  if (line[0] == '\0') {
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
    /* 亮度限制在 1..160，避免 64 颗灯满亮时电流过高。 */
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
  /* 非阻塞读取串口：每次只处理已经到达的数据，不影响动画刷新。 */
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
      /* 命令太长时丢弃当前行，防止缓冲区溢出。 */
      lineLength = 0;
      Serial.println("ERR LINE_TOO_LONG");
    }
  }
}

void setup() {
  /* 初始化串口和灯板，先显示方向测试，再进入 DONE 待命状态。 */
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
  /* 串口命令优先处理；动画按固定帧间隔刷新。 */
  readSerialLines();

  uint32_t now = millis();
  if (now - lastFrameMs < kFrameMs) {
    return;
  }

  lastFrameMs = now;
  renderState();
}
