#!/usr/bin/env python3
"""R3 check: regenerate the 34 ROM hex + fft_twiddle_pre.v in a temp copy.

The original generator scripts write into their own tree; this wrapper copies
tools/regenerate into a disposable directory and never edits the package.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest().upper()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", default=str(HERE / "REGENERATION_CHECK.json"))
    a = ap.parse_args()
    src_tools = ROOT / "tools" / "regenerate"
    with tempfile.TemporaryDirectory(prefix="c_io2_regen_") as td:
        td = Path(td)
        shutil.copytree(src_tools, td, dirs_exist_ok=True)
        before = {p.relative_to(td).as_posix(): sha(p)
                  for p in td.rglob("*.py")}
        p1 = subprocess.run([sys.executable, str(td/"src/sim/gen_sched_roms.py")],
                            cwd=str(td), capture_output=True, text=True)
        if p1.returncode:
            print(p1.stdout, p1.stderr)
            return 1
        # Empty directories are not represented in a file manifest/git, so a
        # clean copy lacks gen_rom18.py's output directory; create it in temp.
        (td/"r6/p4/src").mkdir(parents=True, exist_ok=True)
        p2 = subprocess.run([sys.executable, str(td/"r6/p4/gen_rom18.py")],
                            cwd=str(td), capture_output=True, text=True)
        if p2.returncode:
            print(p2.stdout, p2.stderr)
            return 1
        got_dir = td / "r6/p4"
        hex_ok = []
        hex_bad = []
        for n in [f"tw_pre_c{i:02d}.hex" for i in range(28)] + \
                 [f"sched_kk_{i}.hex" for i in range(5)] + ["sched_stage.hex"]:
            gen = got_dir / n if n.startswith("tw_pre") else td / "src/sim" / n
            ref = ROOT / "rtl/hex" / n
            (hex_ok if gen.is_file() and sha(gen) == sha(ref) else hex_bad).append(n)
        gen_rtl = got_dir / "src/fft_twiddle_pre.v"
        rtl_ok = gen_rtl.is_file() and sha(gen_rtl) == sha(ROOT/"rtl/fft_twiddle_pre.v")
        unchanged = all(sha(td/k) == v for k, v in before.items())
    report = {"schema": "R3_REGENERATION_CHECK_V1", "status": "PASS" if not hex_bad and rtl_ok and unchanged else "FAIL",
              "hex_expected": 34, "hex_identical": len(hex_ok), "hex_mismatch": hex_bad,
              "fft_twiddle_pre_v_identical": rtl_ok, "generator_scripts_unchanged": unchanged,
              "generators": before}
    Path(a.report).write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
