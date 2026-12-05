# Current State (Stand 2026-11-24)

> Archiv-Snapshot: 2026-12-03 aus `AGENTS.md` ausgelagert (dort stand dieser
> Abschnitt als `## Current State`). Nicht mehr gepflegt — die Bullets beschreiben
> den Geräte-/Rundenstand vom 2026-11-24. Maßgeblich für den aktuellen Stand:
> `AGENTS.md`, `README.md`, `THIRD_PARTY.md`.

- **Gerät: Build 486 = Stand** (486 = `96b6b840e`, Submodul `507203ee` auf
  `dev-upstream-merge`; CI Run `45446364994` grün, Flash `flash486.sh` rc=0
  „flash done", Backups `boot-build485.img`/`dtbo-build485.img`):
  **Doppel-Dispatch-Fix** — `hook_aarch64_reboot`/`hook_armeabi_reboot`
  riefen `ksu_handle_sys_reboot()` und danach Original-`sys_reboot()`;
  `kernel/reboot.c` rief den Handler im Originalpfad ein **zweites** Mal →
  jeder Supercall lief doppelt (Root-Cause aller SUSFS-Symptome ab 485:
  Feature-Liste 20 statt 10, open_redirect -EEXIST, sus_path -ENOENT →
  Shell-Break). Fix: alle 4 Hooks short-circuiten auf
  `magic1 == KSU_INSTALL_MAGIC1`; Defense-in-Depth
  `enabled_features[0]='\0'` nach `copy_from_user`. **Evidence live486**:
  `Build486: susfs core …` @t=1.18 s + `git_hash=96b6b840`,
  `enabled_features` = **10 Zeilen**, `CMD_SUSFS_*` je **1×** LOGI
  (keine Duplikate), priority SET/DEL rc=0 + LOGI, **Cross A/B ESRCH(3)
  symmetrisch** (10339↔10251), Root-Bypass OK, open_redirect add `err=0` /
  dup `err=-17` (Korrekt — Eintrag lebt, CLI hat kein del),
  `add_sus_path_loop`+`susfs_del path` rc=0, Shell stabil. TRY_UMOUNT
  bewusst nicht in der Liste (toter Config). **Crash-Note**: `add_sus_path
  /data` im Test löste Soft-Hang aus (`zygote_secondary exited 4×`, kein
  Panic in ramoops) — Flag trifft alle Prozesse außerhalb
  KSU-Domain/Allow-Liste (`susfs_path.c` 520–524: u. a. system_server,
  init, vold — Korr. 2026-12-05, vorher nur uid≥10000 vermutet); danach
  manueller Reboot, Flag weg, alles stabil. **Nicht** ohne Anlass mit
  `/data` als sus_path testen; kontrollierter Repro 2026-12-05 unter
  User-OK, Auswertung `susfs-repro-2026-12-05.md`. BRENE-Repo `rrr333nnn333/BRENE` nur Userspace-CLI (kein
  Kernel-Code). Vorgänger: **Build485 = SCHED_DEBUG** (`5e03e93bd`, CI
  `45332213550`); **484 = del-CMDs** (`5b5953cea`, Helper `susfs_del`);
  482/483 Details devlog `susfs-priority-audit.md`.
  Teststand: priority Filter `com.google.android.gms`+`com.termux`
  (nach Test DEL gesetzt), `enable_log 1`, ConkyDroid deinstalliert;
  BRENE `config_paths_hiding__data_local_tmp=1` versteckt neue Einträge
  unter `/data/local/tmp` (Pfad-Tests unter `/data/adb/`).
  Freeze-Welle #10–#12 weiterhin offen (Sniffer-×3 v7.1 als Alarm).
- **Gerät (485er-Stand, historisch)**: Build 485 = `5e03e93bd`,
  `CONFIG_SCHED_DEBUG=y`; CI Run `45332213550` grün, Flash rc=0,
  Backups `boot-build484.img`:
  Fair-Sched-Sysctls freilegen — `sched_latency_ns/min_granularity_ns/
  wakeup_granularity_ns/migration_cost_ns/nr_migrate` lagen unter
  `#ifdef CONFIG_SCHED_DEBUG`, das seit Hardening `35023093f` in
  sweet_defconfig aus war; `sched_proc_update_handler` (normalized_*
  + `sched_nr_latency`) ebenfalls. **Evidence live485**:
  `Build485: susfs core …` @t=1.18 s + `git_hash=5e03e93b`, alle 8
  Sysctls vorhanden, post_boot-Werte sticken (6ms/1ms/0.5ms/0.25ms/64),
  `/proc/sched_debug` da, sched 65/85 + watermark 35 + dirty_ratio 30
  + min_free 32768 live. VM-Nachzüge dirty_expire 1500/writeback 150
  sticken **nicht** ( resettet durch Android-services; swappiness 10 +
  extra_free 30375 aktiv = akku-kritische Teile laut Backlog bewusst
  draußen). SUSFS-Symptome (doppelte Liste etc.) wurden erst in 486
  als Doppel-Dispatch überführt.
- **Gerät (484er-Stand, historisch)**: **Build482 = `sus_path_uid_filter`-Port**
  (Commit `daf3ee056`, Allow-List, CMD-Tausch `0x55554`=SET/`0x55555`=DEL, Port aus
  JackA1ltman `susfs_patch_to_4.14`, Stale-Gate + `kfree_rcu` wie priority,
  Observer-Renew `susfs_parse_sus_path_app_strings` an beiden packages.list-Pfaden);
  **Build483 = B8-Renew-Gate-Fix** (Worker-Snapshot wurde von `strsep` mutiert —
  ab 2 Paketen `strcmp`-Gate immer fehl, Swap + `resolved again` entfielen, beide
  Filter; Fix: Parse auf `parse_buf`-Copy, Gate gegen pristine);
  **Build484 = del-CMDs** (`0x60031` priority + `0x55556` sus_path, Clear =
  Bitmap NULL + kvfree; Helper `susfs_del` unter `/data/adb/ksu/bin/`, Android
  `__NR_reboot=142`, Magics nur als movz/movk inline — C-Arg an register-asm
  miscompilt `0xFAFAFAFA` zu `0x0FAFAF`). **Evidence live483**:
  `Build483: susfs core …` @t=1.19 s + `git_hash=bd8a80e4`, B6-Kette auto
  (`patched inode_rename` + `observer chained` @t=6.9 s), Multi-Set rc=0
  (sus_path `gms+termux+ckd`, priority `gms+termux`), **Multi-Paket-Renew nach
  ckd-Install → beide Worker `resolved again`**, Sichtbarkeits-A/B: ckd in Liste
  `run-as` liest `susvis/f`, raus → `ENOENT`, Shell `u:r:su:s0`/uid0 versteckt
  (Truth nur `u:r:ksu:s0` via `runcon`), `add_sus_path`-Flag lebt
  (Parent `d?????????`, Lookup `-ENOENT` in `fs/namei.c`), CLI
  `set_sus_path_uid_filter` → `0x55554` → `ret: 0` + LOGI. Vorgänger: 482/483
  Details devlog `susfs-priority-audit.md` (B8), B6/B7 in 479–481 geschlossen.
  Teststand: sus_path + priority Filter `com.google.android.gms`+`com.termux`,
  `enable_log 1`, ConkyDroid deinstalliert (del-CMDs ab 484 via `susfs_del`,
  BRENE-CLI selbst hat kein `del`). SUSFS-Log nach Boot
  runtime-disabled → `susfs enable_log 1` vor LOGI-Checks.
  Freeze-Welle #10–#12 weiterhin offen (Sniffer-×3 v7.1 als Alarm, Wakelock bewusst aus).
- **Gerät (478er-Stand, historisch)**: Build 478 = Audit-Race-Fix, Commit `b14b62525`
  Patch `f3fade9d3` aus dem Audit-Review, angewandt + Kommentare gestrichen +
  Marker-Bump + Current-State): susfs `priority_uid_filter` Stale-Renew-Gate
  (strcmp vor Swap — upstream-erbter Bug, `WildKernels …/fs/susfs.c:2103-2145`
  hat dasselbe Muster) + Flag-Lock für `is_uid_filter_set_before` + SPDX-Header;
  Scope USER-only als Known Decision. **Evidence**: Syntax-Check rc=0/0 Errors,
  CI **Run #478 success** (`45077297214`), Flash `flash478.sh` rc=0 „flash done"
  (Backups `boot-build477.img`), live Banner `build478` + `git_hash=b14b6252`,
  SET rc=0 + LOGI, **ESRCH-Paar 4/4 PASS** (Root-Bypass `-20` ↔ Cross `ESRCH(3)`
  symmetrisch). Details + neue Befunde **B6 (Renew-Trigger tot —
  `ksu_rename_observer` ohne Caller, Worker läuft nie)** /
  **B7 (`susfs_init` tot — Marker `Build478:` nie sichtbar)**: devlog
  `susfs-priority-audit.md`; Backlog: `misc-backlog.md`. SUSFS-Log nach Boot
  runtime-disabled → `susfs enable_log 1` vor LOGI-Checks. Freeze-Welle #10–#12
  weiterhin offen (Sniffer-×3 v7.1 als Alarm, Wakelock bewusst aus).
