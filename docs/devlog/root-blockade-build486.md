# Bug Report (KORRIGIERT): Android 16 / KernelSU-Next Root-Blockade (BadazzKernel Build 486)

**Datum:** 2026-11-29
**Status:** Diagnose abgeschlossen, beide Kernel-Patches + CI-Step committed (Build 487),
1 Userspace-Fix am Gerät offen
**Betroffene Umgebung:** crDroid 16 (SDK 36), BadazzKernel 4.14.369 (Build 486 = `96b6b840e`),
KernelSU-Next Submodul `507203ee` (`dev-upstream-merge`), KSU-Next v3.4.2-329 (UAPI 6), ZeroTermux
**Ersetzt:** den ursprünglichen Report vom 2026-11-29 (alle 4 damaligen Ursachen waren falsch bzw.
nicht ursächlich — Abschnitt 4).

---

## 1. Symptome (unverändert)

- `su id` in Termux: `No su program found on this device.`
- Aufruf von `/data/adb/ksu/bin/ksud`: `Permission denied`
- `~/ksud debug …` aus Termux: `Error: ksuctl failed: could not retrieve kernelsu driver fd`
- `id` zeigt `context=u:r:untrusted_app_27:s0`
- Workaround aktiv: MT-Manager-Bridge über `/sdcard/` (liefert sauberes `uid=0 … context=u:r:ksu:s0`)

---

## 2. Nachgewiesene Ursachen (3 Stück)

### Ursache 1 — `patches/ksu-prctl-gate.patch` sperrt den Treiber-FD für jede uid ≠ 0
**(Kernel — primärer Blocker)**

`KernelSU-Next/kernel/supercall/supercall.c` wird im Build von
`patches/ksu-prctl-gate.patch` um folgende Zeile erweitert:

```c
// Check if this is a request to install KSU fd
if (magic2 == KSU_INSTALL_MAGIC2) {
        if (current_uid().val != 0 && !is_manager())   // <-- Gate
                return 0;                               //     still (ohne Log!)
```

`is_manager()` (Standard-Variante, `CONFIG_KSU_DISABLE_MANAGER` ist off — bewiesen über
`pr_warn("install fd: no manager ancestor found …")` für uid 0) prüft
`ksu_manager_appid == current_uid() % 100000`; der Manager-Appid ist **nicht** 0.
Damit fällt jede uid weder 0 noch Manager **still** heraus — *bevor*
`ksu_handle_fd_request()` erreicht wird.

**A/B-Beweis (dmesg -C, gleiche Testreihe, frische Prozesse):**

| uid | Ergebnis in dmesg | Resultat |
|-----|-------------------|----------|
| 0 | `intercepted` → `install fd: no manager ancestor found for pid X` → `ksu fd installed: N for pid X` → `[X] install ksu fd: N` | **fd OK**, ioctl liefert `version: 38690`, `uapi: 6`, `features: 0x2714` |
| 1000 / 2000 / 10361 / 9999 | **nur** `sys_reboot: intercepted call!` | `fd=-1`, `ret=0`, `could not retrieve kernelsu driver fd` |

Deterministisch (50/50), nicht memcg-/cgroup-/SELinux-/Mount-Namespace-bedingt: derselbe Prozess
liefert `fd=4` als uid 0 und `fd=-1` nach `os.setresuid(10361,…)`.

Warum kein Log: zwischen `pr_info_ratelimited("sys_reboot: intercepted call!")`
(Z. 645) und dem Gate liegt **kein** weiterer Aussagepunkt, und `ksu_handle_fd_request()`s
einziger stiller Pfad (`kzalloc`-NULL, Z. 454–456) ist uid-unabhängig. Damit war die
Quelle `507203ee` (ohne Gate) als Ursache ausgeschlossen → Build-Zeit-Patch gesucht → gefunden.

