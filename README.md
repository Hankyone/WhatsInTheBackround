# WhatsInTheBackground

A native macOS app that shows all processes listening on network ports and stuck/zombie processes, with the ability to kill them.

![Screenshot](SCR-20260119-skcd-2.png)

## Features

- **See what's listening** — View all processes with open TCP ports at a glance
- **Detect stuck processes** — Find hung processes in uninterruptible (U) or zombie (Z) state
- **Process details** — Name, PID, executable path, working directory, command line, parent process
- **Group by parent app or directory** — Organize related processes together
- **Kill processes** — Graceful (SIGTERM) or force kill (SIGKILL) with confirmation
- **Hide processes** — Tuck away processes you don't care about
- **System processes** — Automatically separated into their own collapsible section
- **Search** — Filter by name, port, path, or directory

## Requirements

- macOS 13.0+
- Non-sandboxed (required for `lsof` and sending signals)

## Building

Open `WhatsInTheBackground.xcodeproj` in Xcode and build, or:

```bash
xcodebuild -scheme WhatsInTheBackground -configuration Release
```

## How it works

- Uses `lsof -iTCP -sTCP:LISTEN` to find listening processes
- Uses `ps aux` to detect stuck processes (state U or Z)
- Uses `ps` to get command line and parent process info
- Uses Darwin's `kill()` system call to terminate processes

## License

MIT
