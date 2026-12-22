#!/usr/bin/env python3
"""P4 - precompute the twiddle stream from the frozen schedule (owner question §4).

Claim under test: the twiddle data presented at engine cycle t is a function of
the schedule address only (the schedule ROM is frozen, the twiddle tables are
frozen, the FFT is fixed), so u_tw's 62-level priority chain can be replaced by
a wide ROM indexed by the schedule address.

Engine timeline being reproduced (fft_engine_prod.v + fft_twiddle.v):
  cycle c   : slot_ad = c+1  -> schedule ROM registers -> sl*/stg valid at c+1
  cycle c+1 : requests formed combinationally from sl*/stg
              twiddle bank registers -> w0/w1 at c+2 ; sel_q sampled at c+1
  cycle c+2 : tw_data = sel ? w1[bank] : w0[bank]
So tw_data(t) = f(schedule index t-1) and the precomputed ROM must present, at
cycle t, entry (t-1).  With ad = slot_ad(c) = c+1 and a 2-stage read
(mem register + output register) the ROM output appears at c+2 = f(index c+1).
Table index = schedule address (1..1231), entry 0 mirrors the IDLE case.

Writes:
  tw_pre.hex     2048 entries x 512 bit  {15 valid, 15 x 32-bit word}
  twiddle_pre_stats.json
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.abspath(os.path.join(HERE, "..", "..", "src", "sim"))


def hexlines(name):
    with open(os.path.join(SIM, name), encoding="ascii") as f:
        return [int(x, 16) for x in f if x.strip()]


def twb(sg, kn):
    tab = {
        0: (0, 1, 2), 1: (3, 4, 5), 2: (6, 7, 8), 3: (9, 13, 17),
        4: (21, 37, 53), 5: (69, 133, 197),
    }
    return tab.get(sg, (0, 0, 0))[kn - 1]


def main():
    sl = [hexlines("sched_kk_%d.hex" % k) for k in range(5)]
    stg = hexlines("sched_stage.hex")
    re = [hexlines("tw_b_re_b%02d.hex" % b) for b in range(16)]
    im = [hexlines("tw_b_im_b%02d.hex" % b) for b in range(16)]

    n = len(sl[0])
    entries = []
    used_words = set()
    for a in range(n):
        stage = stg[a] & 0xF
        s = 1 << (2 * stage)
        e = [0] * 15
        bank = [0] * 15
        off = [0] * 15
        val = [0] * 15
        for kk in range(5):
            ii = sl[kk][a] & 0xFFF
            vv = (sl[kk][a] >> 12) & 1
            jj = ii & (s - 1)
            for k3 in (1, 2, 3):
                r = 3 * kk + k3 - 1
                bse = twb(stage, k3)
                bank[r] = (jj & 0xF) + (k3 - 1) * 5 & 15
                off[r] = bse + (jj >> 4)
                if k3 == 1:
                    ee = jj
                elif k3 == 2:
                    ee = jj << 1
                else:
                    ee = jj + (jj << 1)
                e[r] = (ee << (10 - 2 * stage)) & 0xFFF
                val[r] = 1 if (vv and jj != 0) else 0
        # u_tw per-bank state (frozen serial semantics)
        e0 = [None] * 16
        o0 = [0] * 16
        o1 = [0] * 16
        h1 = [0] * 16
        for r in range(15):
            if not val[r]:
                continue
            b = bank[r]
            if e0[b] is None:
                e0[b] = e[r]
                o0[b] = off[r]
            elif not h1[b] and e[r] != e0[b]:
                h1[b] = 1
                o1[b] = off[r]
        words = []
        for r in range(15):
            sel = 0 if e0[bank[r]] is None else (1 if e[r] != e0[bank[r]] else 0)
            o = o1[bank[r]] if sel else o0[bank[r]]
            if not val[r]:
                w = 0
            else:
                w = (im[bank[r]][o] << 16) | re[bank[r]][o]
                used_words.add((bank[r], o))
            words.append(w)
        entry = 0
        for r in range(15):
            entry |= (val[r] & 1) << (480 + r)
            entry |= (words[r] & 0xFFFFFFFF) << (32 * r)
        entries.append(entry)

    # pad to 2048 with the entry-0 behaviour (IDLE reads address 0)
    pad = entries[0]
    entries += [pad] * (2048 - len(entries))

    out = os.path.join(HERE, "tw_pre.hex")
    with open(out, "w", encoding="ascii", newline="\n") as f:
        for v in entries:
            f.write("%0128x\n" % v)
    stats = {
        "entries": 1232,
        "real_entries": n,
        "bits_per_entry": 495,
        "total_kbit": round(1232 * 512 / 1024.0, 1),
        "distinct_words_used": len(used_words),
        "sha256_hex": None,
    }
    import hashlib
    stats["sha256_hex"] = hashlib.sha256(open(out, "rb").read()).hexdigest().upper()
    json.dump(stats, open(os.path.join(HERE, "twiddle_pre_stats.json"), "w"), indent=1)
    print(json.dumps(stats, indent=1))


if __name__ == "__main__":
    main()
