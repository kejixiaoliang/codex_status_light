# Codex Hooks 状态显示说明

本项目通过 Codex hooks 自动驱动状态灯。

## 链路

```text
Codex 生命周期事件
  -> .codex/hooks.json
  -> hooks/codex-status-hook.ps1
  -> http://127.0.0.1:8765/state/...
  -> bridge/codex-status-light.ps1
  -> USB 串口
  -> ESP32-S3
  -> WS2812B 8x8 灯板
```

## 前置条件

1. ESP32-S3 已烧录最新固件，固件需要支持 `PING`。
2. `start-bridge.bat` 或 `bridge/codex-status-light.ps1` 正在运行。
3. 浏览器访问 `http://127.0.0.1:8765/status` 能看到桥接状态。
4. Codex 桌面端/CLI 已信任项目 hooks。

## 状态映射

| Codex 事件 | 灯板状态 | 说明 |
| --- | --- | --- |
| `SessionStart` | `DONE` | 新会话/恢复会话后进入完成待命态 |
| `UserPromptSubmit` | `RUNNING` | 用户提交新请求，Codex 开始工作 |
| `PreToolUse` | `RUNNING` | 即将调用工具，保持运行态 |
| `PermissionRequest` | `WAITING` | 需要用户批准，例如高权限命令 |
| `PostToolUse` | `RUNNING` | 工具执行完，Codex 继续处理 |
| `Stop` | `DONE` | 本轮回复结束 |

## 三种灯光语义

### RUNNING

表示 Codex 正在执行任务。灯板显示蓝青色扫描动画。

```text
http://127.0.0.1:8765/state/running
```

### WAITING

表示 Codex 等待输入或批准。灯板显示橙黄色脉冲边框和感叹号。

```text
http://127.0.0.1:8765/state/waiting
```

### DONE

表示 Codex 本轮运行完成。灯板只显示静态绿色对勾，不显示背景。

```text
http://127.0.0.1:8765/state/done
```

## 手动测试 hook 脚本

在项目根目录运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State running
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State waiting
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State done
```

日志位置：

```text
%TEMP%\codex-status-light-hook.log
```

成功触发时会看到类似：

```text
[2026-06-06 14:30:00] state=running ok uri=http://127.0.0.1:8765/state/running
```

如果桥接程序没有启动，hook 脚本不会阻塞 Codex，只会把错误写入日志。

## 注意事项

- hooks 只负责触发状态，不负责启动桥接程序。
- 使用前请先启动 `start-bridge.bat`。
- 首次使用或 hooks 文件变化后，需要在 Codex 中重新信任 hooks。
- 如果灯不变化，先确认 `http://127.0.0.1:8765/status` 正常。
