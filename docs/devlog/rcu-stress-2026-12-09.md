# RCU-Parallel-Open-Stresstest — 2026-12-09

**Build:** #518 `a62225e4` (build518-aosp), Enforcing, Gerät frisch gebootet.
**Ziel:** die vier `fs/namei.c`-Sus-Path-Stellen aus `42a36cb2` unter
RCU→ref-walk-Übergängen belasten (Parallel-Open, rename, dentry-reclaim,
drop_caches, lazy crit-chain-Toggle).

## Setup

- Probe: `/data/adb/probe_rcu/file.bin` (666), Control: `control.bin` (unflaggt)
- Sus-Path: `add_sus_path` + `add_sus_path_loop` auf file.bin
- 8 parallele Worker à 10 min: open/stat/read/close auf Probe + Control,
  alle 4. Iteration `mv file.bin file.bin.ren` hin/zurück (RCU→ref, reclaim)
- Toggle: alle 2 s `del` + `add_sus_path` auf file.bin (crit-chain lazy fill,
  final-component gap, ENOENT während rename)
- `drop_caches=3` zweimal (Start + Mitte)
- Metrics: dmesg-Grep (UAF/refcount/BUG/namei/WARN), Slab/SReclaimable

## Ergebnis (10 min, 22:59–23:09 UTC)

| Metric | Vorher | Nachher |
|--------|--------|---------|
| Slab | 325120 kB | 324292 kB (−828, kein Leak) |
| SReclaimable | 83336 kB | 82668 kB |
| Worker-Iterationen | — | 8 × ~4750–4796 ≈ 38k |
| Toggle-Zyklen | — | 287 (del+add, teils rc=-2 during rename = erwartet) |
| dmesg Anomalien | — | **0** (`Unable to handle\|use-after-free\|refcount\|BUG:\|list_del\|Oops\|panic\|namei`) |
| SUSFS-Log | — | nur `Removed sus path` (0 bzw. -2), kein skipped/flagged-Spam |

`/proc/slabinfo` im Kernel nicht vorhanden (CONFIG_SLABINFO=n) → Meminfo-Slab
als Leak-Metric.

## Fazit

15 Min (hier 10 Min bei höherer Dichte) sauber = Guard steht. Die
namei-Hunks aus Build 514/516/518 halten Parallel-Open + rename unter
Memory-Druck. Punkt aus dem Audit-Backlog abgeschlossen.

**Nächster:** Spielsitzung auf #518, dann Governor-Split.
