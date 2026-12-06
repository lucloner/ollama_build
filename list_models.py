import json
import urllib.request

url = "http://127.0.0.1:11434/api/tags"
with urllib.request.urlopen(url, timeout=10) as r:
    data = json.load(r)

models = data.get("models", [])
print("total models:", len(models))
print()

mlx, llamacpp, other = [], [], []
for m in models:
    det = m.get("details") or {}
    runner = det.get("runner") or "?"
    fmt = det.get("format") or "?"
    size = m.get("size") or 0
    rec = (m["name"], runner, fmt, size)
    if runner == "mlx":
        mlx.append(rec)
    elif runner == "llamacpp":
        llamacpp.append(rec)
    else:
        other.append(rec)

print("=== runner=mlx (%d) ===" % len(mlx))
for n, r, f, s in mlx:
    print("  %-40s %-12s %8.2f GB" % (n, f, s / 1e9))

print()
print("=== runner=llamacpp (%d), smallest 8 ===" % len(llamacpp))
for n, r, f, s in sorted(llamacpp, key=lambda x: x[3])[:8]:
    print("  %-40s %-12s %8.2f GB" % (n, f, s / 1e9))

if other:
    print()
    print("=== other (%d) ===" % len(other))
    for n, r, f, s in other[:8]:
        print("  %-40s %-12s %-10s %8.2f GB" % (n, f, r, s / 1e9))
