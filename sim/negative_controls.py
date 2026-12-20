#!/usr/bin/env python3
"""R3 negative controls, each in its own disposable package copy.

Expected: corrupt golden -> G1 FAIL; missing runtime hex -> preflight FAIL;
wrong pROMX9 word-addressing/INIT packing -> G1 FAIL. The staged package is
never edited. Tool paths come from IVERILOG/VVP env or PATH.
"""
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
LOGS = Path(os.environ.get("R3_NEGATIVE_LOGDIR", str(HERE / "negative_controls")))


def prepare():
    # Use the OS temp area: a running negative control must never place a
    # disposable copy inside the immutable public package tree.
    td = Path(tempfile.mkdtemp(prefix="c_io2_neg_"))
    dst = td / "pkg"
    shutil.copytree(ROOT, dst, ignore=shutil.ignore_patterns(
        "runs", "negative_controls", "c_io2_neg_*", "__pycache__", "*.pyc"))
    return td, dst


def invoke(dst, gate):
    return subprocess.run([sys.executable, str(dst/"sim/run.py"), gate,
                           "--outdir", "neg_runs", "--report", "neg_report.json",
                           "--jobs", "1"], cwd=str(dst), capture_output=True,
                          text=True, encoding="utf-8", errors="replace", timeout=1800)


def sanitize(s, td):
    return s.replace(str(td), "<disposable>").replace(str(td).replace("\\", "/"), "<disposable>")


def one(kind):
    td, dst = prepare()
    try:
        if kind == "corrupt_golden":
            p = dst/"sim/golden/par_seed_gold_random_full.hex"
            lines = p.read_text().splitlines()
            c = lines[0][0]
            lines[0] = ("0" if c != "0" else "1") + lines[0][1:]
            p.write_text("\n".join(lines)+"\n", encoding="ascii", newline="\n")
            gate = "G1"
            detail = "first hex digit of gold.hex flipped in disposable copy"
        elif kind == "missing_hex":
            (dst/"rtl/hex/sched_kk_0.hex").unlink()
            gate = "G7"
            detail = "sched_kk_0.hex deleted in disposable copy"
        elif kind == "missing_vector":
            (dst/"sim/golden/par_seed_vec_random_full.hex").unlink()
            gate = "G1"
            detail = "selected vec_in source par_seed_vec_random_full.hex deleted in disposable copy"
        elif kind == "missing_golden_expectation":
            p = dst/"sim/golden.sha256"
            lines = p.read_text(encoding="utf-8").splitlines()
            hit = [i for i, x in enumerate(lines) if x.endswith("  par_seed_gold_random_full.hex")]
            if len(hit) != 1:
                raise RuntimeError("golden expectation mutation anchor not unique")
            # Keep 46 entries but remove the expectation for the selected gold.
            lines[hit[0]] = lines[hit[0]].replace("par_seed_gold_random_full.hex", "unused_expectation_placeholder.hex")
            p.write_text("\n".join(lines)+"\n", encoding="utf-8", newline="\n")
            gate = "G1"
            detail = "selected golden-hash expectation removed from golden.sha256 in disposable copy"
        elif kind == "wrong_prom_packing":
            p = dst/"sim/models/pROMX9.v"
            t = p.read_text(encoding="utf-8")
            old = "wire [8:0] word_addr = AD[13:5];"
            new = "wire [8:0] word_addr = AD[13:5] ^ 9'd1;"
            if t.count(old) != 1:
                raise RuntimeError("model mutation anchor not unique")
            p.write_text(t.replace(old, new), encoding="utf-8", newline="\n")
            gate = "G1"
            detail = "pROMX9 word address offset by one (wrong INIT packing) in disposable copy"
        else:
            raise ValueError(kind)
        cp = invoke(dst, gate)
        report_path = dst/"neg_report.json"
        report = json.loads(report_path.read_text(encoding="utf-8")) if report_path.is_file() else {}
        gates = report.get("gates", {})
        failed = bool(cp.returncode != 0 and report.get("status") != "PASS" and
                      (report.get("status") == "FAIL_PREFLIGHT" or gate in report.get("failed_gates", [])))
        preflight_expect = {
            "missing_hex": "missing runtime hex sched_kk_0.hex",
            "corrupt_golden": "golden hash mismatch par_seed_gold_random_full.hex",
            "missing_vector": "missing vector par_seed_vec_random_full.hex",
            "missing_golden_expectation": "missing golden-hash expectation for par_seed_gold_random_full.hex",
        }
        if kind in preflight_expect:
            specificity = (report.get("status") == "FAIL_PREFLIGHT" and
                           preflight_expect[kind] in report.get("error", "") and cp.returncode == 2)
        else:
            d = gates.get(gate, {}).get("details", {})
            specificity = (report.get("status") == "FAIL" and
                           (d.get("mismatches", 0) > 0 or
                            sum(1 for x in d.get("cases", {}).values()
                                if not x.get("pass")) > 0))
        log = [
            f"NEGATIVE CONTROL: {kind}", f"mutation: {detail}", f"gate invoked: {gate}",
            f"expected: hard FAIL, never PASS", f"observed child exit code: {cp.returncode}",
            f"report status: {report.get('status')}", f"failed_gates: {report.get('failed_gates')}",
            f"specificity: {specificity}", f"gate details: {json.dumps(gates, ensure_ascii=False)}",
            "--- child stdout ---", cp.stdout, "--- child stderr ---", cp.stderr,
        ]
        text = sanitize("\n".join(log)+"\n", td)
        (LOGS/f"{kind}.log").write_text(text, encoding="utf-8", newline="\n")
        return {"kind": kind, "expected_fail": True, "observed_fail": bool(failed and specificity),
                "child_rc": cp.returncode, "report_status": report.get("status"),
                "failed_gates": report.get("failed_gates", []),
                "log": f"{kind}.log"}
    finally:
        shutil.rmtree(td, ignore_errors=True)


def main():
    LOGS.mkdir(parents=True, exist_ok=True)
    kinds = ["corrupt_golden", "missing_hex", "missing_vector",
             "missing_golden_expectation", "wrong_prom_packing"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
        fs = [ex.submit(one, k) for k in kinds]
        rows = []
        for f in fs:
            try:
                r = f.result()
            except Exception as e:
                r = {"kind": "exception", "expected_fail": True, "observed_fail": False,
                     "error": repr(e)}
            rows.append(r)
    ok = all(x.get("observed_fail") for x in rows)
    result = {"schema": "R3_NEGATIVE_CONTROLS_V1", "status": "PASS" if ok else "FAIL",
              "controls": rows,
              "meaning": "PASS means every deliberately broken case failed for its intended reason; it is a validator/model sensitivity check, not a positive functional gate"}
    (LOGS/"NEGATIVE_CONTROLS.json").write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(result, indent=2))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
