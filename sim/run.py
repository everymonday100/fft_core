#!/usr/bin/env python3
"""Portable C_IO2 fft_shell simulation gates G1..G11.

Every run happens in a fresh job-local directory containing the 34 runtime ROM
hex files plus the chosen bare vec_in.hex/gold.hex.  No accepted RTL/TB/golden
is edited.  The project-authored pROMX9 behavioral model is simulation-only.
"""
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
HEX = ROOT / "rtl" / "hex"
GOLDEN = HERE / "golden"
TARGETS = HERE / "targets"
REQUIRED_ANSWER_KEYS = ("fft_order", "fft_chk", "ifft_order", "ifft_chk",
                        "roundtrip_order", "roundtrip_chk1", "roundtrip_chk2",
                        "six_gate", "stall", "stress", "marker_edges",
                        "loadkat", "g7", "g10", "g11")
try:
    ANSWERS = json.loads((HERE / "known_answers.json").read_text(encoding="utf-8"))
    missing_expectations = [k for k in REQUIRED_ANSWER_KEYS if k not in ANSWERS]
    if missing_expectations:
        raise ValueError("missing expectation keys " + repr(missing_expectations))
    GOLDEN_SHA = {}
    for line in (HERE / "golden.sha256").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            h, n = line.split("  ", 1); GOLDEN_SHA[n] = h.upper()
    if len(GOLDEN_SHA) != 46:
        raise ValueError("golden.sha256 must have 46 entries")
except Exception as exc:
    print("PREFLIGHT FAIL: missing/corrupt golden expectation metadata: " + repr(exc), file=sys.stderr)
    raise SystemExit(2)


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest().upper()


def exe(envname, default):
    value = os.environ.get(envname) or shutil.which(default)
    if not value:
        raise RuntimeError(f"missing tool: {default}; set {envname}")
    return value


def read_list(path):
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            out.append(line)
    return out


TARGET_SPEC = {
    "g1_marker": ("tb_fft_prod", "sim/tb/tb_marker.v"),
    "g2_loadkat": ("tb_fft_prod", "sim/tb/tb_loadkat.v"),
    "g3_g4_io2": ("tb_fft_prod", "sim/tb/tb_io2.v"),
    "g5_roundtrip": ("tb_fft_prod", "sim/tb/tb_roundtrip.v"),
    "g6_engine_stress": ("tb_fft_prod", "sim/tb/tb_stress.v"),
    "g7_reg": ("tb_shell_reg", "sim/tb/tb_shell_reg.v"),
    "g10_stream": ("tb_shell_stream", "sim/tb/tb_shell_stream.v"),
    "g8_g9_g11_stress": ("tb_shell_stress", "sim/tb/tb_shell_stress.v"),
}


class PreflightError(Exception):
    pass


