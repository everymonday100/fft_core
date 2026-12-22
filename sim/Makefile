# Portable C_IO2 fft_shell simulation/Makefile. Run from the sim/ directory.
PYTHON ?= python3

.PHONY: check gates regen negative full verify elab-example integration-check p0-check syn-smoke clean

check: verify p0-check elab-example gates regen

verify:
	$(PYTHON) verify_manifest.py

gates:
	$(PYTHON) run.py all

regen:
	$(PYTHON) check_regeneration.py

negative:
	$(PYTHON) negative_controls.py

elab-example:
	$(PYTHON) check_r4.py elab-example

integration-check:
	$(PYTHON) check_r4.py all

p0-check:
	$(PYTHON) check_p0.py --negative-control

# Optional Gowin GW5A synthesis smoke is a tool/licence-dependent private
# check; its evidence is in the release R4 report, never a P&R acceptance.
syn-smoke:
	$(PYTHON) check_r4.py syn-smoke

full: gates regen negative

clean:
	$(PYTHON) -c "import shutil,pathlib; [shutil.rmtree(p,ignore_errors=True) for p in [pathlib.Path('runs'),pathlib.Path('_negative_runs')]]"
