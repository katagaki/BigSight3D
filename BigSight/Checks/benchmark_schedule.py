"""Measure contention with two short CPU jobs, without building or rendering.

python3 Checks/benchmark_schedule.py /tmp/schedule-bench.json

The direct run should overlap and the scheduled run should serialize. Total
time includes startup, queueing and load checks. This measures exclusion,
not application performance. The temporary HOME isolates the benchmark lock.
"""
import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory
import time


SCHEDULER = Path(__file__).resolve().with_name("schedule.py")
JOB = """
import hashlib,time,json
data=bytes(1024*1024)
start=time.clock_gettime(time.CLOCK_MONOTONIC)
cpu=time.process_time()
for j in range(1024):
    result=hashlib.sha256(data).digest()
print(json.dumps(dict(start=start,end=time.clock_gettime(time.CLOCK_MONOTONIC),cpu=time.process_time()-cpu,checksum=result.hex())))
"""


def clock():
    # macOS Python 3.9 time.monotonic() has a per-process epoch.
    return time.clock_gettime(time.CLOCK_MONOTONIC)


def trial(mode, env):
    children, jobs = [], []
    start = clock()
    try:
        for i in range(2):
            command = [sys.executable, "-c", JOB]
            if mode == "scheduled":
                command = [sys.executable, SCHEDULER, "--phase", f"bench-{i}", "--", *command]
            children.append(subprocess.Popen(command, env=env, cwd=env["HOME"], text=True,
                                             stdout=subprocess.PIPE, stderr=subprocess.PIPE))
        for child in children:
            out, err = child.communicate(timeout=30)
            if child.returncode:
                raise RuntimeError(f"{mode} job exited {child.returncode}: {err}")
            jobs.append(dict(json.loads(out), log=err.splitlines()))
        duration = clock() - start
    finally:
        for child in children:
            if child.poll() is None:
                child.kill()
            if not child.stdout.closed:
                child.communicate()
    for job in jobs:
        job["start"] -= start
        job["end"] -= start
        if not 0 <= job["start"] < job["end"] <= duration:
            raise RuntimeError("Inconsistent cross-process timestamps")
    overlap = min(j["end"] for j in jobs) - max(j["start"] for j in jobs)
    return dict(total_s=duration, overlap_s=max(0, overlap), peak_active=2 if overlap>0 else 1, jobs=jobs)


def summarize(runs):
    return dict(peak_active=max(r["peak_active"] for r in runs),
                median_overlap_s=median(r["overlap_s"] for r in runs),
                median_total_s=median(r["total_s"] for r in runs),
                median_job_cpu_s=median(j["cpu"] for r in runs for j in r["jobs"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--trials", type=int, default=3, help="number of paired trials")
    args = parser.parse_args()
    if args.trials < 1:
        parser.error("--trials must be positive")
    runs = {"direct": [], "scheduled": []}
    with TemporaryDirectory() as home:
        env = dict(os.environ, HOME=home, BIGSIGHT_LOCK_TIMEOUT="20", BIGSIGHT_MAX_WAIT="0.30")
        env.pop("BIGSIGHT_PHASE_FD", None)
        for index in range(args.trials):
            for mode in (reversed(runs) if index % 2 else runs):
                runs[mode].append(trial(mode, env))
    expected = hashlib.sha256(bytes(1024*1024)).hexdigest()
    summary = {mode:summarize(samples) for mode,samples in runs.items()}
    checks = dict(checksum_parity=all(j["checksum"] == expected for samples in runs.values()
                                      for r in samples for j in r["jobs"]),
                  direct_overlap_observed=summary["direct"]["peak_active"] == 2,
                  scheduled_exclusive=summary["scheduled"]["peak_active"] == 1)
    report = dict(measured_at=datetime.now().astimezone().isoformat(),
                  scheduler_sha256=hashlib.sha256(SCHEDULER.read_bytes()).hexdigest(),
                  method=f"{args.trials} paired trials, alternating order. Two concurrent Python jobs "
                         "each hash a 1 MiB zero buffer 1024 times. Isolated HOME, lock timeout 20s, "
                         "max wait 0.30s. Only hash loop overlap counts. Total includes scheduling.",
                  clock="clock_gettime(CLOCK_MONOTONIC), validated against parent duration",
                  job_source=JOB, summary=summary, checks=checks, runs=runs)
    args.output.write_text(json.dumps(report, indent=2)+"\n")
    print(json.dumps(dict(summary=summary, checks=checks), indent=2))
    return 0 if all(checks.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
