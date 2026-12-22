#!/usr/bin/env python3
"""OAC-M2-PHASE2C - schedule ROM split for single-port physical ROMs.

The frozen schedule JSON is unchanged; only its physical packing changes:
  before: one flat 6160-entry ROM read at 5 addresses per cycle (5 ports)
  after:  five 1232-entry ROMs, one read each per cycle (1 port each)

Outputs (in src/sim/):
  sched_kk_0.hex .. sched_kk_4.hex   1232 x 4 hex digits, {valid, i[11:0]}
  sched_stage.hex                    1232 x 1 hex digit (stage)
"""
import hashlib
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.dirname(os.path.dirname(HERE))
PHASE0 = os.path.join(BUILD, "phase0")
SCHED_SHA = "6e2102ac9f13f1edfcfdb26c07d6c95073ab3d38d940ee1276bfcb4773c80c13"


def main():
    p = os.path.join(PHASE0, "gate3_joint_schedule_dit.json")
    assert hashlib.sha256(open(p, "rb").read()).hexdigest() == SCHED_SHA
    doc = json.load(open(p, encoding="ascii"))

    slots = [[] for _ in range(5)]
    stages = []
    for st in doc["stages"]:
        for c in st["schedule"]:
            stages.append("%x" % st["stage"])
            bfs = c["butterflies"]
            for k in range(5):
                slots[k].append("%04x" % ((0x1000 | (bfs[k]["i"] & 0xFFF))
                                          if k < len(bfs) else 0))
    assert len(stages) == 1232
    for k in range(5):
        assert len(slots[k]) == 1232
        open(os.path.join(HERE, "sched_kk_%d.hex" % k), "w", encoding="ascii",
             newline="\n").write("\n".join(slots[k]) + "\n")
    open(os.path.join(HERE, "sched_stage.hex"), "w", encoding="ascii",
         newline="\n").write("\n".join(stages) + "\n")
    print("cycles", len(stages), "slot roms 5 x 1232")


if __name__ == "__main__":
    main()
