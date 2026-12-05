# SUSFS-Repro: `add_sus_path /data` (Soft-Hang) — 2026-12-05

Kontrollrepro des dokumentierten Crash-Note-Falls unter ausdrücklichem
User-OK. Gerät: **Build 487** (`git_hash 7c554c9c`), susfs **v2.4.0**
(NON-GKI), `enabled_features` = 10. Rohdaten bleiben lokal
(`/data/adb/evidence-repro`, `device-evidence-build487/`, beide
gitignored); hier nur Zähler, Signaturen und die Ursachenkette.

## Protokoll

Runtime-CLI only (`susfs add_sus_path /data` per su), kein
Schreibzugriff auf `custom_sus_path*.txt` (BRENE-Persistenz-Listen
blieben über den gesamten Verlauf bei 0 Bytes). Root-eigenes
Orchestrator-Script (überlebt App-Tode): Baseline (dmesg, logcat
`-b crash -b system`, features, ps) → Aufzeichnung nach
`/data/adb/evidence-repro` → Trigger → Zeitreihen-Captures
t+0/15/45 s → Beobachtung. Rückweg: manueller Reboot (susfs v2.4.0
hat keinen Del-Befehl).

## Zeitachse (T+ ab Trigger)

| T+ | Ereignis |
|---|---|
| 0 s | `add_sus_path /data`, RC=0 |
| ~8 s | Benutzer-App (UID ≥10000) verliert `/data`-Sicht: Dateioperation schlägt mit ENOENT fehl |
| +9 s | `system_server`: `FATAL EXCEPTION IN SYSTEM PROCESS: NetworkStats` + `DropBoxManagerService: Can't write: system_server_crash` (Ziel unter `/data/system`) |
| +10 s | `DeadSystemException: The system died`, Hardware-Callbacks tot |
| +11 s | Haupt-Zygote SIGABRT (`app_process64`/`app_process32`) |
| +16 s→ | Zygote-Neustart-Loop alle 5 s; Absturz via `__android_log_assert` in `app_process main` |
| +46 s | dmesg: Zygote-Zeilen 0 → 31 (`init` startet `zygote_secondary` im 5-s-Takt) |
| +51 s | manueller Reboot = dokumentierter Rückweg |

## Zähler und Signaturen

- `system_server`-Fatal: **0** (Baseline) → **1** (nach Trigger)
- `Fatal signal` im Beobachtungsfenster: **18** (9 Zyklen ×
  `app_process32` + `app_process64`), alle nach Trigger
- dmesg `zygote`: **0** (Baseline) → **31** (nach 45 s)
- `enabled_features`: 10/10 vor = während = nach
- BRENE `custom_sus_path*.txt`: 0 Bytes vor = während = nach
  (nichts persistiert)
- Nach Reboot: `CMD_SUSFS`-Signaturen frischer dmesg = **0**, Flag weg,
  features weiter 10/10
- Baseline-Rauschen (nicht Teil des Repros): wiederkehrender
  NFC-Dienst-Crash (~91 s-Takt, 44× im Puffer vor Trigger)
- Kein Panic in ramoops

## Mechanismus (aus Code)

Quelle: `fs/susfs/susfs_path.c` (Kernel-Code unverändert seit vor den
PRs):

- `susfs_is_inode_sus_path` (**Zeilen 520–524**) liefert `ENOENT` für
  **jeden** Prozess, der nicht in der KSU-Domain ist und dessen UID
  nicht in der Allow-Liste steht — also nicht nur Apps ab UID 10000
  (wie die alte Crash-Note vermutete), sondern auch `system_server`,
  `init` und `vold`. Crash-Note in `current-state.md` korrigiert.
- Kette: `/data`-Versteck → `system_server` kann nicht unter
  `/data/system` schreiben (DropBox) → System tot → Zygote-assert-Loop
  → Soft-Hang ohne Panic; der Reboot löscht den Laufzeit-Flag.
- `susfs_add_sus_path_loop` speichert den Pfad nur als String
  (**Zeile 64**) und löst ihn erst in `susfs_run_sus_path_loop` auf —
  der Guard wurde an Add- **und** Run-Zeitpunkt implementiert (siehe
  unten; der Run-Weg ist in diesem Build allerdings unerreichbar).

## Konsequenzen

- Zweiter Hang-Test (`/data/data`) entfällt: Der Guard arbeitet über
  den ganzen Teilbaum, den ein Eintrag verdeckt.
- Guard (`0c77803767f3`, Build 509): aufgelöste Pfade
  (`kern_path`, `LOOKUP_FOLLOW`), Mount-Wurzel-Check
  (`path.dentry == path.mnt->mnt_root`), Inode-Liste kritischer
  Teilbäume (`/data/system`, `/data/data`, `/data/app`, `/data/user`,
  `/data/user_de`, `/data/misc`, `/data/dalvik-cache`), Ablehnung mit
  `-EINVAL` + Log-Zeile — an allen drei Wegen (`add_sus_path`,
  `add_sus_path_loop` existierende Ziele, `run_sus_path_loop` Skip).
- Warum Kernel-Guard statt Modul-Check: BRENE wendet
  `custom_sus_path*.txt` beim Boot an — ein einziger `/data`-Eintrag
  dort ließe jeden Boot in den Zygote-Loop laufen; Recovery/ADB wären
  der einzige Rückweg.

## Guard-Status nach Flash Build 509 (2026-12-05)

- **Add-Weg verifiziert**: `/data`, `/data/`, `//data`, `/data/.`,
  `/data/data`, `/data/system`, `/data/misc`, Symlink-Alias,
  `add_sus_path_loop /data` → jeweils RC=234 (=-EINVAL) +
  `SUSFS_LOGE rejected sus path (forbidden target)`; Gegenprobe
  `/data/adb/evidence-repro` und `/data/adb` → RC=0; nicht-existenter
  Pfad → RC=2 (CLI-eigen realpath). Kein Hang (system_server lebt,
  Zygote-Loop 0, su antwortet).
- **Run-Weg nicht verifiziert — in diesem Build unerreichbar**:
  `susfs_run_sus_path_loop` hat weder im Kernel-Baum noch im
  KSU-Pin `507203ee` einen Aufrufer (Definition/Deklaration bzw.
  nur Kommentare; `setuid_hook.c:51` ruft ausschließlich
  `ksu_handle_umount`). Der Run-Guard-Code ist eingebaut, wurde aber
  **weder getestet noch wird er wirksam** — als Defense-in-Depth nur
  gültig, wenn später jemand den Caller ergänzt (dann ggf. mit den
  Hinweisen aus `misc-backlog.md`: Signatur, Performance, Patch-Weg).
- **Loop-Inaktivität** (Backlog, `misc-backlog.md`): BRENE nutzt
  `add_sus_path_loop` aktiv (17 Call-Stellen; u. a.
  `config_hide_custom_recovery=1`,
  `config_paths_hiding__non_standard_sdcard_android=1`), aber
  `add_sus_path_loop` setzt selbst nie `AS_FLAGS_SUS_PATH` und der
  Run-Loop feuert nicht — Einträge werden also weder initial noch neu
  geflaggt und verstecken nichts. Funktionale Lücke im Root-Verstecken,
  kein Sicherheitsproblem.
