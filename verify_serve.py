import json
import subprocess
import sys
import time
import urllib.error
import urllib.request

BASE = "http://127.0.0.1:11500"
LOG = r"D:\src\ollama_build\v9\logs\v9_serve.log"


def get(path, timeout=5):
    with urllib.request.urlopen(BASE + path, timeout=timeout) as r:
        return json.load(r)


def post(path, payload, timeout=600):
    data = json.dumps(payload).encode()
    req = urllib.request.Request(
        BASE + path, data=data, headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def wait_ready(attempts=40, interval=5):
    """Poll /api/version until the server answers. Never fire a request blind."""
    for i in range(1, attempts + 1):
        try:
            v = get("/api/version", timeout=5)
            print("  ready after %d attempt(s): %s" % (i, v))
            return v
        except (urllib.error.URLError, ConnectionError, OSError) as e:
            print("  [%d/%d] not ready: %s" % (i, attempts, e))
            time.sleep(interval)
    return None


def main():
    print("=" * 60)
    print(" v9 verification")
    print("=" * 60)

    print("\n[1] waiting for /api/version on %s" % BASE)
    ver = wait_ready()
    if ver is None:
        print("FAIL: server never became ready")
        print("\n--- serve log tail ---")
        try:
            with open(LOG, "r", encoding="utf-8", errors="replace") as fh:
                lines = fh.readlines()
            for ln in lines[-40:]:
                print(ln.rstrip())
        except OSError as e:
            print("cannot read log:", e)
        return 1

    print("\n[2] /api/tags")
    tags = get("/api/tags")
    names = [m["name"] for m in tags.get("models", [])]
    print("  models visible: %d" % len(names))

    print("\n[3] checking which backend DLLs the process loaded")
    try:
        out = subprocess.run(
            ["powershell", "-NoProfile", "-Command",
             "Get-Process ollama -ErrorAction SilentlyContinue | "
             "Select-Object -ExpandProperty Id"],
            capture_output=True, text=True, timeout=30,
        )
        pids = [p.strip() for p in out.stdout.split() if p.strip().isdigit()]
        print("  ollama pids: %s" % pids)
    except Exception as e:
        print("  pid lookup failed:", e)

    return 0


if __name__ == "__main__":
    sys.exit(main())
