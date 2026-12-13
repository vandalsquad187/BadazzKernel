# CoD-Messsession — 2026-12-10 (Build 518 `a62225e4`)

Erste systematische Governor-Kurve seit dem Factory-Reset (davor ~100 Runden
Messdaten vernichtet). Read-only Logger `tools/gov-logger.sh` →
`/data/adb/gov-logger.csv`, 150 Samples × 10 s, setsid-unabhängig
(überlebt Termux-Close — Probelauf bestanden).

## Setup

- Gerät abgekühlt (Lüfter, ~2 min), Akku **abgesteckt**, Helligkeit fest
- Start 10:12:37 lokal / 09:12:34Z, Ende 10:38:30 / 09:38:30Z (25 min, 150 ticks)
- Baseline: Akku **31,3 °C im ersten Tick** (Restwärme, fällt danach
  linear auf Min 22,7 °C — Range im Log 22–38 °C), 78 %; Gov 43 °C,
  thr=0, Gold 45–47 °C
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
**Wechsel:** 12 (9× g↔l2, 3× l2↔l3) · thr 0→8 · spike_drops=0  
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
- [x] Schritt 1 `k6a_gov_core.h` (Build 522): Host-Test 167/0 +
      CI-Build success (aosp+miui); Quelltext-Verschiebe-Beweis via
      Zeilenvergleich, kein objdump-Beleg

## Logger-Betrieb (Referenz)

```
su -c 'setsid nohup sh /data/adb/gov-logger.sh >/dev/null 2>&1 &'
# 25 min fest, Footer selbst, PID /data/adb/gov-logger.pid
# nur lesen; Zonen über type (Gold cpu-1-0..3-usr, Silver cpu-0-0-usr)
```

Probelauf Pflicht: Termux schließen, 60 s, wieder öffnen, PID+CSV prüfen.

## Run 2 (13:53–14:18 lokal / 12:53–13:18Z) — ruckelfrei bei mehr Flaps

gleiche Bedingungen (Akku aus, Helligkeit fest, kein Lüfter), **ohne**
Autofahren/Fliegen — nur Runden mit langsameren Szenenwechseln.

| | Run 1 | Run 2 |
|--|--|--|
| FPS (Nutzer) | 60→40, Ruckler Ende | **stabil 60, min 57, ruckelfrei** |
| Szenen | Update + Auto/Flug | Runden ohne schnelle Wechsel |
| Dwell g/l2/l3 (s) | 1020/400/80 | 750/590/160 |
| Wechsel / thr-Δ | 12 / +8 | 12 / +9 |
| l2↔l3-Flaps | 3 | **6** |
| t max / bt max | 80/38 °C | 80/39 °C |
| spike_drops | 0 | 0 |
| erster thr+ | +15 min | **+9 min** |

Verlauf Run 2: 13:01Z erstes thr+ (t=75); 13:03–13:04 2× g↔l2;
13:08–13:13 **3× l2↔l3** (80↔71 °C); 13:16 3× g↔l2 am Rundenende,
danach gaming (busy 11–20 %, Menü/Ende).

**Einordnung (FPS-Kontext Nutzer):**
- Run 2 hatte **mehr** Governor-Wechsel und war **glatter** als Run 1 →
  sichtbarer Ruckler korreliert mit **FPS-Drop** (Szenenwechsel/Last),
  **nicht** mit thr/Flap an sich.
