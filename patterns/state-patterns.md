# Codex Status Light Patterns

This file documents the first built-in 8x8 states. The firmware owns these
animations, so the bridge only needs to send text commands.

## RUNNING

Meaning: Codex is actively working.

Visual:
- Cyan/blue perimeter sweep.
- Faint center glow.
- Continuous motion at about 30 FPS.

Command:

```text
STATE RUNNING
```

## DONE

Meaning: Codex has finished the current run.

Visual:
- Static bright green check mark.
- No background fill.

Command:

```text
STATE DONE
```

## WAITING

Meaning: Codex is waiting for user input, approval, or attention.

Visual:
- Orange/yellow pulsing border.
- Bright exclamation mark in the center.

Command:

```text
STATE WAITING
```

## Maintenance Commands

```text
PING
BRIGHTNESS 48
CLEAR
```

`PING` returns:

```text
PONG CODEX_STATUS_LIGHT
```