def tool_version(path):
    p = subprocess.run([path, "-V"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, encoding="utf-8", errors="replace", timeout=30)
    return "\n".join(p.stdout.splitlines()[:8]).strip()


def compile_targets(targets, outdir, iv, reports=None):
    build = outdir / "_build"
    build.mkdir(parents=True, exist_ok=True)
    for name in targets:
        top, tb = TARGET_SPEC[name]
        flist = TARGETS / f"{name}.f"
        if not flist.is_file():
            raise RuntimeError(f"missing per-target filelist: {flist}")
        sources = read_list(flist)
        if f"sim/models/pROMX9.v" not in sources or tb not in sources:
            raise RuntimeError(f"target {name}: model/TB missing from filelist")
        vvpp = build / f"{name}.vvp"
        log = build / f"{name}.compile.log"
        cmd = [iv, "-g2012", "-s", top, "-o", str(vvpp)] + sources
        t0 = time.time()
        p = subprocess.run(cmd, cwd=str(ROOT), stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                           errors="replace", timeout=300)
        log.write_text(p.stdout, encoding="utf-8", newline="\n")
        if p.returncode or not vvpp.is_file():
            raise RuntimeError(f"compile failed {name} rc={p.returncode}: {p.stdout[-1000:]}")
        if reports is not None:
            reports[name] = {"top": top, "tb": tb, "filelist": f"sim/targets/{name}.f",
                             "filelist_sha256": sha(flist), "rc": p.returncode,
                             "elapsed_s": round(time.time()-t0, 3),
                             "compile_log": f"_build/{name}.compile.log",
                             "compile_warnings": sum("warning:" in x for x in p.stdout.splitlines())}


def runtime_hex_names():
    manifest = HERE / "runtime_hex.sha256"
    if not manifest.is_file():
        raise RuntimeError("missing sim/runtime_hex.sha256")
    return [line.split("  ", 1)[1] for line in manifest.read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")]


def stage_run(outdir, label, target, plusargs, vec=None, gold=None, iv=None, vvp=None, timeout=1800):
    """Copy required data then run vvp; return only JSON-safe structured data."""
    rd = outdir / label
    if rd.exists():
        shutil.rmtree(rd)
    rd.mkdir(parents=True)
    expected_hash = {}
    for line in (HERE / "runtime_hex.sha256").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            h, n = line.split("  ", 1)
            expected_hash[n] = h
    for n in runtime_hex_names():
        s = HEX / n
        if not s.is_file():
            raise PreflightError(f"{label}: missing runtime hex {n}")
        if sha(s) != expected_hash[n]:
            raise PreflightError(f"{label}: runtime hex hash mismatch {n}")
        shutil.copyfile(s, rd / n)
    if vec:
        s = GOLDEN / vec
        expected = GOLDEN_SHA.get(vec)
        if expected is None:
            raise PreflightError(f"{label}: missing golden-hash expectation for vector {vec}")
        if not s.is_file():
            raise PreflightError(f"{label}: missing vector {vec}")
        if sha(s) != expected:
            raise PreflightError(f"{label}: vector hash mismatch {vec}")
        shutil.copyfile(s, rd / "vec_in.hex")
    if gold:
        s = GOLDEN / gold
        expected = GOLDEN_SHA.get(gold)
        if expected is None:
            raise PreflightError(f"{label}: missing golden-hash expectation for {gold}")
        if not s.is_file():
            raise PreflightError(f"{label}: missing golden {gold}")
        if sha(s) != expected:
            raise PreflightError(f"{label}: golden hash mismatch {gold}")
        shutil.copyfile(s, rd / "gold.hex")
    # Preflight in the actual vvp CWD: all 34 ROM and any requested bare data.
    for n in runtime_hex_names() + ([ "vec_in.hex", "gold.hex"] if vec or gold else []):
        if not (rd / n).is_file():
            raise PreflightError(f"{label}: preflight missing {n} in CWD")
    vvpp = outdir / "_build" / f"{target}.vvp"
    cmd = [vvp, str(vvpp)] + list(plusargs)
    t0 = time.time()
    timed_out = False
    with open(rd / "run.log", "w", encoding="utf-8", newline="\n") as fh:
        try:
            p = subprocess.run(cmd, cwd=str(rd), stdout=fh, stderr=subprocess.STDOUT,
                               timeout=timeout)
            rc = p.returncode
        except subprocess.TimeoutExpired:
            rc = 124
            timed_out = True
    txt = (rd / "run.log").read_text(encoding="utf-8", errors="replace")
    badlog = re.findall(r"(?i)unable to open[^\n]*|\$readmemh[^\n]*(?:warning|error)[^\n]*|\\bwarning:\\s*\\$readmem[^\n]*", txt)
    rec = {"target": target, "plusargs": list(plusargs), "vec": vec, "gold": gold,
           "rc": rc, "timeout": timed_out, "bad_log": badlog[:3],
           "elapsed_s": round(time.time()-t0, 3),
           "log": f"{label}/run.log", "workdir": label}
    (rd / "run.json").write_text(json.dumps(rec, indent=1)+"\n", encoding="utf-8")
    return rec, txt, rd


def result_ok(ctx):
    return ctx["rc"] == 0 and not ctx["timeout"] and not ctx["bad_log"]


def run_many(outdir, vvp, jobs, out, reuse=False):
    results = {}

    def one(item):
        label, target, plusargs, vec, gold = item
        if reuse:
            rd = outdir / label
            rj = rd / "run.json"
            lg = rd / "run.log"
            if rj.is_file() and lg.is_file():
                old = json.loads(rj.read_text(encoding="utf-8"))
                if old.get("target") == target and old.get("plusargs") == list(plusargs):
                    return label, old, lg.read_text(encoding="utf-8", errors="replace"), rd
        rec, txt, rd = stage_run(outdir, label, target, plusargs, vec, gold, vvp=vvp)
        return label, rec, txt, rd

    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        futs = [pool.submit(one, x) for x in out["_jobs"]]
        for fut in concurrent.futures.as_completed(futs):
            label, rec, txt, rd = fut.result()
            results[label] = (rec, txt, rd)
            print(("PASS" if result_ok(rec) else "FAIL"), label, flush=True)
    return results


def parse_io(txt):
    m = re.search(r"cycles=(\d+) mismatches=(\d+) writes=(\d+) chk=([0-9a-fA-F]{8})", txt)
    f = re.search(r"frame_cycles=(\d+) unloaded=(\d+)", txt)
    return ({"cycles": int(m.group(1)), "mismatches": int(m.group(2)),
             "writes": int(m.group(3)), "chk": m.group(4).lower()} if m else None,
            {"frame_cycles": int(f.group(1)), "unloaded": int(f.group(2))} if f else None,
            "FFT RESULT PASS" in txt, "FFT RESULT FAIL" in txt)


def write_report(path, data):
    path.write_text(json.dumps(data, indent=2)+"\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("gates", nargs="*", default=["all"])
    ap.add_argument("--outdir", default=str(HERE / "runs"))
    ap.add_argument("--report", default=str(ROOT / "R3_SIM_GATE.json"))
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--timeout", type=int, default=1800)
    ap.add_argument("--reuse-results", action="store_true",
                    help="evaluate existing per-run logs (no vvp rerun); for deterministic report rebuild")
    args = ap.parse_args()
    outdir = Path(args.outdir).resolve()
    outdir.mkdir(parents=True, exist_ok=True)
    iv = exe("IVERILOG", "iverilog")
    vvp = exe("VVP", "vvp")
    selected = [x.upper() for x in args.gates]
    if "ALL" in selected or "all" in args.gates:
        want = [f"G{i}" for i in range(1, 12)]
    else:
        want = []
        for x in selected:
            if re.fullmatch(r"G(?:[1-9]|1[01])", x):
                want.append(x)
            else:
                ap.error(f"unknown gate {x}")
    want = sorted(set(want), key=lambda x: int(x[1:]))
    need_targets = set()
    gate_targets = {"G1": ["g1_marker"], "G2": ["g2_loadkat"],
                    "G3": ["g3_g4_io2"], "G4": ["g3_g4_io2"],
                    "G5": ["g5_roundtrip"], "G6": ["g6_engine_stress"],
                    "G7": ["g7_reg"], "G8": ["g8_g9_g11_stress"],
                    "G9": ["g8_g9_g11_stress"], "G10": ["g10_stream"],
                    "G11": ["g8_g9_g11_stress"]}
    for g in want:
        need_targets.update(gate_targets[g])
    # Dependencies needed to evaluate a gate (G3/G4 share tb_io2 etc.).
    builds = {}
    compile_targets(sorted(need_targets), outdir, iv, builds)

    jobs = []
    def add(label, target, plus=(), vec=None, gold=None):
        jobs.append((label, target, tuple(plus), vec, gold))
    if any(g in want for g in ("G1", "G3", "G4", "G6")):
        # G1/G3/G4/G6 use the same vector names but separate job dirs.
        pass
    if "G1" in want:
        add("G1_marker_random_full", "g1_marker", (), "par_seed_vec_random_full.hex", "par_seed_gold_random_full.hex")
    if "G2" in want:
        add("G2_loadkat_random_full", "g2_loadkat", (), "par_seed_vec_random_full.hex", "par_seed_gold_random_full.hex")
    if "G3" in want:
        for n in ANSWERS["fft_order"]:
            add(f"G3_fft_{n}", "g3_g4_io2", (), f"par_seed_vec_{n}.hex", f"par_seed_gold_{n}.hex")
    if "G4" in want:
        for n in ANSWERS["ifft_order"]:
            add(f"G4_ifft_{n}", "g3_g4_io2", ("+ifft",), f"par_seed_vec_{n}.hex", f"gold_ifft_{n}.hex")
    if "G5" in want:
        for n in ANSWERS["roundtrip_order"]:
            add(f"G5_roundtrip_{n}", "g5_roundtrip", (), f"par_seed_vec_{n}.hex", f"gold_roundtrip_{n}.hex")
    if "G6" in want:
        add("G6_stress_random_full", "g6_engine_stress", (), "par_seed_vec_random_full.hex", "par_seed_gold_random_full.hex")
        for n in ANSWERS["fft_order"]:
            add(f"G6_fft_stall_{n}", "g3_g4_io2", ("+stall",), f"par_seed_vec_{n}.hex", f"par_seed_gold_{n}.hex")
        for n in ANSWERS["ifft_order"]:
            add(f"G6_ifft_stall_{n}", "g3_g4_io2", ("+ifft", "+stall"), f"par_seed_vec_{n}.hex", f"gold_ifft_{n}.hex")
    if "G7" in want:
        add("G7_shell_reg", "g7_reg", ())
    if "G8" in want or "G9" in want or "11" in want or "G11" in want:
        add("G8_G9_G11_shell_stress", "g8_g9_g11_stress", (), "par_seed_vec_random_full.hex", "par_seed_gold_random_full.hex")
    if "G10" in want:
        add("G10_shell_stream", "g10_stream", (), "par_seed_vec_random_full.hex", "par_seed_gold_random_full.hex")
    # The gate runner intentionally stages each case afresh. G1 marker may
    # need the accepted frozen TB only; no vendor model is in any target list.
    out = {"_jobs": jobs}
    try:
        results = run_many(outdir, vvp, args.jobs, out, reuse=args.reuse_results)
    except PreflightError as e:
        message = f"PREFLIGHT FAIL: {e}"
        print(message, file=sys.stderr)
        write_report(Path(args.report), {
            "schema": "R3_SIM_GATE_V1", "status": "FAIL_PREFLIGHT",
            "error": str(e), "selected": want, "failed_gates": want,
            "gates": {}, "runs": {},
            "tool": {"iverilog": tool_version(iv), "vvp": tool_version(vvp),
                     "python": sys.version.split()[0]},
        })
        return 2
    gates = {}
    failures = []
    def record(g, ok, details):
        gates[g] = {"pass": bool(ok), "details": details}
        if not ok:
            failures.append(g)

    if "G1" in want:
        rec, txt, rd = results["G1_marker_random_full"]
        gold = [x.strip() for x in (rd/"gold.hex").read_text().splitlines() if x.strip()]
        outd = {}
        for line in (rd/"out.txt").read_text().splitlines():
            p = line.split()
            if len(p) == 5:
                base = int(p[0])
                for L in range(4): outd[base+L] = p[1+L]
        bad = [i for i in range(4096) if outd.get(i) != gold[i]]
        mem = {}
        for line in (rd/"lane_mem.txt").read_text().splitlines():
            p = line.split()
            if p and p[0] == "M": mem[int(p[1])] = p[2]
        membad = [i for i in range(4096) if mem.get(i) != gold[i]]
        edges = [a for a in ANSWERS["marker_edges"] if outd.get(a) != gold[a]]
        ok = result_ok(rec) and "MARKER PASS" in txt and not bad and not membad and len(outd)==4096 and len(mem)==4096 and not edges
        record("G1", ok, {"words":len(outd),"mismatches":len(bad),"lane_cells":len(mem),"lane_mismatches":len(membad),"edges_bad":len(edges),"run":rec})
    if "G2" in want:
        rec, txt, rd = results["G2_loadkat_random_full"]
        m = re.search(r"LOADKAT writes=(\d+) groups=(\d+) cycles=(\d+) writes_engine=(\d+)", txt)
        cells = {}; n = 0; dup = 0
        for line in (rd/"load_writes.txt").read_text().splitlines():
            p = line.split()
            if p and p[0] == "LO":
                n += 1; key=(int(p[1]),int(p[2]))
                if key in cells: dup += 1
                cells[key]=p[3]
        exp=ANSWERS["loadkat"]
        ok = result_ok(rec) and m is not None and len(cells)==exp["unique_cells"] and n==exp["writes"] and dup==0 and all(int(m.group(i))==exp[k] for i,k in ((1,"writes"),(2,"groups"),(3,"cycles")))
        record("G2", ok, {"cells":len(cells),"lines":n,"duplicates":dup,"parser":m.groups() if m else None,"run":rec})
    if "G3" in want or "G4" in want:
        for g in ("G3","G4"):
            if g not in want: continue
            names=ANSWERS["fft_order" if g=="G3" else "ifft_order"]
            expchk=ANSWERS["fft_chk" if g=="G3" else "ifft_chk"]
            bad=[]
            detail={}
            for n in names:
                lab=f"{g}_fft_{n}" if g=="G3" else f"{g}_ifft_{n}"
                rec, txt, rd = results[lab]
                row,fr,passflag,failflag=parse_io(txt)
                ok=(result_ok(rec) and passflag and not failflag and row and fr and row["mismatches"]==0 and row["chk"]==expchk[n].lower() and row["cycles"]==1239 and row["writes"]==24576 and fr["frame_cycles"]==2052 and fr["unloaded"]==1024)
                if not ok: bad.append(n)
                detail[n]={"pass":bool(ok),"row":row,"frame":fr,"run":rec}
            record(g, not bad, {"passed":len(names)-len(bad),"total":len(names),"bad":bad,"cases":detail})
    if "G5" in want:
        bad=[]; detail={}
        for n in ANSWERS["roundtrip_order"]:
            rec,txt,rd=results[f"G5_roundtrip_{n}"]
            f1=re.search(r"FRAME1 FFT\s+unloads=(\d+) frame_cycles=(\d+) chk=([0-9a-fA-F]+)",txt)
            f2=re.search(r"FRAME2 IFFT unloads=(\d+) frame_cycles=(\d+) mismatches=(\d+) chk=([0-9a-fA-F]+)",txt)
            me=re.search(r"ROUNDTRIP max_err_lsb=(\d+)",txt)
            ok=(result_ok(rec) and "ROUNDTRIP PASS" in txt and f1 and f2 and me and int(f1.group(1))==1024 and int(f1.group(2))==2052 and f1.group(3).lower()==ANSWERS["roundtrip_chk1"][n].lower() and int(f2.group(1))==1024 and int(f2.group(2))==2052 and int(f2.group(3))==0 and f2.group(4).lower()==ANSWERS["roundtrip_chk2"][n].lower() and int(me.group(1))==0)
            if not ok: bad.append(n)
            detail[n]={"pass":bool(ok),"frame1":list(f1.groups()) if f1 else None,"frame2":list(f2.groups()) if f2 else None,"max_err":int(me.group(1)) if me else None,"run":rec}
        record("G5", not bad, {"passed":len(ANSWERS["roundtrip_order"])-len(bad),"total":len(ANSWERS["roundtrip_order"]),"bad":bad,"cases":detail})
    if "G6" in want:
        bad=[]; detail={}
        rec,txt,rd=results["G6_stress_random_full"]
        m=re.search(r"STRESS unloaded=(\d+) stall_cycles=(\d+) mismatches=(\d+) frame_cycles=(\d+) writes=(\d+) chk=([0-9a-fA-F]+)",txt)
        exp=ANSWERS["stress"]
        ok=(result_ok(rec) and "IO STRESS PASS" in txt and exp["flags"] in txt and m and int(m.group(1))==1024 and int(m.group(3))==0 and int(m.group(5))==24576 and m.group(6).lower()=="fde2fdad")
        detail["stress_random_full"]={"pass":bool(ok),"match":list(m.groups()) if m else None,"run":rec}
        if not ok: bad.append("stress_random_full")
        for kind,names,chks,plusargs in (("fft",ANSWERS["fft_order"],ANSWERS["fft_chk"],["+stall"]),("ifft",ANSWERS["ifft_order"],ANSWERS["ifft_chk"],["+ifft","+stall"])):
            for n in names:
                lab=f"G6_{kind}_stall_{n}"
                rec,txt,rd=results[lab]
                row,fr,passflag,failflag=parse_io(txt)
                ok=(result_ok(rec) and passflag and not failflag and row and fr and row["mismatches"]==0 and row["chk"]==chks[n].lower() and row["cycles"]==1239 and row["writes"]==24576 and fr["frame_cycles"]==2364 and fr["unloaded"]==1024)
                detail[lab]={"pass":bool(ok),"row":row,"frame":fr,"run":rec}
                if not ok: bad.append(lab)
        record("G6", not bad, {"bad":bad,"cases":detail})
    if "G7" in want:
        rec,txt,rd=results["G7_shell_reg"]
        m=re.search(r"SHELL_REG checks=(\d+) errors=(\d+)",txt)
        ok=result_ok(rec) and m and int(m.group(1))==33 and int(m.group(2))==0 and "SHELL_REG PASS" in txt
        record("G7",ok,{"checks":int(m.group(1)) if m else None,"errors":int(m.group(2)) if m else None,"run":rec})
    if "G8" in want or "G9" in want or "G11" in want:
        rec,txt,rd=results["G8_G9_G11_shell_stress"]
        m=re.search(r"SHELL_STRESS checks=(\d+) errors=(\d+) mism=(\d+) total_un=(\d+)",txt)
        overall=result_ok(rec) and m and int(m.group(1))==16 and int(m.group(2))==0 and int(m.group(3))==0 and int(m.group(4))==2048 and "SHELL_STRESS PASS" in txt
        g8_lines=["CHK PASS frame2 FLAGS persisted from frame1 = 00000007","CHK PASS frame2 FLAGS cleared = 00000000","CHK PASS frame3 FLAGS new underflow = 00000001"]
        g9_lines=["STRESS frame1 mid: exp_ld=6 exp_ul=0","CHK PASS frame1 mid LDSTALL = 00000006","CHK PASS frame1 mid LDSTALL after ignored START = 00000006","CHK PASS frame1 final LDSTALL = 00000006","CHK PASS frame1 final ULSTALL = 0000007c","STRESS frame1 final: unloaded=1024 total_un=1024 mismatches=0 exp_ld=6 exp_ul=124 frame_end_total=1","CHK PASS frame2 LDSTALL clean = 00000000","CHK PASS frame2 ULSTALL clean = 00000000"]
        g11_lines=["STRESS frame1 final: unloaded=1024 total_un=1024 mismatches=0 exp_ld=6 exp_ul=124 frame_end_total=1","STRESS frame2 final: unloaded=1024 mismatches=0 exp_ld=0 exp_ul=0"]
        for g,lines in (("G8",g8_lines),("G9",g9_lines),("G11",g11_lines)):
            if g in want:
                ok=bool(overall) and all(s in txt for s in lines)
                record(g,ok,{"matches":{s:(s in txt) for s in lines},"summary":list(m.groups()) if m else None,"run":rec})
    if "G10" in want:
        rec,txt,rd=results["G10_shell_stream"]
        mb=re.search(r"STREAM busy_cycles=(\d+) lg=(\d+) unloaded=(\d+) mismatches=(\d+) frame_end=(\d+)",txt)
        ma=re.search(r"STREAM ahb_start_to_done_cycles=(\d+) width_checks=(\d+) width_mismatches=(\d+)",txt)
        ms=re.search(r"SHELL_STREAM checks=(\d+) errors=(\d+) mismatches=(\d+) unloaded=(\d+) busy=(\d+)",txt)
        outfile=rd/"out.txt"
        outsha=sha(outfile) if outfile.is_file() else None
        outlen=outfile.stat().st_size if outfile.is_file() else None
        exp=ANSWERS["g10"]
        ok=(result_ok(rec) and mb and ma and ms and int(mb.group(1))==3292 and int(mb.group(2))==1024 and int(mb.group(3))==1024 and int(mb.group(4))==0 and int(mb.group(5))==1 and int(ma.group(1))==3296 and int(ma.group(2))>0 and int(ma.group(3))==0 and int(ms.group(1))==12 and int(ms.group(2))==0 and int(ms.group(3))==0 and int(ms.group(4))==1024 and int(ms.group(5))==3292 and "CHK PASS FRAME_CYCLES clean full rate = 00000803" in txt and "SHELL_STREAM PASS" in txt and outsha==exp["out_sha256"] and outlen==exp["out_bytes"])
        record("G10",ok,{"busy":list(mb.groups()) if mb else None,"ahb":list(ma.groups()) if ma else None,"summary":list(ms.groups()) if ms else None,"out_sha256":outsha,"out_bytes":outlen,"run":rec})
    data={"schema":"R3_SIM_GATE_V1","generated_at":time.strftime("%Y-%m-%dT%H:%M:%S%z"),
          "status":"PASS" if not failures and set(want)=={f"G{i}" for i in range(1,12)} else ("PASS_PARTIAL" if not failures else "FAIL"),
          "selected":want,"failed_gates":failures,
          "tool":{"iverilog":tool_version(iv),"vvp":tool_version(vvp),"python":sys.version.split()[0],
                  "iverilog_env":os.environ.get("IVERILOG","PATH"),"vvp_env":os.environ.get("VVP","PATH")},
          "hashes":{"model_sha256":sha(HERE/"models/pROMX9.v"),"known_answers_sha256":sha(HERE/"known_answers.json"),"golden_sha256_manifest":sha(HERE/"golden.sha256"),"rtl_filelist_sha256":sha(ROOT/"rtl/filelist.f")},
          "expectations": ANSWERS,
          "builds":builds,"gates":gates,
          "runs":{k:{"rc":v[0]["rc"],"elapsed_s":v[0]["elapsed_s"],"log":v[0]["log"],"bad_log":v[0]["bad_log"]} for k,v in sorted(results.items())}}
    # Do not put machine-specific executable paths in distributable JSON.
    data["tool"].pop("iverilog_env",None); data["tool"].pop("vvp_env",None)
    report=Path(args.report)
    write_report(report,data)
    print("R3_SIM_GATE",data["status"],"failed",failures)
    return 0 if not failures else 1


if __name__=="__main__":
    sys.exit(main())