Zusätzlich sperrt dasselbe Patch die Prctl-Pfade für alle außer den Manager:
`ksu_get_crown_diag()` (arg2==3) und `get_info_legacy` (arg2==2) enden beide mit
`if (!is_manager()) return -ENOSYS;` → auch **uid 0** bekommt dort ENOSYS (Falls-through in
den echten `prctl` → `EINVAL`), geprüft per `prctl(0xDEADBEEF, 2, …)` für uid 0/10361/1000 —
**keine** `prctl: legacy get_info …`-Zeile in dmesg. Kollateralschaden, kein KSU-Blocker
(`ksud` benutzt ausschließlich ioctl + `sys_reboot`, kein prctl).

**Patch:** `patches/ksu-prctl-gate.patch` (ersetzt die Bestandsdatei gleichen Namens):

- fd-Gate: `current_uid().val != 0 && !is_manager()` →
  `… && !ksu_is_allow_uid_for_current(current_uid().val)`
  (bricht der Sicherheit nichts: `KSU_IOCTL_GRANT_ROOT` hat bereits
  `perm_check = allowed_for_su()` = `is_manager() || ksu_is_allow_uid_for_current(uid)`
  in `dispatch.c` — ein allowlisted App-Prozess mit fd kann also exakt dieselben ioctls
  ausführen wie ohne fd)
- Prctl-Gates: `!is_manager()` → `!is_manager() && current_uid().val != 0`
  (Manager-Isolation bleibt, Root darf wieder lesen)
- `#include "policy/allowlist.h"` in `supercall.c`

