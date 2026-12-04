import subprocess

OUT = subprocess.run(
    ["git", "diff", "--cached", "--name-only"],
    cwd=r"D:\src\ollama_build",
    capture_output=True, text=True,
).stdout.splitlines()

BAD_PREFIXES = (
    "v9/out/", "v9/logs/", "v9/openblas-build/", "v9/openblas-out/",
    "v9/openblas-mlx/", "v0/out/", "v0/logs/", "v0/openblas-build/",
    "v0/openblas-out/", "v0/openblas-mlx/",
)
bad = [p for p in OUT if p.startswith(BAD_PREFIXES)]

print("staged entries:", len(OUT))
print()
print("=== build artefacts that should NOT be staged ===")
if not bad:
    print("  none")
for p in bad[:20]:
    print("  ", p)
    if bad.index(p) == 19:
        print("   ... (%d total)" % len(bad))
        break

print()
print("=== v9 top-level entries staged ===")
tops = sorted({p.split("/")[1] for p in OUT if p.startswith("v9/")})
for t in tops:
    print("  ", t)
