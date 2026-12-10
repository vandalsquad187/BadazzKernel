# CoD-Messsession — 2026-12-10 (Build 518 `a62225e4`)

Erste systematische Governor-Kurve seit dem Factory-Reset (davor ~100 Runden
Messdaten vernichtet). Read-only Logger `tools/gov-logger.sh` →
`/data/adb/gov-logger.csv`, 150 Samples × 10 s, setsid-unabhängig
(überlebt Termux-Close — Probelauf bestanden).

## Setup

- Gerät abgekühlt (Lüfter, ~2 min), Akku **abgesteckt**, Helligkeit fest
- Start 10:12:37 lokal / 09:12:34Z, Ende 10:38:30 / 09:38:30Z (25 min, 150 ticks)
- Baseline: Akku 31,3 °C, 78 %; Gov 43 °C, thr=0, Gold 45–47 °C
- Ablauf: **CoD-Update zuerst**, dann **2 schnelle Runden**; Nutzer-Report
  FPS ~60 → ~40 gegen Ende, „Ruckler zum Schluss"
- CSV + Footer: `/data/adb/gov-logger.{csv,footer.txt}` (Kopie in
  `usr/tmp/opencode/`); Analyse-Skript `usr/tmp/opencode/analyze-gov.py`

## Kurve (Zustandswechsel)

| Zeit (lokal) | Zustand | t | thr | bt | gold_cap |
|---|---|---|---|---|---|
| 10:12–10:25 | gaming | 28→70 °C | 0 | 22–28 °C | 0 |
| 10:27:13 | →cd_l2 | 72 | 1 | 29 | 2,17 GHz |
| 10:27:23 | →gaming | 66 | 1 | 29 | 0 |
| 10:28:45 | →cd_l2 | 76 | 2 | 31 | 1,63 GHz |
| 10:29:16 | →gaming | 67 | 2 | 31 | 1,94 GHz |
| 10:29:26 | →cd_l2 | 67 | 3 | 31 | 1,71 GHz |
| 10:29:36 | →gaming | 62 | 3 | 31 | 0 |
| 10:30:17 | →cd_l2 | 77 | 5 | 32 | 1,94 GHz |
| 10:30:28 | →gaming | 66 | 5 | 32 | 0 |
| 10:31:19 | →cd_l2 | 76 | 6 | 33 | 1,63 GHz |
| 10:36:27 | →cd_l3 | 78 | 7 | 37 | 1,56 GHz |
| 10:37:08 | →cd_l2 | 73 | 7 | 37 | 1,69 GHz |
| 10:37:49 | →cd_l3 | 78 | 8 | 37 | 1,56 GHz |

**Dwell:** gaming 1020 s · cd_l2 400 s · cd_l3 80 s  
**Wechsel:** 11 (8× g↔l2, 3× l2↔l3) · thr 0→8 · spike_drops=0  
**Ranges:** CPU 28–80 °C · Akku 22–38 °C · uA −0,14…−1,75 A · 78→64 %

## Einordnung der drei Hypothesen

1. **Akku als Hitzequelle:** Akku steigt linear 22→38 °C über die ganze
   Session (auch während CPU-Throttle), nie gelatcht (Guard 45 °C).
   State-Wechsel hängen an der CPU-Zone (72 °C), **nicht** am Akku.
   Akku = langsamer Speicher, nicht Auslöser der Flaps.
2. **Fester Cap vs. Leiter:** In cd_l2 Cap 1,55–2,17 GHz (Leiter aktiv).
   Ruckler-Endphase = l2↔l3 mit Cap-Ping-Pong 1555↔1690 MHz. A/B
   (fixed ~1,9 GHz / `cd_ladder=0`) methodisch vorbereitet, noch nicht
   gefahren.
3. **Oszillation — bestätigt, zweiteilig:**
   - 10:27–10:31: 4× g↔l2 in 4 min (Entry 3 s / Exit 2 s — schneller
     als der Cooler träge ist)
   - 10:36–10:38: l2↔l3 Flattern → korreliert mit Nutzer-Ruckler
   - **Nebenfund:** Nutzer FPS 60→40 — Ruckler ist **nur teilweise**
     Governor; Frame-Rate-Drop (Update/Last) als Mitursache. Ohne
     Frame-Zähler (SurfaceFlinger-Latenz lieferte nur Refresh-Period)
     nicht entkoppelt.

## Offen / nächste Läufe

- [ ] Testrunde 2 (gleiche Bedingungen) — Reproduzierbarkeit der
      g↔l2-Oszillation
- [ ] Vergleichsrunde **mit Lüfter** — kühlerer Einstieg, verschiebt
      sich der First-Throttle?
- [ ] Optional Sysfs-A/B: `hysteresis` breiter / `cd_ladder=0` /
      fixed Cap — kein Flash
- [ ] 24–48 h Normalbetrieb auf #518 (SUSFS-Attribution) läuft
- [ ] Danach Schritt 1 PR `k6a_gov_core.h` (Host-Test 167/0,
      objdump-`--no-show-raw-insn`-Diff, kein Logik-Diff)

## Logger-Betrieb (Referenz)

```
su -c 'setsid nohup sh /data/adb/gov-logger.sh >/dev/null 2>&1 &'
# 25 min fest, Footer selbst, PID /data/adb/gov-logger.pid
# nur lesen; Zonen über type (Gold cpu-1-0..3-usr, Silver cpu-0-0-usr)
```

Probelauf Pflicht: Termux schließen, 60 s, wieder öffnen, PID+CSV prüfen.
