#!/usr/bin/env python3
"""R6 per-run scalar audit: expected/found/matched; absence is FAIL, not skip.

Reads the fresh raw R6_SIM_GATE report plus the actual log/out.txt files in
its run directory. Expectations are frozen in known_answers.json and
r6_expected_scalars.json (accepted R3 semantic values), never from fresh logs.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MISSING = object()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", required=True, help="fresh raw R6_SIM_GATE.json")
    ap.add_argument("--runs", required=True, help="run outdir used by that fresh report")
    ap.add_argument("--out", required=True)
    ap.add_argument("--answers", default=str(HERE/"known_answers.json"))
    ap.add_argument("--expected", default=str(HERE/"r6_expected_scalars.json"))
    a = ap.parse_args()
    raw = json.loads(Path(a.report).read_text(encoding="utf-8"))
    runs_dir = Path(a.runs)
    ans = json.loads(Path(a.answers).read_text(encoding="utf-8"))
    exp = json.loads(Path(a.expected).read_text(encoding="utf-8"))
    failures = []
    totals = {"expected_total": 0, "matched": 0, "mismatched": 0, "expected_missing": 0, "found_missing": 0}

    def norm(v):
        if isinstance(v, bool): return "true" if v else "false"
        if isinstance(v, int): return str(v)
        if isinstance(v, str): return v.lower()
        return None

    def add(bucket, name, expected, found):
        expected_missing = expected is MISSING or expected is None
        found_missing = found is None
        matched = (not expected_missing and not found_missing and norm(expected) == norm(found))
        bucket[name] = {"expected": None if expected_missing else expected,
                        "found": found, "matched": matched,
                        "expected_missing": expected_missing, "found_missing": found_missing}

    def get(mapping, key):
        return mapping.get(key, MISSING) if isinstance(mapping, dict) else MISSING

    def rx(text, pattern, flags=0):
        m = re.search(pattern, text, flags)
        return m.groups() if m else None

    def chk_map(text):
        d = {}
        for line in text.splitlines():
            m = re.match(r"^CHK PASS (.+?) = ([0-9A-Fa-f]+)$", line)
            if m:
                if m.group(1) in d: raise ValueError("duplicate CHK key " + m.group(1))
                d[m.group(1)] = m.group(2).lower()
        return d

    def add_chk(bucket, expected_map, actual, prefix, expected_count):
        names = sorted(set(expected_map) | set(actual))
        for name in names:
            add(bucket, f"{prefix}.{name}", get(expected_map, name), actual.get(name))
        add(bucket, f"{prefix}._expected_key_count", expected_count, len(expected_map))
        add(bucket, f"{prefix}._found_line_count", expected_count, len(actual))

    expected_labels = ["G1_marker_random_full", "G2_loadkat_random_full"]
    expected_labels += [f"G3_fft_{n}" for n in ans["fft_order"]]
    expected_labels += [f"G4_ifft_{n}" for n in ans["ifft_order"]]
    expected_labels += [f"G5_roundtrip_{n}" for n in ans["roundtrip_order"]]
    expected_labels += [f"G6_fft_stall_{n}" for n in ans["fft_order"]]
    expected_labels += [f"G6_ifft_stall_{n}" for n in ans["ifft_order"]]
    expected_labels += ["G6_stress_random_full", "G7_shell_reg", "G8_G9_G11_shell_stress", "G10_shell_stream"]
    assert len(expected_labels) == len(set(expected_labels))
    raw_runs = raw.get("runs", {})
    per_run = {}
    for label in expected_labels:
        sc = {}
        rec = raw_runs.get(label)
        log = None
        if isinstance(rec, dict) and rec.get("log"):
            lp = runs_dir / rec["log"]
            if lp.is_file():
                log = lp.read_text(encoding="utf-8", errors="replace")
        add(sc, "run.rc", 0, rec.get("rc") if isinstance(rec, dict) else None)
        add(sc, "run.log_present", True, True if log is not None else None)
        txt = log or ""
        details = raw.get("gates", {})
        # Common engine row parser: G1/G3/G4/normal+G6 stall.
        m = rx(txt, r"^cycles=(\d+) mismatches=(\d+) writes=(\d+) chk=([0-9a-fA-F]+)$", re.M)
        if label.startswith("G3_fft_"):
            gate = "G3"; vec = label[len("G3_fft_"):]; chkexp = get(ans["fft_chk"], vec)
            row_exp = {"cycles": get(ans["six_gate"], "cycles"), "mismatches": 0,
                       "writes": get(ans["six_gate"], "writes"), "chk": chkexp}
            frame_exp = {"frame_cycles": get(ans["six_gate"], "frame_cycles"),
                         "unloaded": get(ans["six_gate"], "unloaded"), "frame_end_seen": 1024, "pass": True}
        elif label.startswith("G4_ifft_"):
            gate = "G4"; vec = label[len("G4_ifft_"):]; chkexp = get(ans["ifft_chk"], vec)
            row_exp = {"cycles": get(ans["six_gate"], "cycles"), "mismatches": 0,
                       "writes": get(ans["six_gate"], "writes"), "chk": chkexp}
            frame_exp = {"frame_cycles": get(ans["six_gate"], "frame_cycles"),
                         "unloaded": get(ans["six_gate"], "unloaded"), "frame_end_seen": 1024, "pass": True}
        elif label.startswith("G6_") and "_stall_" in label:
            gate = "G6"; is_ifft = label.startswith("G6_ifft_")
            vec = label[len("G6_ifft_stall_"):] if is_ifft else label[len("G6_fft_stall_"):]
            chkexp = get(ans["ifft_chk"] if is_ifft else ans["fft_chk"], vec)
            row_exp = {"cycles": get(ans["stall"], "cycles"), "mismatches": 0,
                       "writes": get(ans["stall"], "writes"), "chk": chkexp}
            frame_exp = {"frame_cycles": get(ans["stall"], "frame_cycles"),
                         "unloaded": get(ans["stall"], "unloaded"), "frame_end_seen": 1024, "pass": True}
        elif label == "G1_marker_random_full":
            gate = "G1"; row_exp = dict(exp["g1"]); frame_exp = dict(exp["g1"])
        elif label == "G2_loadkat_random_full":
            gate = "G2"; row_exp = None; frame_exp = None
        elif label.startswith("G5_roundtrip_"):
            gate = "G5"; row_exp = None; frame_exp = None
        elif label == "G6_stress_random_full": gate = "G6stress"; row_exp = None; frame_exp = None
        elif label == "G7_shell_reg": gate = "G7"; row_exp = None; frame_exp = None
        elif label == "G8_G9_G11_shell_stress": gate = "G8/G9/G11"; row_exp = None; frame_exp = None
        elif label == "G10_shell_stream": gate = "G10"; row_exp = None; frame_exp = None
        else: raise AssertionError(label)

        if row_exp is not None and gate in ("G1", "G3", "G4", "G6"):
            vals = dict(zip(("cycles", "mismatches", "writes", "chk"), m)) if m else {}
            if gate == "G1":
                for k in ("cycles", "mismatches", "writes", "chk"): add(sc, k, get(row_exp, k), vals.get(k))
                mm = rx(txt, r"^frame_cycles=(\d+) unloaded=(\d+) frame_total=(\d+)$", re.M)
                fv = dict(zip(("frame_cycles", "unloaded", "frame_total"), mm)) if mm else {}
                for k in ("frame_cycles", "unloaded", "frame_total"): add(sc, k, get(frame_exp, k), fv.get(k))
                add(sc, "marker_pass", get(frame_exp, "marker_pass"), True if re.search(r"^MARKER PASS$", txt, re.M) else None)
                rd = details.get("G1", {}).get("details", {})
                for k, ev in {"words": 4096, "lane_cells": 4096, "lane_mismatches": 0, "edges_bad": 0}.items():
                    add(sc, k, ev, rd.get(k))
            else:
                for k in ("cycles", "mismatches", "writes", "chk"): add(sc, k, get(row_exp, k), vals.get(k))
                mm = rx(txt, r"^frame_cycles=(\d+) unloaded=(\d+) frame_end_seen=(\d+)$", re.M)
                fv = dict(zip(("frame_cycles", "unloaded", "frame_end_seen"), mm)) if mm else {}
                for k in ("frame_cycles", "unloaded", "frame_end_seen"): add(sc, k, get(frame_exp, k), fv.get(k))
                add(sc, "pass_marker", get(frame_exp, "pass"), True if re.search(r"^FFT RESULT PASS$", txt, re.M) else None)
        if gate == "G2":
            m2 = rx(txt, r"^LOADKAT writes=(\d+) groups=(\d+) cycles=(\d+) writes_engine=(\d+)$", re.M)
            vals = dict(zip(("writes", "groups", "cycles", "writes_engine"), m2)) if m2 else {}
            for k in ("writes", "groups", "cycles", "writes_engine"):
                add(sc, k, get(exp["g2"], k), vals.get(k))
            rd = details.get("G2", {}).get("details", {})
            for k, ev in {"cells": 4096, "lines": 4096, "duplicates": 0}.items(): add(sc, k, ev, rd.get(k))
            for k, ev in {"unique_cells": get(ans["loadkat"], "unique_cells"), "duplicates_known": get(ans["loadkat"], "duplicates")}.items():
                add(sc, k, ev, rd.get("duplicates") if k == "duplicates_known" else rd.get("cells"))
            parser = rd.get("parser") or []
            for i, k in enumerate(("writes", "groups", "cycles", "writes_engine")):
                add(sc, "parser." + k, [4096, 1024, 1239, 24576][i], parser[i] if i < len(parser) else None)
        if gate == "G5":
            vec = label[len("G5_roundtrip_"):]
            m1 = rx(txt, r"^FRAME1 FFT  unloads=(\d+) frame_cycles=(\d+) chk=([0-9a-fA-F]+)$", re.M)
            m2 = rx(txt, r"^FRAME2 IFFT unloads=(\d+) frame_cycles=(\d+) mismatches=(\d+) chk=([0-9a-fA-F]+)$", re.M)
            mxerr = rx(txt, r"^ROUNDTRIP max_err_lsb=(\d+)$", re.M)
            f1 = dict(zip(("unloads", "frame_cycles", "chk"), m1)) if m1 else {}
            f2 = dict(zip(("unloads", "frame_cycles", "mismatches", "chk"), m2)) if m2 else {}
            for k in ("unloads", "frame_cycles", "chk"):
                ev = get(ans["roundtrip_chk1"], vec) if k == "chk" else (1024 if k == "unloads" else 2052)
                add(sc, "frame1." + k, ev, f1.get(k))
            for k in ("unloads", "frame_cycles", "chk"):
                ev = get(ans["roundtrip_chk2"], vec) if k == "chk" else (1024 if k == "unloads" else 2052)
                add(sc, "frame2." + k, ev, f2.get(k))
            add(sc, "frame2.mismatches", 0, f2.get("mismatches"))
            add(sc, "max_err_lsb", 0, mxerr[0] if mxerr else None)
            add(sc, "pass_marker", True, True if re.search(r"^ROUNDTRIP PASS$", txt, re.M) else None)
        if gate == "G6stress":
            flags = rx(txt, r"^STRESS flags underflow=(\d+) overflow=(\d+) frame_error=(\d+)$", re.M)
            fv = dict(zip(("underflow", "overflow", "frame_error"), flags)) if flags else {}
            for k in ("underflow", "overflow", "frame_error"): add(sc, k, get(exp["g6_stress"], k), fv.get(k))
            row = rx(txt, r"^STRESS unloaded=(\d+) stall_cycles=(\d+) mismatches=(\d+) frame_cycles=(\d+) writes=(\d+) chk=([0-9a-fA-F]+)$", re.M)
            rv = dict(zip(("unloaded", "stall_cycles", "mismatches", "frame_cycles", "writes", "chk"), row)) if row else {}
            for k in ("unloaded", "stall_cycles", "mismatches", "frame_cycles", "writes", "chk"):
                add(sc, k, get(exp["g6_stress"], k), rv.get(k))
            add(sc, "pass_marker", True, True if re.search(r"^IO STRESS PASS$", txt, re.M) else None)
        if gate == "G7":
            actual = chk_map(txt)
            add_chk(sc, exp.get("g7_checks", {}), actual, "CHK", exp.get("expected_counts", {}).get("g7_checks", MISSING))
            m7 = rx(txt, r"^SHELL_REG checks=(\d+) errors=(\d+)$", re.M)
            add(sc, "summary.checks", get(ans["g7"], "checks"), m7[0] if m7 else None)
            add(sc, "summary.errors", get(ans["g7"], "errors"), m7[1] if m7 else None)
            add(sc, "pass_marker", True, True if re.search(r"^SHELL_REG PASS$", txt, re.M) else None)
        if gate == "G8/G9/G11":
            actual = chk_map(txt)
            add_chk(sc, exp.get("stress_checks", {}), actual, "CHK", exp.get("expected_counts", {}).get("stress_checks", MISSING))
            gm = get(exp, "g9_stress")
            mid = rx(txt, r"^STRESS frame1 mid: exp_ld=(\d+) exp_ul=(\d+)$", re.M)
            fin = rx(txt, r"^STRESS frame1 final: unloaded=(\d+) total_un=(\d+) mismatches=(\d+) exp_ld=(\d+) exp_ul=(\d+) frame_end_total=(\d+)$", re.M)
            fin2 = rx(txt, r"^STRESS frame2 final: unloaded=(\d+) mismatches=(\d+) exp_ld=(\d+) exp_ul=(\d+)$", re.M)
            sm = rx(txt, r"^SHELL_STRESS checks=(\d+) errors=(\d+) mism=(\d+) total_un=(\d+)$", re.M)
            for key, idx in (("mid.exp_ld", 0), ("mid.exp_ul", 1)):
                add(sc, "g9." + key, get(gm, key), mid[idx] if mid else None)
            for key, idx in (("frame1.unloaded", 0), ("frame1.total_un", 1), ("frame1.mismatches", 2), ("final.exp_ld", 3), ("final.exp_ul", 4), ("frame1.frame_end_total", 5)):
                add(sc, "g9." + key, get(gm, key), fin[idx] if fin else None)
            for key, idx in (("frame2.unloaded", 0), ("frame2.mismatches", 1), ("frame2.exp_ld", 2), ("frame2.exp_ul", 3)):
                add(sc, "g9." + key, get(gm, key), fin2[idx] if fin2 else None)
            for key, idx in (("summary.checks", 0), ("summary.errors", 1), ("summary.mism", 2), ("summary.total_un", 3)):
                add(sc, "g11." + key, get(gm, key), sm[idx] if sm else None)
            for key, chkname in (("flags_persist", "frame2 FLAGS persisted from frame1"), ("flags_cleared", "frame2 FLAGS cleared"), ("flags_end_clean", "frame2 FLAGS end clean"), ("new_underflow", "frame3 FLAGS new underflow"), ("new_clear", "frame3 FLAGS cleared")):
                found = int(actual[chkname], 16) if chkname in actual else None
                add(sc, "g11." + key, get(gm, key), found)
            add(sc, "pass_marker", True, True if re.search(r"^SHELL_STRESS PASS$", txt, re.M) else None)
        if gate == "G10":
            actual = chk_map(txt)
            add_chk(sc, exp.get("g10_checks", {}), actual, "CHK", exp.get("expected_counts", {}).get("g10_checks", MISSING))
            gs = get(exp, "g10_summary")
            m1 = rx(txt, r"^STREAM busy_cycles=(\d+) lg=(\d+) unloaded=(\d+) mismatches=(\d+) frame_end=(\d+)$", re.M)
            m2 = rx(txt, r"^STREAM ahb_start_to_done_cycles=(\d+) width_checks=(\d+) width_mismatches=(\d+)$", re.M)
            m3 = rx(txt, r"^SHELL_STREAM checks=(\d+) errors=(\d+) mismatches=(\d+) unloaded=(\d+) busy=(\d+)$", re.M)
            v1 = dict(zip(("busy_cycles", "lg", "unloaded", "mismatches", "frame_end"), m1)) if m1 else {}
            v2 = dict(zip(("ahb_start_to_done_cycles", "width_checks", "width_mismatches"), m2)) if m2 else {}
            v3 = dict(zip(("checks", "errors", "mismatches_summary", "unloaded_summary", "busy_summary"), m3)) if m3 else {}
            for k, v in {**v1, **v2, **v3}.items(): add(sc, "summary." + k, get(gs, k), v)
            def hx(name):
                return int(actual[name], 16) if name in actual else None
            aliases = {"g10.busy": (get(gs, "busy_cycles"), v1.get("busy_cycles")),
                       "g10.frame_cycles": (2051, hx("FRAME_CYCLES clean full rate")),
                       "g10.frame_cycles_vs_engine": (2051, hx("FRAME_CYCLES vs engine")),
                       "g10.chk_out": ("fde2fdad", actual.get("CHK_OUT")),
                       "g10.wr_count": (24576, hx("WR_COUNT")),
                       "g10.cycles": (1239, hx("CYCLES")),
                       "g10.stage_o": (5, hx("STAGE_O vs engine")),
                       "g10.flags": (0, hx("FLAGS clean full rate")),
                       "g10.flags_ld_stall": (0, hx("LOAD_STALL_CYCLES clean")),
                       "g10.flags_ul_stall": (0, hx("UNLOAD_STALL_CYCLES clean")),
                       "g10.width_checks": (2048, v2.get("width_checks")),
                       "g10.width_mismatches": (0, v2.get("width_mismatches"))}
            for k, (ev, fv) in aliases.items(): add(sc, k, ev, fv)
            outp = runs_dir / Path(rec.get("log", "")).parent / "out.txt" if isinstance(rec, dict) else None
            if outp is not None and outp.is_file():
                data = outp.read_bytes(); fbytes, fsha = len(data), hashlib.sha256(data).hexdigest().upper()
            else: fbytes = fsha = None
            add(sc, "out_bytes", get(gs, "out_bytes"), fbytes)
            add(sc, "out_sha256", get(gs, "out_sha256"), fsha)
            add(sc, "pass_marker", True, True if re.search(r"^SHELL_STREAM PASS$", txt, re.M) else None)
        bad = {k: v for k, v in sc.items() if not v["matched"]}
        for k, v in sc.items():
            totals["expected_total"] += 1
            if v["expected_missing"]: totals["expected_missing"] += 1
            if v["found_missing"]: totals["found_missing"] += 1
            if v["matched"]: totals["matched"] += 1
            elif not v["expected_missing"] and not v["found_missing"]: totals["mismatched"] += 1
        per_run[label] = {"gate": gate, "log": rec.get("log") if isinstance(rec, dict) else None,
                          "scalar_count": len(sc), "matched": len(sc)-len(bad),
                          "status": "PASS" if not bad else "FAIL", "failed_scalars": sorted(bad), "scalars": sc}
        if bad: failures.append({"run": label, "failed": sorted(bad)})
    extra_runs = sorted(set(raw_runs) - set(expected_labels))
    missing_runs = sorted(set(expected_labels) - set(raw_runs))
    passed = (raw.get("status") == "PASS" and not failures and not missing_runs and not extra_runs and
              len(raw_runs) == 52 and totals["expected_total"] == totals["matched"] and
              totals["mismatched"] == 0 and totals["expected_missing"] == 0 and totals["found_missing"] == 0)
    result = {"schema": "R6_SCALAR_AUDIT_V1", "status": "PASS" if passed else "FAIL",
              "raw_report_status": raw.get("status"), "raw_report_file": str(Path(a.report).resolve()),
              "runs_dir": str(runs_dir.resolve()), "expected_run_count": 52, "observed_run_count": len(raw_runs),
              "missing_runs": missing_runs, "extra_runs": extra_runs, "totals": totals,
              "failed_runs": failures,
              "missing_expected_is_fail": True, "missing_found_is_fail": True,
              "expectation_sources": ["known_answers.json", "r6_expected_scalars.json"],
              "per_run": per_run}
    Path(a.out).write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    print(json.dumps({k: result[k] for k in ("status", "raw_report_status", "expected_run_count", "observed_run_count", "totals", "failed_runs")}, indent=2))
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
