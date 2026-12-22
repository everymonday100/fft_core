#!/usr/bin/env python3
"""P0 truth/metadata checks for package v1.0.2; optional verifier negative controls."""
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def no_bad_keys(obj):
    bad = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            if not k or k != k.strip(): bad.append(k)
            bad += no_bad_keys(v)
    elif isinstance(obj, list):
        for v in obj: bad += no_bad_keys(v)
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", default="")
    ap.add_argument("--negative-control", action="store_true")
    a = ap.parse_args()
    checks = {}
    d = json.loads((ROOT/"ipcore.json").read_text(encoding="utf-8"))
    checks["ip_version_1_0_0"] = d.get("ip_version") == "1.0.0" and "version" not in d
    checks["package_version_1_0_2"] = d.get("package_version") == "1.0.2"
    checks["status_published"] = d.get("status") == "published"
    checks["top_fft_shell_and_no_run_frames"] = d.get("top_module") == "fft_shell" and d.get("run_frames_0x28_present") is False and d.get("register_map") == "0x00..0x24 only"
    checks["gw5a_lock_recorded"] = "Gowin GW5A" in d.get("device_lock", "") and "pROMX9" in d.get("device_lock", "")
    smoke = d.get("synthesis_smoke", {})
    checks["bsram_178_logical_marked_and_290_physical"] = smoke.get("BSRAM_preconversion_logical") == 178 and smoke.get("BSRAM_postconversion_physical_from_accepted_flow") == 290 and smoke.get("publish_178_as_utilization") is False
    checks["ipcore_all_keys_no_whitespace"] = not no_bad_keys(d)
    checks["gitattributes_hash_matches_field"] = d.get("distribution", {}).get("gitattributes_sha256") == hashlib.sha256((ROOT/".gitattributes").read_bytes()).hexdigest().upper()
    required = ["README.md", "PERFORMANCE.md", "KNOWN_LIMITATIONS.md", "RELEASE_STATUS.md", "RELEASE_NOTES.md", "docs/PORTABILITY.md", "docs/DISTRIBUTION.md", "docs/distribution_classification.json", "DISTRIBUTION_METADATA.sha256", ".gitattributes", ".github/ISSUE_TEMPLATE/bug_report.yml", ".github/ISSUE_TEMPLATE/distribution_issue.yml"]
    checks["required_p0_files_exist"] = all((ROOT/x).is_file() for x in required)
    # No obsolete pre-R6/pre-publication truth in shipped text/data.
    stale = ["Not yet published", "not-published", "publication remains prohibited", "R6 still must run", "R5 documentation complete", "release-candidate-R5"]
    text_ext = {".md", ".json", ".txt", ".yml", ".yaml", ".sdc", ".py"}
    stale_hits = []
    for p in ROOT.rglob("*"):
        if p.resolve() == Path(__file__).resolve():
            continue  # the checker contains its own forbidden-token test strings
        if p.is_file() and p.suffix.lower() in text_ext and "__pycache__" not in p.parts and "runs" not in p.parts:
            t = p.read_text(encoding="utf-8", errors="replace")
            for s in stale:
                if s in t: stale_hits.append((p.relative_to(ROOT).as_posix(), s))
    checks["no_pre_r6_publication_staleness"] = not stale_hits
    readme = re.sub(r"\s+", " ", (ROOT/"README.md").read_text(encoding="utf-8"))
    perf = re.sub(r"\s+", " ", (ROOT/"PERFORMANCE.md").read_text(encoding="utf-8"))
    known = (ROOT/"KNOWN_LIMITATIONS.md").read_text(encoding="utf-8")
    port = (ROOT/"docs/PORTABILITY.md").read_text(encoding="utf-8")
    dist = (ROOT/"docs/DISTRIBUTION.md").read_text(encoding="utf-8")
    status = (ROOT/"RELEASE_STATUS.md").read_text(encoding="utf-8")
    checks["board_identity_same_tang_non_shipped_carrier"] = all(x in readme+perf+known for x in ["Sipeed Tang Mega 138K Pro Dock", "carrier", "not shipped"])
    checks["fft_top_shell_placeable_routed_not_package"] = "placeable and already routed" in readme and "85 placed" in perf and "not included" in perf.lower()
    checks["single_frame_gap_2_65_scoped"] = "2.655" in perf and "1240" in perf and "stopped" in perf.lower() and "not a delivered" in perf.lower()
    checks["bsram_290_plus_base31_not_fft"] = "+31" in perf and "base memory" in perf and "not FFT" in perf
    checks["portability_probe_15_shapes_and_revision_caveat"] = all(x in port for x in ["15", "syn_romstyle=\"logic\"", "2048×9", "512×36", "1232×16", "1232×36", "B≠C", "reserve lever"])
    checks["release_status_has_not_run_and_classes"] = all(x in status for x in ["**NOT_RUN**", "PASS_SMOKE_ONLY", "FAIL_RECORDED", "synthesis-only"])
    checks["distribution_39_145_and_text_auto_warning"] = all(x in dist for x in ["39", "145", "37", "* text=auto", "VERIFY_AT_CONSUMPTION"])
    checks["issue_forms_require_versions_and_verify"] = all(all(x in (ROOT/p).read_text(encoding="utf-8") for x in ["Tool versions and OS", "Manifest verification output", "sim/verify_manifest.py"]) for p in [".github/ISSUE_TEMPLATE/bug_report.yml", ".github/ISSUE_TEMPLATE/distribution_issue.yml"])
    vm = subprocess.run([sys.executable, str(ROOT/"sim"/"verify_manifest.py")], cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    checks["manifest_plus_distribution_verify_OK"] = vm.returncode == 0 and "bad=0 missing=0" in vm.stdout and "status=OK" in vm.stdout and "rule=* -text" in vm.stdout
    result = {"schema": "R5_P0_GATE_V1", "status": "PASS" if all(checks.values()) else "FAIL",
              "checks": checks, "stale_hits": stale_hits, "manifest_verify_output": vm.stdout.strip()}
    if a.negative_control:
        controls = []
        with tempfile.TemporaryDirectory(prefix="c_io2_p0_") as td:
            base = Path(td)/"pkg"
            shutil.copytree(ROOT, base, ignore=shutil.ignore_patterns(".git", "__pycache__", "runs"))
            def run_v(label, expect_fail):
                cp = subprocess.run([sys.executable, str(base/"sim"/"verify_manifest.py")], cwd=str(base), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                controls.append({"mutation": label, "observed_rc": cp.returncode, "expected_fail": expect_fail,
                                 "observed_fail_as_expected": expect_fail and cp.returncode != 0 and "DISTRIBUTION_METADATA_ERROR" in cp.stdout,
                                 "output": cp.stdout.strip()})
            # 1. Delete the delivery rule while leaving payload manifest untouched.
            (base/".gitattributes").unlink(); run_v("delete .gitattributes", True)
            # restore baseline for a fresh mutation
            shutil.copyfile(ROOT/".gitattributes", base/".gitattributes")
            # 2. Neutralize the rule, recompute its own hash and the manifest listing
            # for DISTRIBUTION_METADATA only, so payload hashes pass but rule assertion must catch it.
            attr_text = "* text=auto\n"
            (base/".gitattributes").write_text(attr_text, encoding="utf-8", newline="\n")
            new_hash = hashlib.sha256((base/".gitattributes").read_bytes()).hexdigest().upper()
            md = (base/"DISTRIBUTION_METADATA.sha256").read_text(encoding="utf-8").splitlines()
            md = [("# metadata line updated for mutated attr" if x.startswith("#") else (new_hash+"  .gitattributes" if x.endswith("  .gitattributes") else x)) for x in md]
            (base/"DISTRIBUTION_METADATA.sha256").write_text("\n".join(md)+"\n", encoding="utf-8", newline="\n")
            mline = (base/"RELEASE_MANIFEST.sha256").read_text(encoding="utf-8").splitlines()
            new_md_hash = hashlib.sha256((base/"DISTRIBUTION_METADATA.sha256").read_bytes()).hexdigest().upper()
            mline = [(new_md_hash+"  DISTRIBUTION_METADATA.sha256" if x.endswith("  DISTRIBUTION_METADATA.sha256") else x) for x in mline]
            (base/"RELEASE_MANIFEST.sha256").write_text("\n".join(mline)+"\n", encoding="utf-8", newline="\n")
            run_v("replace '* -text' by '* text=auto' and re-pin hash (payload passes, rule guard must fail)", True)
            # Restore original for a plain byte-tamper test without updating pins.
            shutil.copyfile(ROOT/".gitattributes", base/".gitattributes")
            with open(base/".gitattributes", "ab") as f: f.write(b"# tamper\n")
            run_v("append byte to .gitattributes without updating hash pin", True)
        result["negative_controls"] = controls
        result["negative_controls_status"] = "PASS" if all(x["observed_fail_as_expected"] for x in controls) else "FAIL"
        if result["negative_controls_status"] != "PASS": result["status"] = "FAIL"
    print(json.dumps(result, indent=2))
    if a.report: Path(a.report).write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
