"""Serialize local Big Sight work, then allow a busy Mac a short recovery window.

Use with heavy_phase("preview") as fd or schedule.py --phase build -- swiftc ...
BIGSIGHT_MAX_WAIT controls the optional workload delay (default 30 seconds).
BIGSIGHT_LOCK_TIMEOUT limits waiting for another job (default 1800 seconds).
Lock timeout fails closed. A workload timeout starts the queued job.
"""
import argparse
from contextlib import contextmanager
import ctypes
import fcntl
import math
import os
from pathlib import Path
import stat
import sys
import threading
import time


_local = threading.local()
_inherited = "BIGSIGHT_PHASE_FD"


def _seconds(value):
    seconds = float(value)
    if not math.isfinite(seconds) or seconds < 0:
        raise ValueError("wait times must be finite nonnegative seconds")
    return seconds


def _ticks():
    # Darwin mach/host_info.h HOST_CPU_LOAD_INFO: user, system, idle, nice.
    if sys.platform != "darwin":
        return None
    lib = ctypes.CDLL(None)
    ticks = (ctypes.c_uint * 4)()
    size = ctypes.c_uint(4)
    task = ctypes.c_uint.in_dll(lib, "mach_task_self_")
    host = lib.mach_host_self()
    try:
        if lib.host_statistics(host, 3, ticks, ctypes.byref(size)) == 0:
            return tuple(ticks)
    finally:
        lib.mach_port_deallocate(task, host)


def _pressure():
    if sys.platform == "darwin":
        value = ctypes.c_int()
        size = ctypes.c_size_t(ctypes.sizeof(value))
        if ctypes.CDLL(None).sysctlbyname(b"kern.memorystatus_vm_pressure_level",
                                        ctypes.byref(value), ctypes.byref(size), None, 0) == 0:
            return value.value
    return None


def _metric(read):
    # Restricted hosts may expose only the load average.
    try:
        return read()
    except (AttributeError, OSError, ValueError):
        return None


def _sample(budget):
    cores = os.cpu_count() or 1
    load = os.getloadavg()[0]
    pressure = _metric(_pressure)
    busy = None
    initial = _metric(_ticks) if budget > 0 else None
    if initial:
        time.sleep(min(0.25, budget))
        final = _metric(_ticks)
        if final:
            delta = [(b-a) % (1 << 32) for a, b in zip(initial, final)]
            if sum(delta):
                busy = 1 - delta[2] / sum(delta)
    # Use current utilization in preference to a stale one-minute average.
    saturated = busy >= 0.85 if busy is not None else load >= cores * 1.15
    cpu = "n/a" if busy is None else f"{busy:.0%}"
    return saturated or (pressure or 0) >= 2, f"cpu={cpu} load1={load:.1f}/{cores} pressure={pressure}"


def _wait_for_headroom(limit, log):
    start = time.monotonic()
    deadline = start + limit
    delay = 1
    while True:
        busy, metrics = _sample(max(0, deadline - time.monotonic()))
        now = time.monotonic()
        if not busy or now >= deadline:
            reason = "delay limit reached" if busy else "ready"
            log(f"{reason} after {now-start:.1f}s {metrics}")
            return
        pause = min(delay, deadline - now)
        log(f"busy, retry in {pause:.1f}s {metrics}")
        time.sleep(pause)
        delay = min(8, delay * 2)


def _acquire(fd, timeout, log):
    start = time.monotonic()
    next_log = start
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return
        except BlockingIOError:
            now = time.monotonic()
            remaining = start + timeout - now
            if remaining <= 0:
                raise TimeoutError(f"another Big Sight job held the lock for {timeout:g}s") from None
            if now >= next_log:
                log(f"queued behind another job for {now-start:.1f}s")
                next_log = now + 30
            time.sleep(min(0.1, remaining))


def nested_job(fd):
    """Options for subprocess.run(..., **nested_job(fd)) inside a phase.

    Use only for synchronous child jobs that must retain the lock. A resident
    worker must release its phase between requests, so never pass it this fd.
    """
    return dict(pass_fds=(fd,), env={**os.environ, _inherited: str(fd)})


@contextmanager
def heavy_phase(phase, max_wait=None):
    """Hold the per-user lock. Use nested_job(fd) to run another scheduler."""
    limit = _seconds(os.getenv("BIGSIGHT_MAX_WAIT", "30") if max_wait is None else max_wait)
    timeout = _seconds(os.getenv("BIGSIGHT_LOCK_TIMEOUT", "1800"))
    directory = Path.home() / "Library/Application Support/BigSight"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = directory / "heavy-phase.lock"
    fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
            raise OSError(f"Unsafe lock file {path}")
        # A nested CLI must actually have inherited the same open lock file.
        # Never trust an environment flag alone or close an ancestor's fd.
        parent = getattr(_local, "fd", None)
        if parent is None:
            try:
                candidate = int(os.getenv(_inherited, "-1"))
                if candidate != fd and candidate >= 3 and os.path.samestat(info, os.fstat(candidate)):
                    parent = candidate
            except (OSError, ValueError, OverflowError):
                pass
        if parent is not None:
            _acquire(parent, timeout, lambda _: None)
            yield parent
            return

        def log(message):
            print(f"[BigSight {phase}] {message}", file=sys.stderr, flush=True)

        # Reserve the next turn while polling the active job. Otherwise
        # a fast sequence of build phases can repeatedly jump ahead of a
        # waiting preview between polls. Release this gate
        # before running the payload so another job can reserve its turn.
        gate = directory / "heavy-phase-next.lock"
        next_fd = os.open(gate, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
        try:
            entry = os.fstat(next_fd)
            if (not stat.S_ISREG(entry.st_mode) or entry.st_uid != os.getuid()
                    or os.path.samestat(entry, info)):
                raise OSError(f"Unsafe lock file {gate}")
            deadline = time.monotonic() + timeout
            _acquire(next_fd, timeout, log)
            _acquire(fd, max(0, deadline-time.monotonic()), log)
        finally:
            os.close(next_fd)
        _local.fd = fd
        try:
            _wait_for_headroom(limit, log)
            yield fd
        finally:
            del _local.fd
    finally:
        # flock is released by the last close, including on abnormal exit.
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--max-wait", type=_seconds)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("expected -- command [args ...]")
    try:
        with heavy_phase(args.phase, args.max_wait) as fd:
            # Direct exec preserves signals, status and output redirections.
            os.set_inheritable(fd, True)
            os.execvpe(command[0], command, {**os.environ, _inherited: str(fd)})
    except TimeoutError as error:
        print(error, file=sys.stderr)
        return 75
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 127 if isinstance(error, FileNotFoundError) else 1


if __name__ == "__main__":
    sys.exit(main())
