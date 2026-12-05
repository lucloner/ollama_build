"""Normalize batch files under the v9 tree to CRLF + pure ASCII.

cmd.exe reads .bat files using the console OEM code page (936 on this host),
not UTF-8. Two things therefore break a script:

  1. a UTF-8 CJK character anywhere in the file -> the whole script is
     rejected with "The file ... is not a valid Win32 application" /
     "文件格式不对";
  2. LF-only line endings -> multi-line parenthesised blocks misbehave.

Run this after editing any .bat in the v9 tree:

    python D:\\src\\ollama_build\\v9\\scripts\\fix_bat_encoding.py

It rewrites every .bat under v9 in place and prints what it changed.
"""

import os
import sys

ROOT = r"D:\src\ollama_build\v9"

RESERVED_NOTE = (
    "note: cmd reads .bat in the OEM code page (936 here), so .bat files in "
    "this tree must stay pure ASCII and use CRLF line endings"
)


def normalize(path):
    raw = open(path, "rb").read()
    before = (raw.count(b"\r\n"), raw.count(b"\n"), sum(1 for b in raw if b > 127))

    if raw.startswith(b"\xef\xbb\xbf"):
        raw = raw[3:]
    out = raw.replace(b"\r\n", b"\n").replace(b"\r", b"\n").replace(b"\n", b"\r\n")
    if any(b > 127 for b in out):
        out = bytes(b if b < 128 else ord("?") for b in out)

    after = (out.count(b"\r\n"), out.count(b"\n"), sum(1 for b in out if b > 127))
    if out != raw:
        open(path, "wb").write(out)
        return before, after, True
    return before, after, False


def main():
    targets = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        # do not descend into build trees or vendored sources
        dirnames[:] = [
            d
            for d in dirnames
            if d not in ("build", ".git", "openblas-build", "openblas-out", "openblas-mlx",
                         "mlx", "mlx-c", "cutlass", "openblas", "json", "fmt", "cccl",
                         "NVTX", "cudnn-frontend", "dlfcn-win32")
        ]
        for name in filenames:
            if name.lower().endswith(".bat"):
                targets.append(os.path.join(dirpath, name))

    changed = 0
    for path in sorted(targets):
        before, after, did = normalize(path)
        status = "FIXED" if did else "ok   "
        if did:
            changed += 1
        print("%s %-70s crlf=%d non-ascii=%d" % (status, path, after[0], after[2]))

    print("")
    print("%d .bat file(s) checked, %d rewritten" % (len(targets), changed))
    print(RESERVED_NOTE)
    return 0


if __name__ == "__main__":
    sys.exit(main())
