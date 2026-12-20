#!/usr/bin/env python3
"""Verify this package's RELEASE_MANIFEST.sha256 without changing anything."""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAN = ROOT / "RELEASE_MANIFEST.sha256"


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest().upper()


def main():
    entries = {}
    for line in MAN.read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        m = re.fullmatch(r"([0-9A-F]{64})  (.+)", line)
        if not m:
            print("BAD_FORMAT", line)
            return 1
        entries[m.group(2)] = m.group(1)
    actual = {p.relative_to(ROOT).as_posix(): p for p in ROOT.rglob("*")
              if p.is_file() and p.name != "RELEASE_MANIFEST.sha256"
              and "__pycache__" not in p.parts and "runs" not in p.parts}
    missing = sorted(set(entries) - set(actual))
    extra = sorted(set(actual) - set(entries))
    bad = [k for k in entries.keys() & actual.keys() if sha(actual[k]) != entries[k]]
    print(f"RELEASE_MANIFEST entries={len(entries)} files={len(actual)} "
          f"ok={len(entries)-len(bad)-len(missing)} bad={len(bad)} missing={len(missing)} extra={len(extra)}")
    if bad:
        print("changed:", bad[:10])
    if missing:
        print("missing:", missing[:10])
    if extra:
        print("extra (unlisted; run outputs may be untracked):", extra[:10])
    return 0 if not bad and not missing else 1


if __name__ == "__main__":
    sys.exit(main())
