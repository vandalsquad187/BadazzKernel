# gold_cap A/B — Cap 1708800 vs 0 — 2026-12-15 bis 2026-12-20

**Build:** 537 `41ff0513` — **kein Flash zwischen den Läufen** (alle Arme auf demselben Kernel).
**Verwandt:** [`soak-build537-2026-12-13.md`](soak-build537-2026-12-13.md) (Freigabe, 18-fps-Hypothese), NFC-Side-Finding dort.

## Fragestellung

`gold_cap_gaming` A/B: **0** (volle Taktrate bis 2304000) gegen **1708800** (Cap). Turbo (`turbo_stop_daemons`) aus außer Arm B. Protokoll: read-only Logger (5 s), timestats, SF-Layer, 25 min (Cap-Protokoll) bzw. 30 min (B/C).

## Tabelle (Fenster 0–25 min, sofern nicht anders vermerkt)

Flaps = **Wechsel des Governor-Zustands** (`state`) zwischen aufeinanderfolgenden 5-s-Ticks — **nicht** Policy-Max-/`pol_max`-Wechsel. Bei `cap=0` treten zusätzlich pol_max-Sprünge auf (14 Werte, bis 2304000) — separat als pol_flapping, nicht in der Flaps-Spalte.
Δbt = bt_peak − Start-bt.

| Arm | n | Dauer | Start-bt | % | RAM | gaming | l2 | l3 | bt_peak | Δbt | pol_med | flaps | th_Δ | sp_Δ | fps@25 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A2 cap=1708800 | 1 | 25 min | 27,0 °C ¹ | 89 | unbek. | 186 | 87 | 6 | 37,3 | +10,3 | 1708800 | 18 | 10 | 0 | 57,5 |
| A3 cap=1708800 | 1 | 25 min | 26,0 °C | 84 | unbek. | 166 | 80 | 32 | 38,3 | +12,3 | 1708800 | 22 | 14 | 0 | 56,1 |
| D2 cap=1708800 | 1 | 25 min | 20,1 °C ¹ | 100 | clean | 217 | 57 | 5 | 36,1 | +16,1 | 1708800 | 12 | 9 | 0 | 54,9 |
| B turbo+cap | 1 | 30 min (25-Fenster) | 24,0 °C | 100 | unbek. | 93 | 64 | 122 | 40,9 | +16,9 | 1651200 | 22 | 15 | 0 | 53,1 (30 min: 53,2) |
| C cap=0 | 1 | 30 min (25-Fenster) | 25,0 °C | 84 | unbek. | 134 | 107 | 37 | 38,7 | +13,7 | 1708800 ² | **52** | 34 | **7** | 55,0 (30 min: 54,2) |
| D cap (verworfen) | — | 25 min | 30,0 °C | 99 | **dirty** | nicht in n=3 (RAM-Kontamination, Recent-Apps nicht geleert) | | | | | | | | | 48,1 |

¹ **Außerhalb Startkorridor 22–26 °C** (A2 27,0 zu warm, D2 20,1 zu kalt) — nur A3 (26,0) liegt innerhalb.
² C: pol_med im 25-min-Fenster 1708800; **volle Session** pol_max bis 2304000, 14 verschiedene Werte (pol_flapping).

**Ticks-Fußnote:** 25 min × 5 s Nennwert = 300; Fenster zeigen 278–279. **Gemessen:** Tick-Abstand Median **5,0 s**, Mittelwert **5,38–5,41 s**, Maximum **6 s**, keine Lücke > 6 s, ~40 % der Abstände 6 s (z. B. 109/278 bei A2). 278 × ~5,4 s ≈ Spanne 1495–1499 s. **Vermutung** (nicht separat gemessen): Tick-Arbeit (u. a. timestats-Dump) addiert sich zur Sleep-Zeit. Kein Anhalt für Datenverlust.

## Urteil

**Kein belastbarer fps-Unterschied** zwischen `cap=1708800` und `cap=0` (n=3 gegen n=1; Streuung innerhalb des Cap-Arms 54,9–57,5 fps = 2,6 fps ≥ Differenz zwischen den Armen; C 55,0 @25 min liegt mitten in der Cap-Spanne). Bei dieser Streuung ist ein fps-Effekt mit 2–3 Runden nicht nachweisbar.

**Der Cap bleibt bei 1708800** — als **vorsichtige Entscheidung**, nicht als bewiesene fps-Verbesserung:
- **State-Flaps:** Cap-Läufe 12–22, C **52** (gleiche Zähldefinition, s. o.)
- **pol_max-Headroom:** Cap stabil auf 1708800; C ohne Cap mit Sprüngen bis 2304000
- **Spike-Drops:** C zeigt 7 Spike-Drops, Cap-Läufe 0. **Ursache offen** (Sensorfilter-Ereignisse **oder** Takt-Headroom bis 2,3 GHz). Ein Gold-Cap verursacht keine Sensorspitzen; mit n=1 gegen n=3 gibt es **keinen Beleg**, dass der Cap sie verhindert.
- **Wärme:** über Δbt kein Unterschied nachweisbar (s. u.)

