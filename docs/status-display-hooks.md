# Codex Hooks 状态显示说明

本项目可以用 Codex hooks 自动驱动状态灯。整体链路是：

```text
Codex 生命周期事件
  -> .codex/hooks.json
  -> codex_status_light/hooks/codex-status-hook.ps1
  -> http://127.0.0.1:8765/state/...
  -> bridge/codex-status-light.ps1
  -> USB 串口
  -> ESP32-S3
  -> WS2812B 8x8 灯板
```

## 前置条件

1. ESP32-S3 已烧录 `firmware/codex_status_light/codex_status_light.ino`。
2. `bridge/config.json` 里的 `portName` 已改成实际串口，例如 `COM5`。
3. 桥接程序已启动：

```powershell
powershell -ExecutionPolicy Bypass -File .\bridge\codex-status-light.ps1
```

4. Codex hooks 已启用。官方文档说明 hooks 默认启用；如果你显式关闭过，需要在 `config.toml` 中恢复：

```toml
[features]
hooks = true
```

## 项目级 hooks 配置

项目根目录已经增加：

```text
E:\EIEsoftware\arduino\Project\.codex\hooks.json
```

Codex 会在受信任项目中读取这个文件。首次运行或 hooks 改动后，Codex 可能要求你在 `/hooks` 中审查并信任这些 hook。

## 状态映射

| Codex 事件 | 灯板状态 | 说明 |
| --- | --- | --- |
| `SessionStart` | `DONE` | 新会话/恢复会话后进入待命完成态 |
| `UserPromptSubmit` | `RUNNING` | 用户提交新请求，Codex 开始工作 |
| `PreToolUse` | `RUNNING` | 即将调用工具，保持运行态 |
| `PermissionRequest` | `WAITING` | 需要用户批准，例如高权限命令或网络/文件权限 |
| `PostToolUse` | `RUNNING` | 工具执行完，Codex 继续思考或整理 |
| `Stop` | `DONE` | 本轮回复结束 |

## 三种灯光语义

### RUNNING

表示 Codex 正在执行任务。灯板显示蓝青色边框扫描和中心呼吸点。

触发接口：

```text
http://127.0.0.1:8765/state/running
```

桥接程序本身的健康检查/接口说明：

```text
http://127.0.0.1:8765/status
```

### WAITING

表示 Codex 等待输入或批准。灯板显示橙黄色脉冲边框和感叹号。

触发接口：

```text
http://127.0.0.1:8765/state/waiting
```

### DONE

表示 Codex 本轮运行完成。灯板只显示静态绿色对勾，不显示背景。

触发接口：

```text
http://127.0.0.1:8765/state/done
```

## 手动测试 hooks 转发脚本

不用启动 Codex，也可以直接测试 hook 脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State running
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State waiting
powershell -NoProfile -ExecutionPolicy Bypass -File .\hooks\codex-status-hook.ps1 -State done
```

如果桥接程序没有启动，hook 脚本不会报错阻塞 Codex，只会把错误写入：

```text
%TEMP%\codex-status-light-hook.log
```

成功触发时也会写入类似日志，方便确认 hooks 是否真的运行：

```text
[2026-06-06 14:30:00] state=running ok uri=http://127.0.0.1:8765/state/running
```

## 注意事项

- hooks 只负责触发状态，不负责启动桥接程序；使用前请先打开 `bridge/codex-status-light.ps1`。
- 非托管 command hook 首次运行前需要信任；在 Codex CLI 中使用 `/hooks` 查看和信任。
- 如果多个 hooks 文件同时存在，Codex 会加载所有匹配的 hooks，不会用项目级配置覆盖用户级配置。
- 当前三态是极简版本：`RUNNING`、`WAITING`、`DONE`。后续可以继续扩展 `ERROR`、`TESTING`、`EDITING`、`COMPACTING` 等状态。
