<p align="center"><img src="design/icon/logo@2x.png" width="160" alt="CleanerSnap icon"></p>

# CleanerSnap

**Window snapping for macOS: drag to an edge or press a shortcut.**
A small menu bar app for macOS 26 and later. A window takes a half, a third, a quarter or the whole screen.

**[⬇ Download CleanerSnap for macOS](https://github.com/crusell/cleanersnap/releases/latest/download/CleanerSnap.dmg)** · notarized, universal, macOS 26+ · [cleanerapps.dev/snap](https://cleanerapps.dev/snap/) · [Buy me a coffee](https://buymeacoffee.com/crusell)

## Drag a window

| Drop it at | It becomes |
|---|---|
| Left or right edge | That half |
| Top edge | Maximised (the menu bar and Dock stay; this is not full screen) |
| A corner | That quarter |
| Bottom edge, left, centre or right part | That third, full height |

- On a display that is taller than it is wide, the thirds go from top to bottom. Drop at the upper, middle or lower part of the left edge for a third, at the upper or lower part of the right edge for the top or bottom half, and at the bottom edge for the left or right half.
- A preview shows where the window will land. Move away from the edge and nothing happens.
- Drag a snapped window away and it gets its earlier size back.
- Where two displays meet, the preview waits a moment, so you can carry a window across.

## Press a shortcut

| Action | Keys | Action | Keys |
|---|---|---|---|
| Left half | ⌃⌥← | Top left quarter | ⌃⌥U |
| Right half | ⌃⌥→ | Top right quarter | ⌃⌥I |
| Top half | ⌃⌥⌘↑ | Bottom left quarter | ⌃⌥J |
| Bottom half | ⌃⌥⌘↓ | Bottom right quarter | ⌃⌥K |
| Maximise | ⌃⌥↑ | Left third | ⌃⌥D |
| Restore | ⌃⌥↓ | Centre third | ⌃⌥F |
| Centre (same size) | ⌃⌥C | Right third | ⌃⌥G |
| Next display | ⌃⌥⌘→ | | |

- On a display that is taller than it is wide, Left, Centre and Right third are the top, middle and bottom third.
- Press a half again for two thirds, then one third, then a half.
- Halves and thirds can have other sizes, such as 25, 50 and 25 %. Drag the dividers or type the numbers in Settings. Quarters stay quarters.
- Every shortcut can be changed or cleared in Settings. The menu works too. It shows what suits the display you open it on: no fixed sizes where windows are tiled, and top and bottom instead of left and right on a display that is taller than it is wide.

## Install

Open the DMG, drag CleanerSnap to Applications and open it. The welcome guide has two steps:

1. **Accessibility access.** CleanerSnap needs it to move windows. Nothing is read or recorded.
2. **macOS tiling.** macOS also tiles windows at the screen edges. In System Settings › Desktop & Dock, turn off *Drag windows to screen edges to tile* and *Drag windows to menu bar to fill screen*. While the first is on, drag snapping is paused; shortcuts and the menu work. While only the second is on, just the top edge is left to macOS. CleanerSnap never changes system settings.

The only network connection is the update check against GitHub Releases. Updates are signed, and automatic checks can be turned off in Settings.

## Size and speed

Measured on an Apple M3, before Accessibility access was granted: 0.004 % CPU over an idle minute, 10.7 MB of memory. The download is 3.1 MB. All figures are in [performance results](docs/perf-results.md), including those not measured yet.

## Tile a display ![Beta](https://img.shields.io/badge/beta-orange)

Tiling is in beta: it may still get windows wrong. [Tell us](https://github.com/crusell/cleanersnap/issues) if it does.

Press ⌃⌥T and the windows on that display arrange themselves: one main window and the rest beside it. Press it again to stop. Other displays keep working as before.

| Action | Keys |
|---|---|
| Tile this display, on or off | ⌃⌥T |
| Make the window the main one | ⌃⌥↩ |
| Move the edge of the main part | ⌃⌥← ⌃⌥→ |
| Fill the display, and back | ⌃⌥↑ ⌃⌥↓ |
| Float the window, or tile it again | ⌃⌥P |
| Send it to the next display | ⌃⌥⌘→ |
| Keep the app on this display, on or off | ⌃⌥L |

- Drop a window on another one to swap them.
- New windows of an app you keep on a display open there. You can still move them. This works while any display is tiled.
- The first windows get a column each: two, or three on a display at least 2200 points wide. The main window keeps its column, and more windows share the others.
- A display that is taller than it is wide works the same way with three rows.
- A window that cannot get as small as its share gets more room. If there is not enough for all, windows overlap.
- Float a window and new windows of its app float too, also after a restart. Tile one again and they are tiled again.
- Dialogs, windows of a fixed size and windows that cannot be zoomed, such as Finder's copy window, float.
- Each Space has its own arrangement. Windows cannot be sent to another Space, and a floating window does not stay on top: macOS has no public way to do either.
- Not available with Stage Manager on.

## Left out on purpose

- Custom snap areas
- Looks, colours and gaps between windows
- Moving or resizing a window with a key held
- Title bar and window button actions
- Other rules per app, sizes in points and saved layouts
- A key that stops snapping: move away from the edge instead

## Limits

- Not sandboxed, as a sandboxed app cannot move other apps' windows.
- Full-screen windows are not moved.
- With Stage Manager on, a left half may sit under its strip.
- Windows that resize in steps can end a point or two off.

## Build from source

Requirements: macOS 26, Xcode 26 or later and a code-signing identity in your keychain.

```bash
git clone https://github.com/crusell/cleanersnap.git && cd cleanersnap
```

```bash
scripts/bundle.sh && open build/CleanerSnap.app
```

| Command | Does |
|---|---|
| `scripts/bundle.sh` | Builds `build/CleanerSnap.app` |
| `swift test` | Runs the unit tests |
| `scripts/perf-gate.sh` | Measures the app against its budgets (needs the maintainer's certificate for the download size) |
| `scripts/release.sh` | Builds a notarised release, see [Releasing](docs/RELEASING.md) |
| `swift design/icon/render.swift` | Redraws the icon and logo |

`bundle.sh` signs with the identity `Apple Development`. Set `CODESIGN_IDENTITY` to use another one. An ad hoc signed app loses its Accessibility access on every rebuild. How it works is in [Architecture](docs/ARCHITECTURE.md).

## Siblings

- [CleanerShot](https://github.com/crusell/cleanershot): screenshots and screen recording.
- [CleanerEdit](https://github.com/crusell/cleaneredit): a text and Markdown editor.
- [CleanerSharing](https://github.com/crusell/cleanersharing): share one zone of a very wide screen.

## Licence

[MIT](LICENSE) © 2026 Cristoffer Crusell
