import json
import sys
import time
import urllib.error
import urllib.request

BASE = "http://127.0.0.1:11500"


def get(path, timeout=10):
    with urllib.request.urlopen(BASE + path, timeout=timeout) as r:
        return json.load(r)


def post(path, payload, timeout=900):
    data = json.dumps(payload).encode()
    req = urllib.request.Request(
        BASE + path, data=data, headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def main():
    model = sys.argv[1] if len(sys.argv) > 1 else "embeddinggemma-2:latest"
    prompt = sys.argv[2] if len(sys.argv) > 2 else "Say OK"

    print("=" * 60)
    print(" generate test")
    print("  model :", model)
    print("  prompt:", prompt)
    print("=" * 60)

    # confirm ready before firing a real request
    for i in range(1, 41):
        try:
            v = get("/api/version", timeout=5)
            print("ready:", v)
            break
        except Exception as e:
            print("  [%d/40] %s" % (i, e))
            time.sleep(5)
    else:
        print("FAIL: not ready")
        return 1

    t0 = time.time()
    try:
        res = post("/api/generate", {
            "model": model,
            "prompt": prompt,
            "stream": False,
            "options": {"num_predict": 16},
        })
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        print("HTTP", e.code)
        print(body[:2000])
        return 1
    except Exception as e:
        print("FAIL:", type(e).__name__, e)
        return 1

    dt = time.time() - t0
    print("\n--- result (%.1fs) ---" % dt)
    print("response:", (res.get("response") or "").strip()[:300])
    print("done:", res.get("done"))
    print("done_reason:", res.get("done_reason"))
    for k in ("total_duration", "load_duration", "eval_count", "eval_duration"):
        if k in res:
            print("%s: %s" % (k, res[k]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
