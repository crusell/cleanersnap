"""Judges the output of scripts/measure.sh against the budgets and writes a Markdown report.

Usage: perf_gate.py RESULTS.jsonl REPORT.md MACHINE SIGNING
Exit status 1 if a row fails or was not measured. Skipped rows are no pass, but do not fail the gate.
"""
import datetime
import json
import pathlib
import statistics
import sys

results, report, machine, signing = sys.argv[1:]
lines = [json.loads(line) for line in pathlib.Path(results).read_text().splitlines() if line.startswith("{")]
trusted = any(line.get("trusted") for line in lines)
rows = []


def last(bench):
    return next((line for line in reversed(lines) if line.get("bench") == bench), None)


def row(metric, budget, data, judge, skip=None):
    """judge turns the data into (measured text, whether it is within budget)."""
    if skip:
        rows.append((metric, budget, "", "skipped: " + skip))
        return
    try:
        measured, ok = judge(data)
    except (KeyError, TypeError, statistics.StatisticsError):  # missing, or the benchmark reported an error
        measured, ok = "no data", False
    rows.append((metric, budget, measured, "pass" if ok else "**FAIL**"))


no_access = None if trusted else "no Accessibility access"
idle = last("idle")
row("Idle CPU, event tap not installed", "< 0.05 % over 60 s", idle,
    lambda d: (f"{d['cpu_percent']:.3f} %, {d['wakeups']} wake-ups", d["cpu_percent"] < 0.05),
    "access is granted, so the tap is installed" if trusted else None)
row("Idle CPU, event tap installed, no input", "< 0.05 % over 60 s, at most 30 wake-ups", idle,
    lambda d: (f"{d['cpu_percent']:.3f} %, {d['wakeups']} wake-ups", d["cpu_percent"] < 0.05 and d["wakeups"] <= 30), no_access)
row("Memory, idle", "< 20 MB, 5 s after launch", idle, lambda d: (f"{d['footprint_mb']:.1f} MB", d["footprint_mb"] < 20))
row("Memory, Settings open", "< 40 MB", last("settings"), lambda d: (f"{d['footprint_mb']:.1f} MB", d["footprint_mb"] < 40))
launches = [line["ms"] for line in lines if line.get("bench") == "launch"]
row("Launch", "median of 10 < 100 ms", launches,
    lambda d: (f"{statistics.median(d):.0f} ms ({min(d):.0f} to {max(d):.0f})", len(d) == 10 and statistics.median(d) < 100))
row("Drag handler, CPU time per event", "p99 < 20 µs, max < 200 µs", last("handler"),
    lambda d: (f"p99 {d['p99_us']:.1f} µs, max {d['max_us']:.0f} µs", d["p99_us"] < 20 and d["max_us"] < 200
               and d["commits"] == 10_000 and d["previews"] == 20_000))
row("Preview, until Core Animation has the change", "first and p95 < 8 ms", last("preview"),
    lambda d: (f"first {d['first_ms']:.1f} ms, p95 {d['p95_ms']:.1f} ms, max {d['max_ms']:.1f} ms", d["p95_ms"] < 8 and d["first_ms"] < 8))
row("Snap", "median < 15 ms, p95 < 40 ms", last("snap"),
    lambda d: (f"median {d['median_ms']:.1f} ms, p95 {d['p95_ms']:.1f} ms, {d['failed']} of {d['moves']} moves wrong",
               d["ok"] and d["median_ms"] < 15 and d["p95_ms"] < 40), no_access)
row("App that does not answer", "given up < 500 ms, main thread held < 5 ms", last("hang"),
    lambda d: (f"{d['abandoned_ms']:.0f} ms, {d['main_stall_ms']:.1f} ms", d["ok"]), no_access)
row("App bundle, universal", "< 9 MB", last("bundle"), lambda d: (f"{d['kb'] / 1024:.1f} MB", d["kb"] < 9 * 1024))
row("Download (DMG)", "< 4 MB", last("dmg"), lambda d: (f"{d['bytes'] / 1e6:.1f} MB", d["bytes"] < 4e6),
    None if last("dmg") else "no DMG was built")

failed = any("FAIL" in r[3] for r in rows)
skipped = sum(r[3].startswith("skipped") for r in rows)
pathlib.Path(report).write_text(f"""# Performance results

Written by `scripts/perf-gate.sh` on {datetime.date.today()}. {machine}. Release build, signed: {signing}.

**{"Fail" if failed else "Pass"}**, {skipped} of {len(rows)} rows skipped. A skipped row was not measured.

| Metric | Budget | Measured | Result |
|---|---|---|---|
""" + "".join(f"| {' | '.join(r)} |\n" for r in rows))
print(pathlib.Path(report).read_text())
sys.exit(failed)
