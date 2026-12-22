#!/usr/bin/env python3
"""TOP_OBSERVATION_COVERAGE for the real external-port minimal top.

Not merely a port-width tally: it builds the one-level alias closure of the
shell obs assign and requires each engine output bus/bits to occur in that
reachable expression, then checks wrapper connections are direct identity
wires from every fft_shell output to the same-named top output and every top
input to fft_shell. --negative-control disconnects obs and truncates
unload_data in memory; both mutations must FAIL.
"""
import argparse
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def parse_ports(src, module, style):
    m = re.search(r"module\s+" + re.escape(module) + r"\s*\((.*?)\)\s*;", src, re.S)
    if not m:
        raise ValueError("module " + module)
    ports = {}
    body = m.group(1)
    if style == "engine":
        pat = re.compile(r"^\s*(input|output)\s+(?:wire|reg)?\s*(?:\[(\d+):0\])?\s*(\w+)", re.M)
        for kind, hi, name in pat.findall(body):
            ports[name] = (kind, int(hi)+1 if hi else 1)
    else:
        pat = re.compile(r"^\s*(input|output)\s+wire\s*(?:\[(\d+):(\d+)\])?\s*(\w+)", re.M)
        for kind, hi, lo, name in pat.findall(body):
            ports[name] = (kind, abs(int(hi)-int(lo))+1 if hi else 1)
    return ports


