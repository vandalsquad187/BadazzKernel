# SUSFS checkpatch — Workflow-Fix + erste echte Läufe — 2026-12-13

**Commits:** `219522dac` (Nit) → `74e3eebe6` (Workflow) → `6bf1328ea` (CI -F0/UAPI) → `f92031669` (Docs)
**Kontext:** Erster geplanter Push auf `fs/susfs/**` nach Anlegen von `susfs-checkpatch.yml`.

## Warum der erste Run hohl war

Run `49138194427` (push auf `219522da`) meldete `success`, führte aber **keinen** checkpatch aus:

```
BASE="origin/${{ github.event.before || 'main' }}"   # → origin/41ff0513…
git rev-parse --verify "origin/41ff0513…^{commit}"   # origin/<sha> ist kein Ref
  || BASE="origin/main"                               # Fallback
FILES=$(git diff --name-only origin/main HEAD …)      # HEAD == origin/main → leer
→ exit 0 in ~30 ms, keine checkpatch.pl-Zeile im Job-Log
```

`workflow_dispatch` hatte denselben Fehler (`origin/main` == HEAD). Run `47934374119` (anlegender Commit) war aus demselben Grund hohl.

## Fix (`74e3eebe6`)

- **BASE ohne `origin/`-Prefix**, je Event:
  - push: `github.event.before` (`0000…` oder unerreichbar → `HEAD~1`)
  - pull_request: `github.event.pull_request.base.sha`
  - workflow_dispatch: neues Input `base` (Default `HEAD~1`)
- **Diff-Modus** statt `--file`: `git diff BASE HEAD -- fs/susfs | checkpatch.pl --no-signoff --no-tree -` — meldet nur neu hinzugefügte Zeilen
- **Hohllauf-Schutz:** push auf `fs/susfs/**` + leerer Diff → `::warning::`; Summary trägt immer BASE, HEAD, Diff-Zeilenanzahl
- Bleibt `continue-on-error: true`, informativ

## Abnahme (workflow_dispatch, kein neuer fs/susfs-Push)

| Run | Input `base` | Ergebnis |
|---|---|---|
| `49140670262` (Positiv) | `a73a41bb33` (Vater von `7ea18fa3c`) | `total: 0 errors, 1 warnings, 90 lines` — Fund: Zeile >80 in `susfs_path.c:218` (`SUSFS_LOGE("skipped forbidden…")` aus `7ea18fa3c`) |
| `49140672441` (Negativ) | `41ff05133` (nur Nit-Commit) | `total: 0 errors, 0 warnings, 16 lines` — **kein** `= false` |

## Datei-Modus-Altlasten (bewusst nicht behoben)

Lokal `checkpatch.pl --no-signoff --no-tree --file` auf den beiden Nit-Dateien (nach Fix):

| Datei | total |
|---|---|
| `fs/susfs/susfs_priority.c` | **14 errors, 47 warnings** (371 Z.) |
| `fs/susfs/susfs_path.c` | **34 errors, 121 warnings** (704 Z.) |

Hauptmuster: `open brace` nach Funktionsdeklaration, Zeilen >80, `struct` nicht `const`. Das ist der **Stil des portierten SUSFS-Codes** (~215 Stellen), kein Befund eines Commits. Umformatieren erzeugt Merge-Reibung beim nächsten SUSFS-Update und bringt kein Verhalten — **nicht behoben**. Die zwei Nits (`= false`) waren zufällig leichte Fälle.

## Begleit-Commits desselben Durchlaufs

- `219522dac` — Nit: `static bool is_uid_filter_set_before;` in `susfs_priority.c:25` + `susfs_path.c:461` (beide Stellen; `.bss` identisch, kein Flash)
- `6bf1328ea` — `prepare-tree.sh`: `-F0` nur auf den beiden Forward-Aufrufen (Reverse-Idempotenz bleibt ohne); `build-kernel.yml`: UAPI-Wechsel-Satz (v3.0.5-Pin erhalten). Build + host-test + Lockdep grün.
- `f92031669` — README:140 (Manager CI `49091211103`/uapi 7) + AGENTS Punkt 4 (UAPI-Checklist). host-test (Doc-Drift) grün.
