# 启动与分享说明

## 每次使用都要手动启动 ps1 吗？

严格来说，需要有一个电脑端桥接程序一直运行。

ESP32-S3 烧录后只能控制灯板，它自己不知道 Codex 什么时候开始运行、什么时候等待批准。Codex 状态来自电脑端 hooks，所以完整链路是：

```text
Codex hooks -> 本地 HTTP 桥接 -> USB 串口 -> ESP32-S3 -> WS2812B
```

因此每次使用状态灯前，需要先启动桥接程序。

## 最简单启动方式

双击项目根目录的：

```text
start-bridge.bat
```

它会自动运行：

```text
start-bridge.ps1
```

并读取：

```text
bridge/config.json
```

如果 `config.json` 不存在，脚本会从 `config.example.json` 自动复制一份。

## 手动命令启动

```powershell
cd E:\EIEsoftware\arduino\Project\codex_status_light
powershell -NoProfile -ExecutionPolicy Bypass -File .\start-bridge.ps1
```

如果想临时指定串口：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start-bridge.ps1 -PortName COM3
```

## 分享给朋友时，他们需要做什么？

不能只烧录就直接获得 Codex 自动状态灯。朋友至少需要三步：

1. 烧录 ESP32-S3 固件。
2. 启动电脑端桥接程序。
3. 在 Codex 桌面端信任项目 hooks。

推荐给朋友的使用流程：

```text
1. 下载或复制 codex_status_light 文件夹
2. Arduino IDE 打开 firmware/codex_status_light/codex_status_light.ino
3. 安装 FastLED
4. 烧录 ESP32-S3
5. 双击 start-bridge.bat
6. 按提示确认 bridge/config.json 里的 COM 口
7. 在 Codex 桌面端打开这个项目文件夹
8. 在设置或 hooks 管理中信任 hooks
9. 开始对话，灯板自动显示 RUNNING / WAITING / DONE
```

## 为什么 config.json 不适合分享？

每个人电脑上的 ESP32-S3 串口号可能不同，例如：

```text
COM3
COM5
COM8
```

所以 `bridge/config.json` 是本机配置文件，不建议提交或分享。项目里保留的是：

```text
bridge/config.example.json
```

朋友第一次运行 `start-bridge.bat` 时，会自动复制出自己的 `bridge/config.json`。

## hooks 配置放在哪里？

分享版项目内置：

```text
codex_status_light/.codex/hooks.json
```

这个文件使用相对路径调用：

```text
.\hooks\codex-status-hook.ps1
```

因此朋友把 `codex_status_light` 放到任意目录，只要 Codex 打开的项目根目录是 `codex_status_light`，hooks 就能找到脚本。

## 能不能真正做到“烧录后就能用”？

如果意思是“灯板上电后显示默认图案”，可以，ESP32 固件烧录后会上电显示 `DONE`。

如果意思是“Codex 对话状态自动同步到灯板”，不行，仍然需要电脑端桥接程序和 Codex hooks。原因是 Codex 运行在电脑上，ESP32-S3 不能自己读取 Codex 桌面端状态。

## 后续可以继续优化

可以把启动体验做得更像普通软件：

- 做一个 Windows 托盘程序，开机自启，自动连接串口。
- 做一个安装脚本，把桥接程序注册到 Windows 启动项。
- 做一个小配置界面，让朋友选择 COM 口和亮度。
- 做一个发布包，只保留固件、桥接、启动脚本和说明文档。