- Hypothese 3 („Oszillation = Ruckler") **abgeschwächt**: Flaps sind
  reproduzierbar messbar, aber ohne FPS-Einbruch unsichtbar.
- Hypothese 2 (fester Cap) nur noch unter „gleiche schwere Szenen"
  sinnvoll vergleichbar — nicht über gleiche Dauer.
- Hypothese 1 (Akku): 26→39 °C linear, nie gelatcht — unverändert
  träges Signal.

**Konsequenz für weitere Läufe:** Szenen-Mischung angleichen
(Auto/Flug vs. nur Runden), nicht nur Dauer. Run 3 (Lüfter) offen.

CSV: `/data/adb/gov-run2-20261210T131955Z.csv` + footer, Kopie
`usr/tmp/opencode/gov-run2.csv`.

## Run 3 (2026-12-12, ohne Lüfter, direkt hinter Run 2-Session, Auto/Flug)

**Korrektur:** Keine Runde lief **mit** Lüfter. Lüfter nur zum
**Vorkühlen vor Run 2** (10.12.). Run 3 ohne aktiven Lüfter, Start
durch Ruhezeit kühler (Akku 26 °C, thr=0, Gov 42 °C). Logger
07:52:21–08:17:56 lokal / 06:52–07:17Z, 150 ticks.

| | Run 1 | Run 2 (vorgekühlt) | Run 3 (ohne Lüfter) |
|--|--|--|--|
| FPS (Nutzer) | 60→40 Ruckler | 60→57 glatt | **60→21→40 Ruckler** |
| Szenen | Auto/Flug | nur Runden | **Auto/Flug** |
| Dwell g/l2/l3 | 1020/400/80 | 750/590/160 | **1320/180/0** |
| thr-Δ | +8 | +9 | +8 |
| t max / bt max | 80/38 | 80/39 | 78/**36** |
| erster thr+ | +15 min | +9 min | +18 min |
| erster l3 | ja | ja | **nie** |
| Osc g↔l2 / l2↔l3 | 9/3 | 6/6 | **11/0** |
| spike_drops | 0 | 0 | 0 |

Verlauf Run 3: Kaltphase bis ~07:09 (CPU 29–66 °C, thr=0, Akku 21–31 °C);
07:10–07:17 **10× g↔l2** (kein l3), busy meist 60–80 %, Dips bei
Szenenwechsel (07:11:06 busy=10 %, 07:16:34 =36 %).

**Einordnung — Szenen schlagen alles andere:**
- Run 3 ohne Lüfter, aber kühlerer Start → **kein l3**, bt max 36 °C —
  trotzdem **schwerster FPS-Einbruch** (60→21→40) bei Auto/Flug.
- Run 2 vorgekühlt, nur Runden, **mehr** Flaps, wärmer → **glatt**.
- **Ruckler korreliert mit Szenenlast (Auto/Flug/Wechsel), nicht mit
  thr-Level, l3 oder Lüfter.**
- Hypothese 3 (Oszillation=sichtbarer Ruckler): **nicht belegt** (3
  Läufe, wechselnde Szenen, kein Frame-Zähler — nicht „verworfen").
  Flaps korrelieren mit Last; sichtbar wird der Drop erst, wenn die
  Szene selbst FPS einstürzt (Loading/Wechsel).
- Hypothese 2 (fester Cap): nur noch bei gleichen schweren Szenen
  prüfbar; Cap fixiert nicht das Loading-FPS.
- Hypothese 1 (Akku): träges Signal (26→36 °C linear), nie Auslöser.

**GPU (aus CSV, gpu_kHz/gpu_busy_pct):** In Throttle-States busy
36–99 % (mean ~70 %), kein GPU-Cap-Engpass sichtbar; die Dips liegen
in **gaming** (busy 0–16 % = Szene wechselt/rending pausiert) bzw.
07:11:06 busy=10 % direkt am g↔l2-Übergang — GPU folgt der Szene,
nicht dem Governor. GAMING-Profile gpu_caps (0,35–0,80 GHz belegt)
decken die Last; kein Hinweis auf GPU-seitigen Ruckler.

**Offen:** Frame-Zähler pro Szene — `dumpsys SurfaceFlinger --list`
(Layername holen) dann `--latency "<Layer>"`; alternativ
`--timestats -enable` / `-dump` (Android 11+). Ohne Layername liefert
`--latency` nur die Refresh-Period. Governor-A/B nur bei gleichen
Auto/Flug-Szenen.

CSV: `/data/adb/gov-run3-*.csv` + footer; Kopie
`usr/tmp/opencode/gov-run3.csv`.
