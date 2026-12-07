# Performance results

Written by `scripts/perf-gate.sh` on 2026-12-07. Mac15,13 (Apple M3), macOS 26.7.3. Release build, signed: Developer ID, not notarised.

**Pass**, 3 of 11 rows skipped. A skipped row was not measured.

| Metric | Budget | Measured | Result |
|---|---|---|---|
| Idle CPU, event tap not installed | < 0.05 % over 60 s | 0.004 %, 6 wake-ups | pass |
| Idle CPU, event tap installed, no input | < 0.05 % over 60 s, at most 30 wake-ups |  | skipped: no Accessibility access |
| Memory, idle | < 20 MB, 5 s after launch | 10.7 MB | pass |
| Memory, Settings open | < 40 MB | 33.9 MB | pass |
| Launch | median of 10 < 100 ms | 90 ms (87 to 102) | pass |
| Drag handler, CPU time per event | p99 < 20 µs, max < 200 µs | p99 0.5 µs, max 11 µs | pass |
| Preview, until Core Animation has the change | first and p95 < 8 ms | first 4.1 ms, p95 1.8 ms, max 2.9 ms | pass |
| Snap | median < 15 ms, p95 < 40 ms |  | skipped: no Accessibility access |
| App that does not answer | given up < 500 ms, main thread held < 5 ms |  | skipped: no Accessibility access |
| App bundle, universal | < 9 MB | 5.9 MB | pass |
| Download (DMG) | < 4 MB | 3.1 MB | pass |