## Δbt und Starttemperatur

Δbt fällt mit steigendem Start-bt — **grob, n=4, Tendenz** (nicht linear; Paar-Steigungen −2,0 / −1,4 / −0,5 °C je +1 °C Start). Vergleich nur innerhalb eines engen Startkorridors oder startwert-bereinigt.

Sortiert nach Start-bt: 20,1 → +16,1 · 24,0 (B, Turbo) → +16,9 · 25,0 (C) → +13,7 · 26,0 → +12,3 · 27,0 → +10,3.

**Im Rahmen dieser Abhängigkeit zeigt C (25,0 °C, +13,7) keinen Unterschied zu den Cap-Läufen — keine Wärmedifferenz nachweisbar.** Reiner `bt_peak`-Vergleich ohne Startwert ist nicht tragfähig (D2 kältester Start, dennoch großer Anstieg — erwarteter Effekt, keine Lauf-Eigenschaft).

## Verworfene Runde D

Lauf D (2026-12-19, 25 min, `gold_cap=1708800`): **Recent-Apps nicht geleert** (RAM dirty), Start-bt 30,0 °C (nach Vorlauf). fps 48,1, >33 ms 4,78 %, missed 2089 — **RAM-Kontamination**, nicht in die Statistik (n=3 zählt nur A2, A3, D2). Artefakte: `/data/adb/gov-session-d1/`. Wiederholung D2 (clean, 2026-12-20) ersetzte den Lauf.

## B und C — Einordnung

- **B (Turbo an):** Hitze-verfälscht (bt_peak 40,9 °C, Alert 39,5 °C, 122 l3-Ticks im 25-Fenster). Aussage über **Turbo bei Dauerlast**, nicht über den Cap.
- **C (cap=0):** Flapping (52 State-Wechsel) + spike_drops=7. Passt eher zu Sensor-/Flapping-Hypothese als zu „Takt schadet“. Volle Taktrate als Frame-Pacing-Schaden ist **Hypothese, nicht Befund** (Scheduler-/Governor-Anteil ungeklärt).

## ZRAM — bewusst nicht geändert

Defconfig `ZRAM_DEF_COMP="lz4"`, `CRYPTO_ZSTD=y` gebaut. Runtime: `lz4 [zstd]` — **zstd aktiv**. Ursache: Vendor-ROM-Init

```
/vendor/etc/init/hw/init.target.rc
    write /sys/block/zram0/comp_algorithm zstd
```

(kein Magisk-Modul, kein k6a-ctl; Kernel-Default wird nur beim ersten Device-Create gelesen). **Bewusst nicht geändert:** ohne messbaren Speicherdruck (PSI avg10 ≈ 2,7 %) lohnt der Kampf gegen den Vendor-Trigger nicht; lz4-„weniger Micro-Stutter“ unbelegt. Umstellung nur als eigener A/B mit `swapoff`/`zram reset` außerhalb jeder Messreihe.

## Offene Punkte / Nächstes

1. **CD-Schwelle** (ein Parameter pro Reihe): `cd_thresholds` `72 80 87 66` → `70 78 85 64` (Satz-Verschiebung, Abstände erhalten). Hauptkriterium **Δbt**, Mechanismus-Kontrolle **l2-Ticks müssen steigen**; Kein-Effekt-Regel: Effekt nur wenn alle drei Shift-Δbt-Werte außerhalb des Baseline-Bereichs (min…max), sonst „kein Effekt nachweisbar“ = gültig. Frische Baseline 3+3 am selben Tag, Wechsel B S S B S B, Startkorridor **24,0–25,5 °C** (Doppel-Messung ~30 s), fps-Schutzgrenze aus frischer Baseline. 1. Shift-Lauf nur Sicherheitstest. Ein Tag Zeit.
2. **Turbo-Mehrfachrunden** danach: Abbruch ab 40 °C Akku, Abkühlpause bis gleiche Startbt, max 2 Runden/Sitzung.
3. **NFC** (aus soak-537): `com.android.nfc` Crash-Loop ~91 s — separat beobachten, kein Kernel-Eingriff.

## Artefakte

| Session | Pfad |
|---|---|
| A2 | `/data/adb/gov-session-a2/` |
| A3 | `/data/adb/gov-session-a3/` |
| B | `/data/adb/gov-session-b/` |
| C | `/data/adb/gov-session-c/` |
| D (verworfen) | `/data/adb/gov-session-d1/` |
| D2 | `/data/adb/gov-session-d2/` |
