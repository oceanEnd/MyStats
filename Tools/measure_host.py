#!/usr/bin/env python3
"""Sample one macOS process at five-second intervals for a local benchmark."""

import argparse
import ctypes
import json
import time


class Usage(ctypes.Structure):
    """rusage_info_v2 layout from sys/resource.h."""

    _fields_ = [("uuid", ctypes.c_uint8 * 16)] + [
        (name, ctypes.c_uint64) for name in (
            "user", "system", "idle_wakeups", "interrupt_wakeups", "pageins",
            "wired", "rss", "footprint", "start", "exit", "child_user",
            "child_system", "child_idle", "child_interrupt", "child_pageins",
            "child_elapsed", "disk_read", "disk_write",
        )
    ]


lib = ctypes.CDLL("/usr/lib/libproc.dylib", use_errno=True)
lib.proc_pid_rusage.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]


def read(pid):
    usage = Usage()
    if lib.proc_pid_rusage(pid, 2, ctypes.byref(usage)) != 0:
        raise OSError(ctypes.get_errno(), "proc_pid_rusage")
    return usage


def measure(pid, seconds):
    initial = read(pid)
    start = time.monotonic()
    samples = []
    for _ in range(seconds // 5):
        time.sleep(5)
        current = read(pid)
        if current.start != initial.start:
            raise RuntimeError("Process restarted during sampling")
        samples.append({
            "seconds": round(time.monotonic() - start, 3),
            "rssMiB": current.rss / 2**20,
            "footprintMiB": current.footprint / 2**20,
        })
    elapsed = time.monotonic() - start
    cpu = (current.user + current.system - initial.user - initial.system) / 1e9
    return {
        "pid": pid, "durationSeconds": elapsed, "cpuSeconds": cpu,
        "averageCPUPercentOneCore": cpu / elapsed * 100,
        "idleWakeups": current.idle_wakeups - initial.idle_wakeups,
        "rssMinMiB": min(s["rssMiB"] for s in samples),
        "rssMaxMiB": max(s["rssMiB"] for s in samples),
        "footprintMinMiB": min(s["footprintMiB"] for s in samples),
        "footprintMaxMiB": max(s["footprintMiB"] for s in samples),
        "samples": samples,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pid", type=int)
    parser.add_argument("seconds", type=int, nargs="?", default=300)
    args = parser.parse_args()
    if args.pid < 1 or args.seconds < 5 or args.seconds % 5:
        parser.error("Use a positive PID and a positive multiple of five seconds")
    print(json.dumps(measure(args.pid, args.seconds), indent=2))
