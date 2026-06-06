# Codex Status Light

ESP32-S3 + WS2812B 8x8 Codex 状态指示灯。

它可以把 Codex 桌面端/CLI hooks 的运行状态同步到一块 8x8 WS2812B 灯板：

```text
Codex hooks -> PowerShell 本地桥接 -> USB 串口 -> ESP32-S3 -> WS2812B 8x8
```

## 效果状态

| 状态 | 含义 | 灯板效果 |
| --- | --- | --- |
| `RUNNING` | Codex 正在运行或调用工具 | 蓝青色扫描动画 |
| `WAITING` | 等待用户输入或批准 | 橙黄色边框 + 感叹号 |
| `DONE` | 本轮任务完成 | 静态绿色对勾，无背景 |

## 快速开始

### 1. 烧录 ESP32-S3

用 Arduino IDE 打开：

```text
firmware/codex_status_light/codex_status_light.ino
```

安装 `FastLED` 库，选择你的 ESP32-S3 开发板，然后编译并烧录。

硬件默认配置：

| 项目 | 默认值 |
| --- | --- |
| 灯板 | WS2812B 8x8 64灯 |
| 数据脚 | GPIO18 |
| 颜色顺序 | GRB |
| 坐标映射 | `index = y * WIDTH + x` |

### 2. 启动电脑端桥接

插上 ESP32-S3，然后双击：

```text
start-bridge.bat
```

新版桥接程序默认会自动扫描串口。`bridge/config.example.json` 里的默认配置是：

```json
{
  "portName": "auto",
  "baudRate": 115200,
  "listenPrefix": "http://127.0.0.1:8765/",
  "defaultBrightness": 48
}
```

如果你想固定某个串口，把 `bridge/config.json` 改成类似：

```json
{
  "portName": "COM3",
  "baudRate": 115200,
  "listenPrefix": "http://127.0.0.1:8765/",
  "defaultBrightness": 48
}
```

### 3. 测试灯板

桥接启动后，在浏览器打开：

```text
http://127.0.0.1:8765/state/running
http://127.0.0.1:8765/state/waiting
http://127.0.0.1:8765/state/done
http://127.0.0.1:8765/status
```

如果灯板跟着变化，硬件、串口和桥接链路就通了。

### 4. 信任 Codex hooks

项目内置 hooks 配置：

```text
.codex/hooks.json
```

在 Codex 桌面端/CLI 中信任该项目 hooks 后，Codex 对话会自动触发状态灯。

## 重要特性

- 串口自动发现：桥接程序会扫描 COM 口，并通过 `PING` / `PONG CODEX_STATUS_LIGHT` 识别设备。
- 断线自动重连：ESP32-S3 被拔插后，下一次状态请求会自动重新扫描并连接。
- 分享友好：朋友拿到项目后通常只需要烧录固件、双击启动桥接、信任 hooks。
- 本机配置隔离：`bridge/config.json` 会被 Git 忽略，每个人可以保留自己的串口配置。

## HTTP 接口

| 功能 | URL |
| --- | --- |
| 正在运行 | `/state/running` |
| 等待输入/批准 | `/state/waiting` |
| 运行完成 | `/state/done` |
| 清空灯板 | `/clear` |
| 设置亮度 | `/brightness?value=48` |
| 查看桥接状态 | `/status` |

完整地址示例：

```text
http://127.0.0.1:8765/state/running
```

## 串口协议

ESP32 固件支持这些文本命令，每条命令以换行结束：

```text
PING
STATE RUNNING
STATE WAITING
STATE DONE
BRIGHTNESS 48
CLEAR
```

`PING` 会返回：

```text
PONG CODEX_STATUS_LIGHT
```

桥接程序就是靠这个响应自动识别设备。

## 项目结构

```text
codex_status_light/
  .codex/
    hooks.json
  bridge/
    codex-status-light.ps1
    config.example.json
  docs/
    share-and-startup.md
    status-display-hooks.md
  firmware/
    codex_status_light/
      codex_status_light.ino
  hooks/
    codex-status-hook.ps1
  patterns/
    state-patterns.md
  start-bridge.bat
  start-bridge.ps1
  README.md
```

## 更多文档

- [启动与分享说明](docs/share-and-startup.md)
- [Codex hooks 状态显示说明](docs/status-display-hooks.md)
- [灯板图案说明](patterns/state-patterns.md)

## 故障排查

### 桥接程序找不到设备

确认：

- ESP32-S3 已插上电脑。
- 固件已经重新烧录到包含 `PING` 命令的版本。
- Arduino 串口监视器、串口模拟器等工具没有占用同一个 COM 口。
- 灯板桥接窗口不是旧版本。

### 串口访问被拒绝

通常是 COM 口被占用。关闭：

- Arduino IDE 串口监视器
- 串口模拟器
- 其他桥接窗口

然后重新运行 `start-bridge.bat`。

### hooks 已信任但灯不变

先手动访问：

```text
http://127.0.0.1:8765/status
```

如果桥接正常，再查看 hook 日志：

```text
%TEMP%\codex-status-light-hook.log
```

### 灯板方向不对

当前固件使用：

```cpp
index = y * WIDTH + x;
```

如果你的灯板是蛇形走线，需要修改固件里的 `XY()` 函数。
