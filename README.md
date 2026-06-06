# Codex Status Light

`ESP32-S3 + WS2812B 8x8` Codex 状态指示灯。第一版用电脑端本地 HTTP 桥接程序把状态发到 ESP32，ESP32 再驱动灯板显示三种状态。

## 状态

| 状态 | 含义 | HTTP 接口 | 串口命令 |
| --- | --- | --- | --- |
| `RUNNING` | 正在运行 | `/state/running` | `STATE RUNNING` |
| `DONE` | 运行完成 | `/state/done` | `STATE DONE` |
| `WAITING` | 等待输入/批准 | `/state/waiting` | `STATE WAITING` |

辅助接口：

| 功能 | HTTP 接口 | 串口命令 |
| --- | --- | --- |
| 清空 | `/clear` | `CLEAR` |
| 亮度 | `/brightness?value=48` | `BRIGHTNESS 48` |

## 项目结构

```text
codex_status_light/
  firmware/
    codex_status_light/
      codex_status_light.ino
  bridge/
    codex-status-light.ps1
    config.example.json
  patterns/
    state-patterns.md
  README.md
```

## 硬件接线

| 项目 | 配置 |
| --- | --- |
| 主控 | ESP32-S3 |
| 灯板 | WS2812B 8x8 64灯 |
| 数据脚 | GPIO18 |
| 电源 | 5V |
| 共地 | ESP32-S3 GND 和灯板 GND 必须连接 |
| 颜色顺序 | GRB |
| 映射 | `index = y * WIDTH + x` |

建议先用低亮度测试。64 颗 WS2812B 满亮电流很高，正式使用时请给灯板单独稳定供电，并和 ESP32-S3 共地。

## 烧录固件

1. Arduino IDE 打开：

```text
E:\EIEsoftware\arduino\Project\codex_status_light\firmware\codex_status_light\codex_status_light.ino
```

2. 选择你的 ESP32-S3 开发板。
3. 安装 `FastLED` 库。
4. 编译并烧录。
5. 打开串口监视器，波特率选择 `115200`。
6. 上电后会先显示四角方向测试图案，然后进入 `DONE` 状态，并输出：

```text
READY CODEX_STATUS_LIGHT
```

## 手动串口测试

在 Arduino 串口监视器里发送：

```text
STATE RUNNING
STATE DONE
STATE WAITING
BRIGHTNESS 48
CLEAR
```

每条命令以换行结束。

## 查找 COM 口

在 PowerShell 中运行：

```powershell
[System.IO.Ports.SerialPort]::GetPortNames()
```

也可以在 Windows 设备管理器里查看 ESP32-S3 对应的 COM 口，例如 `COM5`。

## 启动电脑端桥接

最简单方式是双击项目根目录的：

```text
start-bridge.bat
```

也可以手动启动。

复制配置文件：

```powershell
Copy-Item .\bridge\config.example.json .\bridge\config.json
```

编辑 `bridge\config.json`，把 `portName` 改成你的 ESP32-S3 串口，例如：

```json
{
  "portName": "COM5",
  "baudRate": 115200,
  "listenPrefix": "http://127.0.0.1:8765/",
  "defaultBrightness": 48
}
```

启动桥接：

```powershell
powershell -ExecutionPolicy Bypass -File .\bridge\codex-status-light.ps1
```

如果不想创建 `config.json`，也可以直接传参数：

```powershell
powershell -ExecutionPolicy Bypass -File .\bridge\codex-status-light.ps1 -PortName COM5
```

## HTTP 测试

桥接启动后，用浏览器打开：

```text
http://127.0.0.1:8765/state/running
http://127.0.0.1:8765/state/done
http://127.0.0.1:8765/state/waiting
http://127.0.0.1:8765/brightness?value=48
http://127.0.0.1:8765/clear
http://127.0.0.1:8765/status
```

也可以用 PowerShell：

```powershell
Invoke-RestMethod http://127.0.0.1:8765/state/running
Invoke-RestMethod http://127.0.0.1:8765/state/done
Invoke-RestMethod http://127.0.0.1:8765/state/waiting
```

正常返回类似：

```json
{"ok":true,"state":"RUNNING"}
```

## 关于 Codex 状态自动识别

当前版本已经增加 Codex hooks 接入方案。项目根目录的 `.codex/hooks.json` 会把 Codex 生命周期事件转发到本地桥接接口：

```text
Codex hooks -> http://127.0.0.1:8765/state/... -> PowerShell 桥接 -> USB 串口 -> ESP32-S3 -> WS2812B
```

详细状态映射和使用方法见：

```text
codex_status_light/docs/status-display-hooks.md
```

关于每次启动、分享给朋友、为什么不能只烧录就自动同步 Codex 状态，见：

```text
codex_status_light/docs/share-and-startup.md
```

## 故障排查

- 桥接提示串口打不开：确认 COM 口正确，并关闭 Arduino 串口监视器。
- 灯不亮：确认 5V、GND、GPIO18，尤其是 ESP32-S3 和灯板共地。
- 颜色不对：确认灯板是 `GRB`；如果你的灯板不同，需要改固件里的 `COLOR_ORDER`。
- 图案方向不对：当前映射是 `index = y * WIDTH + x`，如果灯板是蛇形走线，需要调整 `XY()`。
- HTTP 访问失败：确认桥接窗口仍在运行，并监听 `http://127.0.0.1:8765/`。
