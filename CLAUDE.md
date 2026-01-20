# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build Commands

```bash
# Build release
xcodebuild -scheme WhatsInTheBackground -configuration Release

# Build debug
xcodebuild -scheme WhatsInTheBackground -configuration Debug

# Open in Xcode
open WhatsInTheBackground.xcodeproj
```

## Requirements

- macOS 13.0+
- Non-sandboxed (required for `lsof` and `kill()` system calls)

## Architecture

This is a native SwiftUI macOS app that monitors processes listening on TCP ports and detects stuck/zombie processes.

### Data Flow

```
PortScanner (lsof -iTCP)  ──┐
                            ├──▶ ProcessListViewModel ──▶ ContentView
StuckProcessScanner (ps)  ──┘
```

### Key Components

**Services (Actor-based)**
- `PortScanner`: Runs `lsof -iTCP -sTCP:LISTEN` to find listening processes, enriches with `ps` for command line/parent info
- `StuckProcessScanner`: Runs `ps aux` to find processes in U (uninterruptible) or Z (zombie) state
- `ProcessKiller`: Uses Darwin's `kill()` system call for SIGTERM/SIGKILL

**Models**
- `ListeningProcess`: Unified model for both port-listening and stuck processes, distinguished by `processType` enum
- `ProcessGroup`: Groups processes by parent app or working directory
- `GroupingMode`: Flat, By Parent App, By Directory

**ViewModel**
- `ProcessListViewModel`: Main state container, uses `@AppStorage` for persistent settings (grouping mode, collapsed sections, hidden process IDs)

**Views**
- `ContentView`: Main view with toolbar, search, collapsible sections (User/Stuck/System/Hidden)
- `ProcessRowView`: Expandable row showing process details, kill buttons
- `CollapsibleSection`/`GroupSectionView`: Reusable section containers

### Process Classification

User vs System processes determined by:
- User: `root` or `_*` prefix
- Path: `/System/`, `/usr/libexec/`, `/usr/sbin/`
- Known system process names (hardcoded list in `ListeningProcess.isSystemProcess`)

### Persistence

Uses `@AppStorage` for:
- Grouping mode
- Section collapsed states
- Hidden process IDs (name + path as stable identifier)