- **Gerät (477er-Stand, historisch)**: Build 477 = Reboot-Fix `7fc358f27`, CI Run 45049445376 grün,
  AK3-Flash `~/tmp/flash477.sh` rc=0, live verifiziert `git_hash=7fc358f2` +
  Banner `build477`, Boot-Backup `boot-build476.img`: susfs
  `priority_uid_filter`-NULL-Guard (`kfree_rcu(NULL)` beim ersten SET panickte
  ≤476 — Ramoops-Trace `__call_rcu ← kfree_call_rcu ←
  susfs_set_priority_uid_filter ← ksu_handle_sys_reboot`, History-Beleg
  `kernel_panic,null,1795359972`); getpriority/setpriority-Funktionstest
  **PASS** (PRIO_USER-Cross-Test ESRCH vs. Root-Bypass, Hook `kernel/sys.c:244/316`).
  Reboot-Hunt Events #10–#13 + Freeze-Welle (offen, Beobachtung mit
  `kwatch_nosuspend`-Wakelock + Sniffer-×3 v7.1): devlog
  `compat-modules-susfs.md` 2026-11-22.
- **Repo**: `vandalsquad187/BadazzKernel` `main` — Six-Point-Review Phasen 1–4 umgesetzt
  (Phase 1 `0fe3023b8` CI-Hygiene, Phase 3 Docs-Umbau `6c85d4506`, Build 463 = Phase 4
  Consensus-Gate, dieser Commit).
