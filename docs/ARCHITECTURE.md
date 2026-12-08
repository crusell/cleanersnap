# Architecture

`SnapCore` makes all decisions and is tested without windows. `CleanerSnap` is a thin shell around it.

## Coordinates and displays

- Everything is in global points: origin at the top left of the primary display, y down. Only AppKit counts from the bottom; `Displays.swift` converts.
- The display list is read again for every drag and shortcut, so a moved Dock or a rearranged display needs no tracking.
- Zones lie along the true screen edges. Targets are cut from the visible frame, without the menu bar and the Dock. A `Display` carries the sizes the user has chosen for halves and thirds. A display taller than it is wide is standing: its thirds are rows, dropped at the left edge, top and bottom halves are at the right edge, and left and right halves at the bottom edge.

## Detecting a window drag

- A listen-only event tap receives the left mouse button going down, dragging and going up. Its handler feeds `DragTracker` and does nothing slow.
- When the button goes down, WindowServer is asked on a separate queue which window is under the pointer. That is the baseline. Asking at the first movement would be cheaper, but a quickly flicked window may then already have moved, and would look as if it stood still. Measured with 37 windows on screen: 0.6 ms of CPU time per click in CleanerSnap (95th percentile 0.8 ms) and 2 ms until the answer, part of which is work in WindowServer. The first click after launch takes longer.
- When the pointer is in a zone, the same window is looked at again. Same size and moved by more than 2 pt: it is a window drag, and that is not questioned again during the gesture. Another size: the user is resizing, and nothing happens until the next click. Not moved: undecided, and looked at again at least 30 ms later, once after the last mouse event.
- The distance is not compared with the pointer's. macOS stops windows below the menu bar, and they lag behind quick drags.
- If the button is released before it is decided, the gesture stays open for the next answers and then snaps or is dropped. A new click cancels it.
- At an edge that leads to another display, the preview waits 150 ms. Releasing before that does not snap.
- A window that CleanerSnap had snapped is also looked at outside the zones, up to ten times per gesture, so it gets its earlier size back when it is dragged away. That resize comes after the decision, so it is never taken for one by the user.
- macOS can disable the tap. The drag is then dropped, the preview hidden and the tap enabled again. It is also checked after waking, when the session becomes active and when the menu opens.

## Moving windows

- All Accessibility calls run on one queue of their own, with a timeout of 0.4 s. An app that does not answer is skipped for 2 s, and jobs older than 1 s are dropped. The main thread never waits for another app.
- Shortcuts and the menu act on the focused window of the app in front. A drag acts on the window whose frame matches the dragged one. Full-screen windows, sheets and dialogs are left alone.
- The frame is set, read back, and looked at again after 100 ms. A window that refuses the size stays at the edges it was meant for, within the visible frame.
- The earlier frame of a snapped window is kept for Restore and for dragging it away: at most 50 windows, until their app quits.

## Accessibility access

- With access: the tap runs and the shortcuts are registered. Without: neither, so the keys reach other apps.
- It is checked at launch, when macOS announces a change, when the menu opens, at every snap, and once a second while the welcome guide is open. No timer runs otherwise.
- If macOS refuses the tap although access is granted, the menu and the guide say that a relaunch is needed.

## Tiling a display (beta)

- `Tiling` and `TileOrder` in SnapCore decide where windows go. `Tiler` (main thread) hears that something may have changed; `WindowMover+Tiling` does the work on the `ax` queue.
- There are no events, only passes. Each pass compares WindowServer's list of windows on screen with where they belong, so a missed notification is made good by the next pass. That list holds only the visible Spaces, which gives each Space its own layout without a Spaces API.
- A window is matched with its Accessibility element by app and frame, and the match is checked before every move. While a window is animated the two differ, and it is left alone.
- Moved and resized notifications are not observed, so our own moves cause no passes. A drag ends with the event tap hearing the button.
- While the Space changes, WindowServer lists the windows of both Spaces and slides them across the screen. So a pass acts only once two looks agree, and waits longer after windows have slid.
- There is no way to ask for a window's smallest size. A window that stays larger than its tile when asked twice shows it, and the layout then gives it that much. A window floats if it had to be put back more than three times in two seconds.
- On a locked screen apps do not tell where their windows are, so nothing is done.
- With no display tiled there are no observers and no timers. `--bench-tile` tests it with windows of its own.

## macOS tiling

While macOS tiles windows on edge drags itself (`EnableTilingByEdgeDrag`), drag snapping is paused. If only its menu bar setting is on (`EnableTopTilingByEdgeDrag`), just the menu bar area is left to macOS. The settings are read from `com.apple.WindowManager` and never changed. A missing key means on, except that a missing menu bar setting follows the edge setting, as System Settings shows it. To snap anyway:

    defaults write org.cleanersnap.CleanerSnap IgnoreSystemTiling -bool true
