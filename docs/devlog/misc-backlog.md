# misc backlog (Archiv)

> Aus `AGENTS.md` ausgelagert beim Docs-Umbau 2026-11-19. Inhalt unverändert.
> TODO-Tunings-Backlog + Device-Cherry-Picks

## TODO Kernel Tunings (backlog, nicht gepusht)

- [x] **SUSFS `susfs_is_inode_sus_path`: Upstream-Vergleich (2026-12-06, Fakten)**
  Quelle: `WildKernels/GKI_KernelSU_SUSFS` `fs/susfs.c:364–402` (main).
  **UID-Bereich**: Upstream hat `uid = current_uid().val % 100000; if (uid < 10000)
  return false;` — beim Port nach `fs/susfs/susfs_path.c` **verloren**; ohne Guard
  trifft `is_uid_allowed` (out-of-range → not allowed → hide) auch
  `system_server`/`init`/`vold` (Repro-Hang-Kette).
  **Umount**: `susfs_is_current_proc_umounted()` steht upstream **nicht** in
  `susfs_is_inode_sus_path` (nur in open_redirect `UID_UMOUNTED_*`, Z. 1648/1652);
  CLI-Hilfe „umounted“ ist dort nicht belegt — Erwartung widerlegt.
  **Fix**: uid-Guard in `fs/susfs/susfs_path.c` wiederhergestellt;
  `susfs_is_current_ksu_domain()` (Lokal-Zusatz) bleibt. Kein Umount-Check
  eingebaut (upstream-identisch).
  **Open-Lücke (#514, `42a36cb2`)**: `stat()`/`walk_component` lieferten
  ENOENT, `open()` der flagged Datei selbst noch OK — `do_last:finish_lookup`,
  `lookup_open:out_no_open` und RCU-`lookup_fast` hatten keinen Check;
  in `fs/namei.c` geschlossen (4 Stellen). Upstream 6.18 prüft u. a. in
  `lookup_open`/`lookup_fast`/`link_path_walk` analog.
  **Probe-Test 2026-12-06 (build514, permissive, `/data/adb/p2.txt`, 666)**:
  | Case | open | stat |
  |---|---|---|
  | no flag, uid 10361 untrusted_app | OK | OK |
  | no flag, uid 1000 system_server | OK | OK |
  | **flagged**, uid 10361 untrusted_app | **ENOENT** | **ENOENT** |
  | **flagged**, uid 1000 system_server | OK | OK |
  | **flagged**, uid 2000 shell | OK | — |
  | **flagged**, KSU-Domain (root/su) | OK | — |
  | flagged via `add_sus_path_loop`, App/SS/KSU | ENOENT/OK/OK | — |
  Guard bestätigt: `uid<10000` → sichtbar; KSU-Domain → sichtbar;
  App-Domain uid≥10000 → ENOENT. Danach Flag/Probe entfernt,
  `/data/adb` wieder 0700, `setenforce 1`.

- [ ] **Shared-Helper-Refactor SUSFS (optional, nach Upstream-Stillstand)**:
  `susfs_switch_to_ksu_domain` / `susfs_restore_creds` / strsep-Parser je
  6× in `fs/susfs/susfs_path.c` + `fs/susfs/susfs_priority.c` (~150 LOC
  Duplikation). Erst machen, wenn kein SUSFS-Port mehr ansteht — Refactor
  erzeugt bei jedem Upstream-Sync Merge-Reibung.

- [x] **Nit `is_uid_filter_set_before` bei DEL nicht zurückgesetzt**
  (`fs/susfs/susfs_path.c:290/337/355/356`,
  `fs/susfs/susfs_priority.c:163/210/228/229`): nächster SET loggt
  „renewing" statt „set" — rein kosmetisch.
  **Erledigt 2026-12-09 (Build 518, Commit A `724333902986`)**:
  File-Scope-Hoist + DEL-Reset unter `susfs_mutex_lock_priority_uid_filter`.

- [x] **SUSFS Loop inaktiv — `susfs_run_sus_path_loop` ohne Caller**
  (Befund 2026-12-05, Build 509, Details `susfs-repro-2026-12-05.md`;
  **Option (a) umgesetzt**, vor Option-2-Frage Verbraucher auf dem
  Gerät gesucht):
  - **Verbraucher bestätigt** (`grep -rn -e add_sus_path_loop -e
    sus_path_loop /data/adb/modules /data/adb/ksu`): BRENE
    `utils.sh:159` `brene_sus_path_loop()` → `add_sus_path_loop`,
    17 Call-Stellen; mit aktiven Configs real mind.
    `/data/recovery` (`config_hide_custom_recovery=1`) und
    `/data/local/tmp/*` (`config_paths_hiding__data_local_tmp=1`);
    `custom_sus_path_loop.txt` = 0 B; Android-non-standard-Kandidaten
    aktuell 0.
  - **Caller**: `patches/ksu-susfs-run-loop.patch` auf
    `setuid_hook.c` nach `ksu_handle_umount()`, guarded
    `CONFIG_KSU_SUSFS_SUS_PATH`, **UID-Filter
    `is_appuid(new_uid)`** (sonst löst jeder su-/adbd-setresuid den
    Mutex; Signatur bleibt `(void)`, Filter ersetzt das uid-Argument).
    In `prepare-tree.sh` (`KSU_PATCHES` + `GUARD_PATHS`), CI-Assertion
    in `build-kernel.yml` (`susfs_run_sus_path_loop` +
    `is_appuid(new_uid)`).
  - **Guard-Performance**: kritische Ziele lazy als Inode-Kette
    `(s_dev, i_ino)` bis mnt_root cachen — **kein `path_get`** (keine
    dauerhafte Mount-Referenz auf `/data`, sonst EBUSY beim Shutdown),
    Check = eine Inode-Prüfung, kein `kern_path` pro Ziel pro Spawn.
  - **Initial-Flag**: `add_sus_path_loop` setzt bei existierendem,
    erlaubtem Ziel sofort `AS_FLAGS_SUS_PATH` (nicht erst beim
    nächsten Run).
  - **Abnahme nach Flash**: App-Startzeit (`am start -W`, mehrere
    Läufe vorher/nachher, mind. einem Loop-Eintrag) + dmesg-Blick;
    Flash braucht User-OK.
  - Entfallen: (b) nur Doku, (c) Code löschen.

## Device Cherry-Pick
- **Quelle**: `DarkKiller28/android_device_xiaomi_sm6150-common@182eb86`
- **Ziel**: `device/xiaomi/sm6150-common` — `configs/audio/audio_policy_configuration.xml` (remove 3× `BT A2DP` ports + 3× `route`) + `sm6150.mk` (`PRODUCT_COPY_FILES` `bluetooth_audio_policy_configuration.xml → /vendor/etc/bluetooth_audio_policy_configuration_7.0.xml`) + `xi:include` nach `r_submix`
- **Steps**: `git fetch DarkKiller28 182eb86 && git cherry-pick -x 182eb86` → `mka` → `adb ls /vendor/etc/bluetooth*.xml` + BT Pair

