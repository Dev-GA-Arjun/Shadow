# Shadow for Windows

Shadow is a small, transparent desktop cat built with Godot 4.7.2. Version 1.0.0 keeps the existing ink-cat artwork and modular rig. It is not activity-aware.

## Install

1. Run `build/release/Shadow-1.0.0-win64.exe` from this workspace, or download that asset when the v1.0.0 release is published.
2. Use 64-bit Windows 10 or 11.
3. Shadow opens as a borderless, transparent, always-on-top 640 × 420 window. Only Shadow is drawn; the rest of the window is transparent.

The Windows build is not code-signed. Windows may show a SmartScreen prompt.

## Controls

- **Hold the left mouse button on Shadow for 3 seconds** to activate chasing. Shadow watches the pointer during the hold and briefly twitches both ears when chase activates.
- Keep holding to move Shadow toward the pointer. Releasing immediately stops chase and returns Shadow to relaxed behavior.
- **Right-click Shadow** for Idle, Sit, Sleep, Always on Top, Hide, and Quit.
- **Scroll over Shadow's head** to pet.
- **Hide** minimizes Shadow to the taskbar. Restore it from its taskbar button.
- **P** pauses or resumes interaction while the window has focus.
- **Esc**, **Q**, **F12**, or **Alt+F4** quits while the window has focus.

Transparent areas outside Shadow's hit polygon pass mouse input to applications underneath. During an active hold, Shadow temporarily captures input across its small window so it can keep following the pointer. Since the window is click-through elsewhere, the initial hold must begin on Shadow; starting a hold over another application would require a system-wide mouse hook.

## Build from source

1. Install Godot 4.7.2 and its matching Windows Desktop export templates.
2. Open `project.godot` in Godot.
3. Run `scenes/desktop/desktop_pet.tscn` for the desktop pet or `scenes/preview/buddy_preview.tscn` to inspect the rig and animations.
4. Export the **Windows Desktop** preset to `build/release/Shadow-1.0.0-win64.exe`.

The release executable is x86_64, embeds its project data, and is unsigned. Use `Alt+F4` if you need to close the running pet quickly.

## Limitations and safety

- Shadow does not monitor which applications are active. It does not record keystrokes, inspect documents, or send telemetry.
- Automatic hiding for fullscreen applications is not implemented. Detecting other applications' fullscreen windows requires Windows-level foreground-window inspection.
- There is no system-tray icon in v1.0.0. Godot does not provide a built-in Windows notification-area API; a tray icon would require native Windows interop or an extension. Hide/minimize and restore through the taskbar instead.
- A long press started outside Shadow cannot be detected while transparent areas are passing input to other applications. A reliable global mouse hook would require native Windows integration and is not included.
- Per-pixel transparency and taskbar restore behavior should be checked on the target Windows installation.
- This workspace contains no Git repository metadata or configured remote, so the exported build has not been published as a GitHub release.

## Future direction: activity-aware Shadow

The longer-term direction is local, privacy-conscious activity awareness:

- Recognize coding applications such as VS Code and Godot locally.
- Offer happy or interested reactions during coding activity.
- Sleep after an extended period of inactivity and wake when the user returns.
- Do not log keystrokes, inspect documents, transmit activity data, or collect unrelated information.

These are future goals, not features of v1.0.0.
