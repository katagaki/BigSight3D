"""One SceneKit worker owned by a single preview.py session."""
import hashlib
import json
import os
import subprocess


def scene_key(root, sources, binary):
    # Poses may change freely. Everything loaded by World or linked into
    # SceneBuilder must match, including a binary rebuilt with another SDK.
    digest = hashlib.sha256()
    # Disk frames can survive OS upgrades and renderer configuration changes.
    digest.update(json.dumps([list(os.uname()), sorted(
        (k,v) for k,v in os.environ.items()
        if k.startswith(("SCN", "MTL", "METAL", "BIGSIGHT_PREVIEW", "CG_"))
    )]).encode())
    for path in [*sources, "Shared/Resources/context.json", binary]:
        digest.update(str(path).encode() + b"\0")
        digest.update(hashlib.sha256((root/path).read_bytes()).digest())
    return digest.digest()


class Worker:
    def __init__(self):
        self.process = None
        self.key = None

    def close(self):
        if self.process is None:
            return
        process, self.process = self.process, None
        self.key = None
        try:
            process.stdin.close()
        except OSError:
            pass
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        finally:
            process.stdout.close()

    def receive(self, marker):
        for line in self.process.stdout:
            if line.startswith(marker + " "):
                data = json.loads(line[len(marker)+1:])
                if (not isinstance(data, dict) or type(data.get("status")) is not int
                        or not isinstance(data.get("timings"), dict)):
                    raise RuntimeError("Invalid "+marker+" message")
                return data
            print(line.rstrip(), flush=True)
        raise RuntimeError("Scene worker ended before "+marker)

    def render(self, key, root, binary, frames, catalog, views):
        try:
            return self._render(key, root, binary, frames, catalog, views)
        except (OSError, RuntimeError, ValueError) as exc:
            # A partial exchange leaves the line protocol out of sync.
            self.close()
            raise RuntimeError(f"Scene worker failed: {exc}") from exc

    def _render(self, key, root, binary, frames, catalog, views):
        reused = self.process is not None and self.process.poll() is None and key == self.key
        timings = {}
        if not reused:
            self.close()
            self.process = subprocess.Popen([binary, frames, catalog, "--worker"],
                                            cwd=root, stdin=subprocess.PIPE,
                                            stdout=subprocess.PIPE, text=True)
            ready = self.receive("PREVIEW_READY")
            timings["startup"] = ready["timings"]
            if ready["status"]:
                print(ready.get("errors"))
                self.close()
                return ready["status"], False, timings
            self.key = key
        request = {"views":views, "poses":str(catalog), "out":str(frames)}
        self.process.stdin.write(json.dumps(request)+"\n")
        self.process.stdin.flush()
        result = self.receive("PREVIEW_RESULT")
        timings["request"] = result["timings"]
        if result["status"] or result.get("views") != views:
            print("Preview request failed", result)
            self.close()
            return 1, reused, timings
        return 0, reused, timings
