import os

ROOT = r"D:\src\ollama_build"
SUB = {
    "ollama", "llama.cpp", "mlx", "mlx-c", "cutlas", "openblas",
    "fmt", "NVTX", "cudnn-frontend", "dlfcn-win32",
}
# Build/report artefacts that are gitignored or machine state - never compared.
SKIP = {
    "logs", "out", "openblas-build", "openblas-out", "openblas-mlx",
    ".git", ".vscode",
}


def listing(base):
    try:
        return set(os.listdir(base))
    except OSError:
        return set()


v0 = listing(os.path.join(ROOT, "v0"))
v9 = listing(os.path.join(ROOT, "v9"))

v0_files = {n for n in v0 if n not in SUB and n not in SKIP}
v9_files = {n for n in v9 if n not in SUB and n not in SKIP}

print("=== only in v0 (missing from v9) ===")
for n in sorted(v0_files - v9_files):
    print("  ", n)

print()
print("=== only in v9 (new in v9) ===")
for n in sorted(v9_files - v0_files):
    print("  ", n)

print()
print("=== present in both - content diff ===")
for n in sorted(v0_files & v9_files):
    p0 = os.path.join(ROOT, "v0", n)
    p9 = os.path.join(ROOT, "v9", n)
    if os.path.isdir(p0) or os.path.isdir(p9):
        print("  [dir] ", n, "(not compared)")
        continue
    try:
        a = open(p0, "rb").read()
        b = open(p9, "rb").read()
    except OSError as e:
        print("  [err] ", n, e)
        continue
    print("  SAME " if a == b else "  DIFF ", n)
