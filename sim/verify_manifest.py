#!/usr/bin/env python3
"""Verify payload manifest plus separately protected Git byte-preservation metadata."""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAN = ROOT / "RELEASE_MANIFEST.sha256"
DIST = ROOT / "DISTRIBUTION_METADATA.sha256"
ATTR = ROOT / ".gitattributes"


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
              and "__pycache__" not in p.parts and "runs" not in p.parts
              and ".git" not in p.parts}
    # Distribution metadata is covered by DISTRIBUTION_METADATA.sha256, not
    # by the RTL payload manifest. Do not count it as an unlisted payload file.
    actual.pop(".gitattributes", None)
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
    # VERIFY_AT_CONSUMPTION: protect the delivery guarantee itself. The RTL
    # payload manifest alone cannot detect deletion/mutation of .gitattributes.
    dist_errors = []
    want_attr = []
    try:
        for line in DIST.read_text(encoding="utf-8").splitlines():
            if line and not line.startswith("#"):
                m = re.fullmatch(r"([0-9A-Fa-f]{64})  (.+)", line)
                if not m:
                    dist_errors.append("bad metadata format")
                else:
                    want_attr.append((m.group(2), m.group(1).upper()))
    except OSError as exc:
        dist_errors.append("metadata unreadable: " + str(exc))
    if len(want_attr) != 1 or want_attr[0][0] != ".gitattributes":
        dist_errors.append("metadata must contain exactly one .gitattributes entry")
    if "DISTRIBUTION_METADATA.sha256" not in entries:
        dist_errors.append("DISTRIBUTION_METADATA.sha256 is not listed in payload manifest")
    attr_hash = None
    rule_ok = False
    if not ATTR.is_file():
        dist_errors.append("missing .gitattributes")
    else:
        raw = ATTR.read_bytes()
        attr_hash = hashlib.sha256(raw).hexdigest().upper()
        rule_ok = any(x.strip() == b"* -text" for x in raw.splitlines())
        if not rule_ok:
            dist_errors.append("missing '* -text' rule")
        if want_attr and (want_attr[0][0] != ".gitattributes" or attr_hash != want_attr[0][1]):
            dist_errors.append("hash mismatch")
    print(f"DISTRIBUTION_METADATA .gitattributes sha256={attr_hash or 'MISSING'} "
          f"rule={'* -text' if rule_ok else 'MISSING'} status={'OK' if not dist_errors else 'FAIL'}")
    for err in dist_errors:
        print("DISTRIBUTION_METADATA_ERROR:", err)
    return 0 if not bad and not missing and not dist_errors else 1


if __name__ == "__main__":
    sys.exit(main())
