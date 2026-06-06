# 启动与分享说明

## 每次使用都要启动桥接程序吗？

要。

ESP32-S3 烧录后只能控制灯板，它不能自己知道 Codex 的运行状态。Codex 运行在电脑上，所以需要电脑端桥接程序常驻：

```text
Codex hooks -> 本地 HTTP 桥接 -> USB 串口 -> ESP32-S3 -> WS2812B
```

最简单的启动方式是双击：

```text
start-bridge.bat
```

## 新版启动体验

新版桥接程序支持自动发现串口：

1. 枚举当前电脑上的 COM 口。
2. 逐个发送 `PING`。
3. 找到返回 `PONG CODEX_STATUS_LIGHT` 的 ESP32-S3。
4. 自动连接并开始监听 `http://127.0.0.1:8765/`。

默认配置：

```json
{
  "portName": "auto",
  "baudRate": 115200,
  "listenPrefix": "http://127.0.0.1:8765/",
  "defaultBrightness": 48
}
```

如果你想跳过扫描，也可以把 `portName` 固定成 `COM3`、`COM5` 之类。

## 断线重连

桥接程序会在发送状态时检查串口。如果 ESP32-S3 被拔掉、重插，下一次状态请求会：

1. 发现当前串口写入失败。
2. 关闭旧串口。
3. 重新扫描可用 COM 口。
4. 找到状态灯后重发当前命令。

这意味着通常不需要重启桥接程序。

## 分享给朋友时，他们需要做什么？

朋友不能只烧录就直接获得 Codex 自动状态灯。推荐流程：

```text
1. 下载或复制 codex_status_light 文件夹
2. Arduino IDE 打开 firmware/codex_status_light/codex_status_light.ino
3. 安装 FastLED
4. 烧录 ESP32-S3
5. 双击 start-bridge.bat
6. 打开 http://127.0.0.1:8765/status 确认桥接状态
7. 在 Codex 桌面端打开这个项目文件夹
8. 信任项目 hooks
9. 开始对话，灯板自动显示 RUNNING / WAITING / DONE
```

## config.json 为什么不提交？

`bridge/config.json` 是本机配置，每个人的串口号、亮度习惯可能不同，所以项目用 `.gitignore` 忽略它。

项目只提交：

```text
bridge/config.example.json
```

第一次运行 `start-bridge.bat` 时，会自动复制出本机的 `bridge/config.json`。

## 项目级 hooks

分享版项目内置：

```text
.codex/hooks.json
```

它使用相对路径调用：

```text
.\hooks\codex-status-hook.ps1
```

因此朋友可以把项目放到任意目录，只要 Codex 打开的项目根目录是 `codex_status_light`，hooks 就能找到脚本。

## 能不能真正做到“烧录后就能用”？

分两种情况：

- 只想让灯板上电显示默认图案：可以，烧录后就能显示 `DONE`。
- 想让 Codex 对话状态自动同步到灯板：不可以，还需要电脑端桥接程序和 Codex hooks。

## 后续可做成安装包

以后可以继续优化成：

- Windows 托盘程序
- 开机自启
- 图形化选择 COM 口和亮度
- 一键烧录/一键配置 hooks 的安装向导