def analyze(eng, shell, top):
    ep = parse_ports(eng, "fft_engine_benes", "engine")
    sp = parse_ports(shell, "fft_shell", "wire")
    tp = parse_ports(top, "fft_shell_minimal_top", "wire")
    # Graph closure over RHS identifiers of shell obs and its wire aliases.
    mo = re.search(r"assign\s+obs\s*=\s*(.*?);", shell, re.S)
    obs_rhs = mo.group(1) if mo else ""
    obs_names = set(re.findall(r"\b([A-Za-z_]\w*)\b", obs_rhs))
    wire_rhs = {}
    for mm in re.finditer(r"assign\s+([A-Za-z_]\w*)\s*=\s*(.*?);", shell, re.S):
        wire_rhs[mm.group(1)] = mm.group(2)
    for mm in re.finditer(r"\bwire\b\s*(?:\[[^\]]+\])?\s*([A-Za-z_]\w*)\s*=\s*(.*?);", shell, re.S):
        wire_rhs[mm.group(1)] = mm.group(2)
    changed = True
    while changed:
        changed = False
        for n in list(obs_names):
            for x in re.findall(r"\b([A-Za-z_]\w*)\b", wire_rhs.get(n, "")):
                if x not in obs_names:
                    obs_names.add(x); changed = True
    obs_text = obs_rhs + "\n" + "\n".join(wire_rhs.get(n, "") for n in obs_names)
    m = re.search(r"fft_engine_benes\s+u_eng\s*\((.*?)\);", shell, re.S)
    if not m:
        return {"status": "FAIL", "reason": "u_eng connection not found"}
    conn = dict(re.findall(r"\.(\w+)\s*\(\s*([^)]+?)\s*\)", m.group(1)))
    eng_out = {k: v[1] for k, v in ep.items() if v[0] == "output"}
    missing_eng = []
    for name, w in eng_out.items():
        net = conn.get(name, "").strip()
        if net not in obs_names and ("eng_" + name) not in obs_names:
            missing_eng.append((name, w)); continue
        if w > 1:
            if re.search(r"\b" + re.escape(net) + r"\b(?!\s*\[)", obs_text):
                continue
            bits = set()
            for mm in re.finditer(re.escape(net) + r"\[(\d+)(?::(\d+))?\]", obs_text):
                hi = int(mm.group(1)); lo = int(mm.group(2)) if mm.group(2) is not None else hi
                bits.update(range(lo, hi+1))
            if len(bits) < w:
                missing_eng.append((name, w-len(bits)))
    inst_top = re.search(r"fft_shell\s+u_fft_shell\s*\((.*?)\);", top, re.S)
    tconn = dict(re.findall(r"\.(\w+)\s*\(\s*([^)]+?)\s*\)", inst_top.group(1))) if inst_top else {}
    missing_out, out_bits = [], 0
    for name, (kind, w) in sp.items():
        if kind != "output":
            continue
        out_bits += w
        # Direct same-name top output and direct identity connection only.
        if tp.get(name) != ("output", w) or tconn.get(name) != name:
            missing_out.append((name, w))
    in_bits, dead_in = 0, []
    for name, (kind, w) in sp.items():
        if kind != "input":
            continue
        in_bits += w
        if tp.get(name) != ("input", w) or tconn.get(name) != name:
            dead_in.append((name, w))
    clean_top = re.sub(r"//[^\n]*|/\*.*?\*/", "", top, flags=re.S)
    no_extra_nets = not re.search(r"^\s*(?:wire|reg)\b", clean_top, re.M)
    report = {
        "schema": "R5_MINIMAL_TOP_COVERAGE_V1",
        "method": "obs alias-expression graph closure + direct identity wrapper connection checks (not width tally)",
        "engine_outputs_names": len(eng_out), "engine_outputs_bits": sum(eng_out.values()),
        "engine_output_bits_reaching_shell_obs": sum(eng_out.values()) - sum(x[1] for x in missing_eng),
        "missing_engine_outputs": missing_eng,
        "fft_shell_output_names": sum(1 for x in sp.values() if x[0] == "output"),
        "fft_shell_output_bits_direct_to_top": out_bits,
        "missing_or_folded_outputs": missing_out,
        "fft_shell_input_bits_live_from_top": in_bits, "dead_inputs": dead_in,
        "unload_data_direct_128_bits": sp.get("unload_data") == ("output", 128) and tconn.get("unload_data") == "unload_data" and tp.get("unload_data") == ("output", 128),
        "wrapper_is_pure_wires_no_internal_nets_agents": no_extra_nets,
        "demo_obs_fold_alone_not_relied_upon": True,
        "pinned_expected_counts": {"engine_output_bits": 267, "shell_output_bits": 229, "input_bits": 216},
        "pins_note": "267/229/216 are intentional pins for the accepted RTL hashes (drift detector), not universal constants; porting the IP requires updating pins and rerunning gates, not deleting checks",
    }
    ok = (not missing_eng and not missing_out and not dead_in and no_extra_nets and
          report["unload_data_direct_128_bits"] and
          report["engine_output_bits_reaching_shell_obs"] == 267 and out_bits == 229 and in_bits == 216)
    report["status"] = "PASS" if ok else "FAIL"
    return report


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--negative-control", action="store_true")
    ap.add_argument("--report", default="")
    a = ap.parse_args()
    eng = (ROOT/"rtl/fft_engine_c_io2_shell.v").read_text(encoding="utf-8", errors="replace")
    shell = (ROOT/"rtl/fft_shell.v").read_text(encoding="utf-8", errors="replace")
    top = (ROOT/"examples/fft_shell_minimal_top.v").read_text(encoding="utf-8", errors="replace")
    base = analyze(eng, shell, top)
    result = base
    if a.negative_control:
        # Mutations are in memory only; accepted/staged files are not edited.
        old_obs = ".obs(obs)"
        old_unload_decl = "output wire [127:0] unload_data,"
        if old_obs not in top or old_unload_decl not in top:
            raise RuntimeError("negative-control mutation anchor missing")
        no_obs = analyze(eng, shell, top.replace(old_obs, ".obs(32'h00000000)"))
        trunc = analyze(eng, shell, top.replace(old_unload_decl, "output wire [63:0] unload_data,"))
        c1 = (base["status"] == "PASS" and no_obs["status"] == "FAIL" and
              ["obs", 32] in [list(x) for x in no_obs.get("missing_or_folded_outputs", [])])
        c2 = (base["status"] == "PASS" and trunc["status"] == "FAIL" and
              ["unload_data", 128] in [list(x) for x in trunc.get("missing_or_folded_outputs", [])])
        old_rd = "^ rd_data"
        old_slice = "eng_unload_data[127:96]"
        if old_rd not in shell or old_slice not in shell:
            raise RuntimeError("shell obs negative-control mutation anchor missing")
        no_rd = analyze(eng, shell.replace(old_rd, "^ 32'd0"), top)
        no_hi = analyze(eng, shell.replace(old_slice, "32'd0"), top)
        c3 = (base["status"] == "PASS" and no_rd["status"] == "FAIL" and
              ["rd_data", 32] in [list(x) for x in no_rd.get("missing_engine_outputs", [])])
        c4 = (base["status"] == "PASS" and no_hi["status"] == "FAIL" and
              ["unload_data", 32] in [list(x) for x in no_hi.get("missing_engine_outputs", [])])
        result = {"schema": "R5_COVERAGE_NEGATIVE_CONTROLS_V1", "baseline": base,
                  "controls": [
                      {"mutation": "disconnect obs (tie u_fft_shell.obs to 0)",
                       "expected": "FAIL missing obs", "status": no_obs["status"],
                       "missing": no_obs.get("missing_or_folded_outputs"), "observed_fail_as_expected": c1},
                      {"mutation": "truncate top unload_data to [63:0]",
                       "expected": "FAIL missing 128-bit unload_data", "status": trunc["status"],
                       "missing": trunc.get("missing_or_folded_outputs"), "observed_fail_as_expected": c2},
                      {"mutation": "remove ^ rd_data term from shell obs (replace ^ rd_data by ^ 32'd0)",
                       "expected": "FAIL missing_engine_outputs=('rd_data',32)", "status": no_rd["status"],
                       "missing": no_rd.get("missing_engine_outputs"), "observed_fail_as_expected": c3},
                      {"mutation": "zero upper slice eng_unload_data[127:96] in shell unload_xor alias",
                       "expected": "FAIL missing_engine_outputs=('unload_data',32)", "status": no_hi["status"],
                       "missing": no_hi.get("missing_engine_outputs"), "observed_fail_as_expected": c4}],
                  "status": "PASS" if c1 and c2 and c3 and c4 else "FAIL",
                  "note": "negative-control PASS means deliberately broken coverage failed audit; accepted files unmodified"}
    print(json.dumps(result, indent=2))
    if a.report:
        Path(a.report).write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