- **Gerät (468er-Stand, historisch)**: ~~Build 468~~ (Charge-Thermal A+B, `38aef538a`, CI Run 44915170922
  grün, Flash + **A/B Lademessung PASS** devlog XVI): bei stl=23 FCC-Vote
  **3 A** (vorher 1 A), FC2/CP aktiv bis Level 25 (`MAX_THERMAL_LEVEL 26`), ibat
  2.0–2.3 A, Live-DT 28 Levels mit L23=3000 mA. Flash-Quelle
  `/data/local/tmp/build468.zip`. Vorher 465 = Härtung INIT_ON_ALLOC/STACK_END/WBT,
  R2 ✅ PASS (devlog XII) — Thermal-R2 auf 468 noch offen. **FastCharging-Modul
  entfernt** (`/data/adb/modules/FastCharging/` existiert nicht mehr; No-Op-Analyse
  devlog XIV, A/B gegen Kernel-BQ2597X).
- **Build 463 committet (gov 1.7.7)**: Consensus-Gate — `temp_smooth` zieht **nur bei
  Konsens (alle lebenden Gold-Zonen steigen gemeinsam)** nach oben (schließt die +15-K-
  Bias-Grenze: ohne Konsens friert die Referenz, Klemme absorbiert dauerhaft), L4-Latenz
  via **Peak-Backstop** (Roh-Peak ≥ l4 über 8 Ticks → L4; Exit hält Roh-Peak-Margin,
  kein Flap); S8d-Golden gekippt „Bias eingefroren". Host-Tests **167/167**, DOC-DRIFT grün,
  Syntax-Check pristine-compared 0/0, R4 im selben Commit, `kver_ok()` deckt 1.7.7 ab.
  **CI grün** (host-test 17, Lockdep 24, Build Kernel **Run 464** — der Phase-1-Push
  verbrauchte 463, Marker/Commits bleiben einheitlich „Build 463"; Flash-Quelle =
  Artefakte `Badazz-kernel-sweet-v4.14.369-build464aosp`/`…miui`).
  **Flash ✅ + R2-Feldrevalidierung 2026-11-19 ✅ PASS**: L4 0 s, ≥86 °C 1/1500
  Samples (1-s-Exkursion, 0,07 %, unter L4-Schwelle 87; hb-Reihe 0), spike_drops 0,
  Backstop 0 Treffer, Exakt-Schwellwert-Eskalationen, subjektiv
  **+5–10 fps** vs. 461 und flüssig bis zum Ende (Bericht: devlog
  `build-scopes-and-rounds.md` IX; 1-Hz-Serie `io_r60r_DONE_1795121151.log`).
- **k6a-ctl**: **v1.6.8 / versionCode 178** committet (`81c0c66` pidof→/proc-Scan Tri-State,
  `65ff32a` Persistenz `cd_ladder`/`cd_silver_caps`), ZIP `k6a-ctl-v1.6.8.zip` gebaut
  (Gate OK) — **deployed 2026-11-19 nach User-OK**: Backup `/data/adb/k6a-ctl-bak-v167`,
  atomare `mv`-Ersetzung, settings.conf-Keys angehaengt, sauberer Controller-Restart
  (Banner 1.6.8 mit `cd_ladder=1 silver_caps=0 0 0` verifiziert, hb tick Reset, Tri-State-Verify live).
- **Review-Reihenfolge**: Phase 1 ✅ → Phase 2 ✅ → Phase 3 ✅ → Check ✅ → Phase 4 ✅
  (Build 463/464 vollständig: CI ✅ → Flash ✅ → R2 ✅ PASS).
- Rollendes Status-Log bis Build 457: [`docs/devlog/state-log-to-build457.md`](docs/devlog/state-log-to-build457.md).