### Ursache 2 — `sucompat` schreibt den sh-Redirect ohne NUL-Terminierung
**(Kernel — Ursache von „No su program found")**

`KernelSU-Next/kernel/feature/sucompat.c:343`:

```c
pr_info("%s: su->sh!\n", tag);
*filename_user = userspace_stack_buffer("/system/bin/sh", 14);   // 14 = strlen, kein '\0'
```

`userspace_stack_buffer(d, len)` (`kernel/include/util.h:63`) kopiert **exakt** `len` Bytes unterhalb
von SP — der Zielstring endet auf dem Stackbyte von `SP`, dessen Inhalt zufällig ist →
`access()`/`stat()` suchen einen Pfad aus Stack-Garbage → `-ENOENT`.

**Beweis (gleicher Prozess, selbe Syscalls):**

- dmesg: `faccessat: su found` + `faccessat: su->sh!` (Hook feuert, Allowlist ok)
- `os.access('/system/bin/sh', X_OK) == True`
- `os.access('/system/bin/su',  X_OK) == False` (gleicher Ziel-Redirect!)
- `os.stat('/system/bin/su')` → **ENOENT** (nicht EACCES)

Die Nachbarn sind korrekt: `ksud_user_path()`/`ksud_bin_user_path()`/`empty_user_path()`
nutzen `sizeof(…)` (17/…/1). Nur dieser eine Aufruf hat die Literal-Länge.

**Patch:** `patches/fix-sucompat-sh-redirect.patch` →
`userspace_stack_buffer("/system/bin/sh", sizeof("/system/bin/sh"))`.

### Ursache 3 — Termux-Root-Profil ist auf **uid 1000** gesetzt
**(Userspace — Kein Kernel-Fix, Konfiguration im Manager)**

```
ksud profile get com.termux:
  "allow_su": true, "root": { "use_default": false, "template": "system",
  "uid": 1000, "gid": 1000, "capabilities": [], "selinux_domain": "u:r:ksu:s0" }
ksud profile get bin.mt.plus.canary:
  "allow_su": true, "root": { "use_default": true, "uid": 0, ... }   <-- funktioniert
```

`do_grant_root()` (`dispatch.c:53`) → `escape_with_root_profile()` (`app_profile.c:137`)
schreibt **exakt** das Profil in die Creds:

```c
cred->uid.val = profile->uid;   /* Zeile 164 */
… memcpy(&cred->cap_effective, &profile->capabilities.effective, …);  /* Zeile 206 */
setup_selinux(profile->selinux_domain, cred);
```

Folge selbst nach Patch 1+2: Root-Shell als **uid 1000 ohne Capabilities** →
`/data/adb` ist `drwx------ root root` → `Permission denied`, und `id` zeigt nie `uid=0`.
Außerdem erzeugt derselbe Mechanismus das Symptom „`ksud`: Permission denied".

**Fix:** im KernelSU-Next-Manager das Profil von `com.termux` auf `use_default: true`
bzw. `uid 0` + volle Capabilities stellen (wie bei `bin.mt.plus.canary`).

---

## 3. Anwendung / Verifikation nach dem nächsten Build

Die Anwendung erledigt die CI (Schritt *Apply KSU hardening patch* +
*Apply sucompat NUL fix*, jeweils `patch -p1 --dry-run` vor dem echten Lauf, danach
je eine Assertion). Lokal nachvollziehbar mit:

Verifikation am Gerät (Reihenfolge wichtig):

1. `dmesg -C`, dann als **uid ≠ 0**: sys_reboot(`0xDEADBEEF`,`0xCAFEBABE`) →
   Erwartung: `intercepted` **+** `ksu fd installed: N for pid X` (kein
   `no manager ancestor`-Problem, das ist nur ein Warn ohne Folgen).
2. `~/ksud debug version` aus Termux → `version: 38690`, `uapi: 6` statt
   `could not retrieve kernelsu driver fd`.
3. `python3 -c "import os;print(os.access('/system/bin/su',os.X_OK))"` → `True`
   (war `False`), `os.stat('/system/bin/su')` → kein ENOENT.
4. **nach** Profil-Fix: `/system/bin/su -c id` (nicht `$PREFIX/bin/su`!) →
   `uid=0(root) … context=u:r:ksu:s0`.
5. `dmesg | grep -E "legacy get_info"` nach `prctl(0xDEADBEEF,2,…)` als uid 0 →
   Zeile erscheint (Prctl-Gate entschärft).

**Hinweis zum Termux-`su`:** `$PREFIX/bin/su` ist der MT-Bridge-Wrapper (518 B). Nach den
Patches muss entweder dieser Wrapper entfernt oder auf `/system/bin/su` umgebaut werden —
nur dieser Pfad wird von `sucompat` auf `/data/adb/ksud` umgeleitet (inkl.
`ksu_preexec_ksud_escape()`).

---

## 4. Widerlegte Behauptungen des Original-Reports

| # | Original-Claim | Status | Gegenbeweis |
|---|----------------|--------|-------------|
| 1 | Android 16 verschärft `untrusted_app_27`; KSU-Next kann den Prozess nicht in `u:r:ksu:s0` überführen (fehlende `transition`-Regel) | **falsch** | `setup_selinux()`/`transive_to_domain` schreibt die SID direkt — kein `transition`-Permission-Check; MT-Bridge erreicht `u:r:ksu:s0` vom gleichen Prozesstyp. `untrusted_app_27` in `id` ist der normale App-Kontext *außerhalb* einer su-Shell. |
| 2 | App-Profil setzt `NO_NEW_PRIVS`, das blockiert den Kontextwechsel | **falsch** | `FLAG_KSU_NO_NEW_PRIVS` setzt ausschließlich `TIF_KSU_DISABLE_ESCAPE_WITH_ROOT` (`app_profile.c:221`), **nicht** `PR_SET_NO_NEW_PRIVS`; Termux-Profil hat `"flags": []`. |
| 3 | Feature `shell_su_adb_only` war aktiv und blockierte Root-Shells | **falsch** | Live-Ausgabe: `shell_su_adb_only … DISABLED`, Default `false`. |
| 4 | `/data/adb` ist von SELinux blockiert | **falsch** | `/data/adb` ist `drwx------ root root` → **DAC**. Selinux `enforce=1` ändert daran nichts; der Bypass ist `override_creds(ksu_cred)` bzw. Root-Escape. |
| 5 | UAPI/SUSFS-CMD-Divergenz verursacht die Kommunikationsfehler | **nicht ursächlich** | `get_info`/`feature get` als uid 0 funktionieren einwandfrei (`uapi: 6`, 10 Feature-Zeilen). |
| 6 | Treiber-FD wird wegen fehlendem `ksu`-Kontext verweigert | **teilweise wahr, aber falscher Grund** | Der FD wird per `task_work` in den aufrufenden Prozess eingesetzt — der Kontext spielt keine Rolle; Ursache ist das uid-Gate (Ursache 1). |

Bestätigt bleiben nur Nebenbefunde: `/data/adb`-DAC (Punkt 4) und der brüchige
`$PREFIX/bin/su`-Wrapper.

---

## 5. Offene Punkte

- [x] Beide Patches im Repo committen (`patches/ksu-prctl-gate.patch` überschrieben,
      `patches/fix-sucompat-sh-redirect.patch` neu) + CI-Step `Apply sucompat NUL fix`
      → Build 487
- [x] Termux-Profil im Manager auf Default/uid 0 stellen (Ursache 3) — `use_default: true`
- [x] `$PREFIX/bin/su`-Wrapper nativ mit MT-Bridge-Fallback
- [x] Verifikation 1–5 aus Abschnitt 3 nach Flash von 487 — **alle grün, siehe Abschnitt 6**
- [x] `docs/devlog/`-Eintrag: dieser Report

---

## 6. Live-Evidence Build 487 (2026-11-29, danach geflashed und geprüft)

Beweis, dass der laufende Kernel aus Commit `7c554c9ca9cd` gebaut wurde:

```
/sys/kernel/k6a_features/git_hash -> 7c554c9c
```

CI-Run [46229302575](https://github.com/vandalsquad187/BadazzKernel/actions/runs/46229302575)
(`Build Kernel` #487): `success` — `Apply KSU hardening patch` **und** `Apply sucompat NUL fix`
an beiden Beinen (aosp + miui) `success`, `Verify post-build config` grün.

| Verifikation | Ergebnis |
|---|---|
| 1 — fd-Gate (uid ≠ 0) | `sys_reboot(0xDEADBEEF,0xCAFEBABE)` aus uid 10361 → **`out_fd=4`**; dmesg `sys_reboot: intercepted call!` → `ksu fd installed: 4/5 for pid …` |
| 2 — `ksud debug version` aus Termux | **`Kernel Version: 38690`, rc=0** (vorher `could not retrieve kernelsu driver fd`) |
| 3 — sucompat-NUL | `os.access('/system/bin/su')=True`, `os.stat(su)` → `mode=100755` (vorher ENOENT) |
| 4 — Root | `/system/bin/su -c id` **und** `su -c id` → `uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0` |
| 5 — Prctl-Gate entschärft | `prctl(0xDEADBEEF,2,…)` als uid 0 → `ret=0 ver=38690`, dmesg `prctl: legacy get_info version=38690 flags=0x0` |

Zusatz-Prüfungen:

- `GET_INFO` via fd → `version=38690 flags=0x0 features=0x2714 uapi=6`
- `GRANT_ROOT` in einem **geforkten Kind** (Elternprozess blieb uid 10361) →
  `ret=0`, Kind `uid=1000 euid=1000`, Domain `u:r:ksu:s0`, `/data/adb → EACCES(13)`
  ⇒ der finale Beweis für Ursache 3, **bevor** das Profil korrigiert wurde
- danach `ksud profile get com.termux` → `"use_default": true` (gespeichertes
  `uid: 1000` bleibt stehen, wird aber vom Kernel ignoriert: `allowlist.c:373`
  greift auf `default_root_profile` = uid 0 + `CAP_FULL_SET` zu)
- MT-Bridge ist jetzt **optional** — `$PREFIX/bin/su` probiert zuerst den nativen
  Pfad (`timeout 2 /system/bin/su -c true`) und fällt sonst auf die Bridge zurück;
  alter Stand liegt unter `~/.suroot/su.mt-bridge.bak`
