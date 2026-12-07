# Architecture

`SnapCore` makes all decisions and is tested without windows. `CleanerSnap` is a thin shell around it.

## Detecting a window drag

- A listen-only event tap receives the left mouse button going down, dragging and going up. Its handler feeds `DragTracker` and does nothing slow.
- When the button goes down, WindowServer is asked on a separate queue which window is under the pointer. That is the baseline. Asking at the first movement would be cheaper, but a quickly flicked window may then already have moved, and would look as if it stood still. Measured with 37 windows on screen: 0.6 ms of CPU time per click in CleanerSnap (95th percentile 0.8 ms) and 2 ms until the answer, part of which is work in WindowServer. The first click after launch takes longer.
- When the pointer is in a zone, the same window is looked at again. Same size and moved by more than 2 pt: it is a window drag, and that is not questioned again during the gesture. Another size: the user is resizing, and nothing happens until the next click. Not moved: undecided, and looked at again at least 30 ms later, once after the last mouse event.
- The distance is not compared with the pointer's. macOS stops windows below the menu bar, and they lag behind quick drags.
- If the button is released before it is decided, the gesture stays open for the next answers and then snaps or is dropped. A new click cancels it.
- At an edge that leads to another display, the preview waits 150 ms. Releasing before that does not snap.
- A window that CleanerSnap had snapped is also looked at outside the zones, up to ten times per gesture, so it gets its earlier size back when it is dragged away. That resize comes after the decision, so it is never taken for one by the user.

## macOS tiling

While macOS tiles windows on edge drags itself, drag snapping is paused. The settings are read from `com.apple.WindowManager`, where a missing key means on. They are never changed. To snap anyway:

    defaults write org.cleanersnap.CleanerSnap IgnoreSystemTiling -bool true
