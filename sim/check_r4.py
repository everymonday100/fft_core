#!/usr/bin/env python3
"""R4 integration checks: external-port example, SDC, registers, model guard."""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent

EXPECTED_PORTS = {
    "clk": ("input", 1), "rstn": ("input", 1),
    "load_valid": ("input", 1), "load_ready": ("output", 1), "load_data": ("input", 128),
    "unload_valid": ("output", 1), "unload_ready": ("input", 1),
    "unload_data": ("output", 128), "unload_frame_end": ("output", 1),
    "hsel": ("input", 1), "haddr": ("input", 32), "htrans": ("input", 2),
    "hwrite": ("input", 1), "hsize": ("input", 3), "hwdata": ("input", 32),
    "hreadyin": ("input", 1), "hrdata": ("output", 32), "hreadyout": ("output", 1),
    "hresp": ("output", 1), "rd_addr": ("input", 12), "rd_data": ("output", 32),
    "obs": ("output", 32),
}


def tool(envname, default):
    v = os.environ.get(envname) or shutil.which(default)
    if not v:
        raise RuntimeError("missing tool " + default)
    return v


def ports_of(text, module):
    code = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    code = re.sub(r"//[^\n]*", "", code)
    m = re.search(r"\bmodule\s+" + re.escape(module) + r"\s*\((.*?)\)\s*;", code, re.S)
    if not m:
        raise ValueError("module header not found: " + module)
    out = {}
    for d, rng, name in re.findall(
            r"(?m)^\s*(input|output)\s+wire\s*(?:\[([^\]]+)\])?\s*([A-Za-z_]\w*)", m.group(1)):
        if rng:
            hi, lo = [int(x.strip()) for x in rng.split(":")]
            width = abs(hi - lo) + 1
        else:
            width = 1
        out[name] = (d, width)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", nargs="?", default="all", choices=["all", "elab-example", "syn-smoke"])
    ap.add_argument("--report", default="")
    a = ap.parse_args()
    if a.mode == "syn-smoke":
        print(json.dumps({
            "schema": "R4_SYN_SMOKE_NOT_RUN_BY_PUBLIC_TARGET",
            "status": "OPTIONAL_NOT_RUN",
            "note": "Gowin synthesis smoke requires a licensed tool. R4 private result is recorded in R4_SYN_SMOKE.json at release root if run; never P&R acceptance."}, indent=2))
        return 0
    checks = {}
    warnings = []
    ff = (ROOT/"rtl/fft_shell.v").read_text(encoding="utf-8", errors="replace")
    ex = (ROOT/"examples/fft_shell_minimal_top.v").read_text(encoding="utf-8")
    fp, ep = ports_of(ff, "fft_shell"), ports_of(ex, "fft_shell_minimal_top")
    checks["port_map_matches_fft_shell_exactly"] = (fp == ep == EXPECTED_PORTS)
    checks["port_count_22"] = (len(fp) == len(ep) == len(EXPECTED_PORTS) == 22)
    checks["has_real_external_data_ports"] = all(x in ep for x in
        ("load_valid", "load_ready", "load_data", "unload_valid", "unload_ready",
         "unload_data", "unload_frame_end"))
    ex_code = re.sub(r"/\*.*?\*/", " ", ex, flags=re.S)
    ex_code = re.sub(r"//[^\n]*", "", ex_code)
    checks["minimal_top_has_no_internal_agents"] = not re.search(r"\b(lfsr|rdy)\b", ex_code, re.I)

    rtl_lines = [x.strip() for x in (ROOT/"rtl/filelist.f").read_text().splitlines()
                 if x.strip() and not x.startswith("#")]
    checks["rtl_filelist_14_unique"] = (len(rtl_lines) == len(set(rtl_lines)) == 14)
    checks["rtl_filelist_0_sim_model_refs"] = not any(
        ("sim/" in x or "models" in x or "pROMX9" in x) for x in rtl_lines)
    checks["rtl_filelist_only_existing_rtl"] = all(
        (ROOT/x).is_file() and x.startswith("rtl/") for x in rtl_lines)
    targets = list((HERE/"targets").glob("g*.f"))
    checks["eight_gate_target_filelists_have_model_and_one_tb"] = (len(targets) == 8 and all(
        "sim/models/pROMX9.v" in (x.read_text()) and
        len([l for l in x.read_text().splitlines() if l.startswith("sim/tb/")]) == 1
        for x in targets))
    # New example target must also carry the sim model.
    checks["example_target_has_model"] = "sim/models/pROMX9.v" in (HERE/"targets/example_minimal_top.f").read_text()

    # Parse register constant names/values explicitly.
    pairs = re.findall(r"localparam\s+\[7:0\]\s+(A_\w+)\s*=\s*8'h([0-9A-Fa-f]{2})", ff)
    values = sorted(v.upper() for _, v in pairs)
    checks["register_offsets_exact_00_to_24"] = (values == ["00","04","08","0C","10","14","18","1C","20","24"])
    rtl_all = "\n".join((ROOT/x).read_text(encoding="utf-8", errors="replace")
                        if (ROOT/x).suffix in (".v", ".sv") else "" for x in rtl_lines)
    rtl_code = re.sub(r"/\*.*?\*/", " ", rtl_all, flags=re.S)
    rtl_code = re.sub(r"//[^\n]*", "", rtl_code)
    checks["run_frames_0x28_absent_in_rtl"] = ("RUN_FRAMES" not in rtl_code and "28" not in values)

    sdc = (ROOT/"examples/example.sdc").read_text(encoding="utf-8")
    active = "\n".join(x for x in sdc.splitlines() if not x.lstrip().startswith("#"))
    checks["example_sdc_clock_40ns_on_clk_no_loc"] = (
        "create_clock" in active and "-period 40" in active and
        "-waveform {0 20}" in active and "[get_ports {clk}]" in active and
        not re.search(r"\b(?:INS_LOC|IO_LOC|LOC)\b", active) and
        not re.search(r"\b(?:INS_LOC|IO_LOC)\b", sdc))
    ref = ROOT/"constraints/reference/fft_top_shell_demo"
    cst = (ref/"j6i_shell.cst").read_text(encoding="utf-8", errors="replace")
    checks["reference_constraints_remain_demo_only"] = (
        ref.is_dir() and (ref/"README.md").is_file() and
        "only to the reference `fft_top_shell` demo hierarchy" in (ref/"README.md").read_text() and
        len(re.findall(r"(?m)^INS_LOC\b", cst)) == 351 and
        not (ROOT/"constraints/reference_pnr4").exists())

    model = (HERE/"models/pROMX9.v").read_text(encoding="utf-8")
    checks["model_parameter_guard_present"] = (
        "READ_MODE !== 1'b0" in model and "BIT_WIDTH !== 36" in model and
        'RESET_MODE !== "SYNC"' in model and "$fatal" in model)

    forbidden_ext = {".vo", ".vg", ".fs", ".db", ".p", ".pr", ".posp", ".vvp"}
    bad_ext = [str(p.relative_to(ROOT)) for p in ROOT.rglob("*") if p.is_file() and p.suffix.lower() in forbidden_ext]
    checks["no_generated_netlists_bitstreams"] = not bad_ext
    vendor = [str(p.relative_to(ROOT)) for p in ROOT.rglob("*") if "prim_sim_gw5a" in p.name]
    # Split literal tokens so this checker does not match its own source.
    pat = re.compile("pragma" + r"\s+" + "protect|key" + "_block|data" + "_block|All rights " +
                     "reserved|E:[/\\\\]Ollama" + "Models|192\\.168\\.1\\.|COM" +
                     r"\d|programmer\s+serial", re.I)
    hits = []
    for p in ROOT.rglob("*"):
        if p.is_file() and p.name != "RELEASE_MANIFEST.sha256" and pat.search(p.read_text(encoding="utf-8", errors="replace")):
            hits.append(str(p.relative_to(ROOT)))
    checks["no_vendor_model_or_blobs"] = not vendor
    checks["protected_private_scan_0_hits"] = not hits

    iv = tool("IVERILOG", "iverilog")
    vvp = tool("VVP", "vvp")
    keep_work = os.environ.get("R4_WORKDIR")
    if keep_work:
        work = Path(keep_work)
        if work.exists(): shutil.rmtree(work)
        work.mkdir(parents=True)
    else:
        work = Path(tempfile.mkdtemp(prefix="c_io2_r4_"))
    # Actual simulation-model guard runtime test (new TB).
    g = subprocess.run([iv, "-g2012", "-s", "tb_promx9_guard", "-o", str(work/"guard.vvp"),
                        "sim/models/pROMX9.v", "sim/tb/tb_promx9_guard.v"],
                       cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    gr = subprocess.run([vvp, str(work/"guard.vvp")], cwd=str(ROOT), stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, text=True, timeout=30) if g.returncode == 0 else None
    guard_out = (g.stdout or "") + (gr.stdout if gr else "")
    checks["unsupported_param_hard_fails"] = (g.returncode == 0 and gr is not None and
        gr.returncode != 0 and "unsupported configuration" in guard_out)
    (work/"model_guard.log").write_text(guard_out, encoding="utf-8")

    src = [x.strip() for x in (HERE/"targets/example_minimal_top.f").read_text().splitlines()
           if x.strip() and not x.startswith("#")]
    cp = subprocess.run([iv, "-g2012", "-s", "fft_shell_minimal_top", "-o",
                         str(work/"elab_example.vvp")] + src, cwd=str(ROOT),
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (work/"elab_example.log").write_text(cp.stdout, encoding="utf-8")
    checks["example_top_elaborates_with_sim_model"] = (cp.returncode == 0 and (work/"elab_example.vvp").is_file())
    warns = [x for x in cp.stdout.splitlines() if "warning:" in x.lower()]
    warnings.extend(warns)

    mf = subprocess.run([sys.executable, "sim/verify_manifest.py"], cwd=str(ROOT),
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    checks["manifest_verifies"] = (mf.returncode == 0 and "bad=0" in mf.stdout and "missing=0" in mf.stdout)
    if bad_ext: warnings.append("bad_extensions="+repr(bad_ext))
    if hits: warnings.append("scan_hits="+repr(hits))
    if vendor: warnings.append("vendor="+repr(vendor))
    passed = all(checks.values())
    result = {"schema": "R4_INTEGRATION_GATE_V1", "status": "PASS" if passed else "FAIL",
              "mode": a.mode, "checks": checks, "warnings_count": len(warnings),
              "warnings_sample": warnings[:12], "rtl_entries": len(rtl_lines),
              "port_count": len(ep), "register_values": values,
              "tool": {"iverilog": subprocess.run([iv,"-V"], stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,text=True).stdout.splitlines()[0]},
              "manifest_sha256": __import__("hashlib").sha256((ROOT/"RELEASE_MANIFEST.sha256").read_bytes()).hexdigest().upper(),
              "synthesis_smoke": "NOT_CLAIMED (optional; see separate R4 report if run)"}
    print(json.dumps(result, indent=2))
    if a.report:
        Path(a.report).write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    if not keep_work:
        shutil.rmtree(work, ignore_errors=True)
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
