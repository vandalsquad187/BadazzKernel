#!/usr/bin/env bash
# prepare-tree.sh — Baum fuer CI- und lokale Builds vorbereiten.
# Reihenfolge: Submodul -> NoMount -> KSU-Patches.
# Idempotenz: jeder Abschnitt prueft den Ist-Zustand und ueberspringt, wenn er
# schon greift. Die Assertions, dass die Patches wirklich gelandet sind, bleiben
# in der CI (build-kernel.yml / lockdep.yml).
#
# Aufruf: bash scripts/prepare-tree.sh [--no-submodule] [--skip-nomount] [--skip-patches]
set -euo pipefail

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$REPO_ROOT"

NOMOUNT_REF=8f05de794901a637e554c6566866be893748df69
# sha256 von kernel/setup.sh bei NOMOUNT_REF. Gegenstelle: THIRD_PARTY.md,
# Abschnitt NoMount (Pin-Drift-Guard, Abschnitt 0b). Die Werte hier steuern
# den Build; die Doku muss mitschreiben. Der Download wird VOR der Ausfuehrung
# mit sha256sum -c gegen diesen Wert geprueft — der Pin allein macht den
# Inhalt nur dann unveraenderlich, wenn die Summe mitlaeuft.
NOMOUNT_SETUP_SHA256=d87fa9eec2b5b886a1d77f3cc28b04d4e8b466dcbe5408764f14663387ab3838
KSU_PATCHES=(
  patches/ksu-prctl-gate.patch
  patches/fix-sucompat-sh-redirect.patch
  patches/ksu-susfs-run-loop.patch
  patches/ksu-setresuid-414-hook.patch
)

SKIP_SUBMODULE=0
SKIP_NOMOUNT=0
SKIP_PATCHES=0
for arg in "$@"; do
  case "$arg" in
    --no-submodule) SKIP_SUBMODULE=1 ;;
    --skip-nomount) SKIP_NOMOUNT=1 ;;
    --skip-patches) SKIP_PATCHES=1 ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *)
      echo "prepare-tree.sh: unbekanntes Argument: $arg" >&2
      exit 2
      ;;
  esac
done

# --- 0) .gitignore-Guard -----------------------------------------------
# Kritische Pfade duerfen nicht mehr von .gitignore erfasst sein: sonst
# braucht jede neue Workflow-/Patch-Datei wieder "git add -f" (die alte
# Falle, dokumentiert in AGENTS.md). "git check-ignore --no-index" prueft
# die Muster unabhaengig vom Tracking-Status — ein getrackter Pfad kann
# also trotzdem als ignoriert auffallen. exit 0 hier = ignoriert = Fehler.
# Laeuft in beiden Workflows (build-kernel.yml / lockdep.yml) mit, ein
# Rueckfall bricht deshalb den Build ab.
GUARD_PATHS=(
  .github/workflows/build-kernel.yml
  .github/workflows/lockdep.yml
  .github/workflows/host-test.yml
  .github/workflows/ksu-pin-check.yml
  .gitmodules
  .gitattributes
  patches/ksu-prctl-gate.patch
  patches/fix-sucompat-sh-redirect.patch
  patches/ksu-susfs-run-loop.patch
  patches/ksu-setresuid-414-hook.patch
  anykernel/anykernel.sh
  scripts/prepare-tree.sh
)
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  for p in "${GUARD_PATHS[@]}"; do
    if git check-ignore -q --no-index "$p"; then
      echo "prepare-tree: $p wird noch von .gitignore ignoriert (neues File brauchte 'git add -f')" >&2
      git check-ignore -v --no-index "$p" >&2 || true
      exit 1
    fi
  done
  echo "prepare-tree: .gitignore-Guard OK (${#GUARD_PATHS[@]} Pfade)"
else
  echo "prepare-tree: kein Git-Work-Tree — .gitignore-Guard uebersprungen"
fi

# --- 0b) Pin-Drift-Guard (THIRD_PARTY.md <-> prepare-tree.sh) ----------
# THIRD_PARTY.md dokumentiert den NoMount-Pin und die sha256 von setup.sh;
# hier stehen die steuernden Werte. Stimmt die Doku nicht, bricht der Build
# ab, statt dass zwei Werte still auseinanderlaufen (Stil: DOC-DRIFT im
# host-test). Laeuft immer, auch bei --skip-nomount.
third_party_drift_check() {
  local doc=THIRD_PARTY.md doc_ref doc_sha
  if [ ! -f "$doc" ]; then
    echo "prepare-tree: $doc fehlt — Pin-Drift-Guard nicht ausfuehrbar" >&2
    return 1
  fi
  # NoMount-Abschnitt isolieren ( sonst wuerde der KSU-Pin matchen ),
  # dann Pin und setup.sh-sha256 extrahieren.
  doc_ref=$(awk '/maxsteeel\/nomount/{s=1;next} /^## /{s=0} s' "$doc" \
    | sed -n 's/.*Pin: `\([0-9a-f]\{40\}\)`.*/\1/p' | head -n1)
  doc_sha=$(grep -F 'kernel/setup.sh' "$doc" \
    | sed -n 's/.*`\([0-9a-f]\{64\}\)`.*/\1/p' | head -n1)
  if [ "$doc_ref" != "$NOMOUNT_REF" ]; then
    echo "prepare-tree: Pin-Drift: THIRD_PARTY.md NoMount-Pin '${doc_ref:-<fehlt>}' != NOMOUNT_REF '$NOMOUNT_REF'" >&2
    return 1
  fi
  if [ "$doc_sha" != "$NOMOUNT_SETUP_SHA256" ]; then
    echo "prepare-tree: Pin-Drift: THIRD_PARTY.md setup.sh-sha256 '${doc_sha:-<fehlt>}' != Skript '$NOMOUNT_SETUP_SHA256'" >&2
    return 1
  fi
  echo "prepare-tree: Pin-Drift-Guard OK (NOMOUNT_REF + setup.sh sha256 stimmen mit THIRD_PARTY.md ueberein)"
}
third_party_drift_check

# --- 1) Submodul -------------------------------------------------------
# Im Submodul-Checkout ist KernelSU-Next/.git eine Datei (Gitlink), kein
# Verzeichnis — deshalb -e und nicht -d, sonst wird bei jedem Lauf neu
# initialisiert.
if [ "$SKIP_SUBMODULE" -eq 1 ]; then
  echo "prepare-tree: Submodul-Check uebersprungen"
elif [ -e KernelSU-Next/.git ]; then
  echo "prepare-tree: KernelSU-Next bereits initialisiert"
else
  echo "prepare-tree: KernelSU-Next initialisieren"
  git submodule update --init --recursive
fi

# --- 2) NoMount --------------------------------------------------------
nomount_integrated() {
  test -f fs/nomount/nomount.c || return 1
  grep -q 'obj-$(CONFIG_NOMOUNT) += nomount/' fs/Makefile || return 1
  grep -q 'source "fs/nomount/Kconfig"' fs/Kconfig || return 1
  return 0
}

if [ "$SKIP_NOMOUNT" -eq 1 ]; then
  echo "prepare-tree: NoMount uebersprungen"
elif nomount_integrated; then
  echo "prepare-tree: NoMount bereits integriert"
else
  # Nur leeren Stub oder Symlink entfernen. Ein echter Stand (nomount.c da)
  # bleibt unangetastet.
  if [ -e fs/nomount ] && [ ! -f fs/nomount/nomount.c ]; then
    echo "prepare-tree: leeren Stub fs/nomount entfernen"
    rm -rf fs/nomount
  fi
  echo "prepare-tree: NoMount ${NOMOUNT_REF} integrieren"
  # Nicht mehr curl|bash: erst herunterladen, sha256sum -c gegen
  # NOMOUNT_SETUP_SHA256, erst DANN ausfuehren. Bei Abweichung bricht
  # set -e vor bash ab; das Trap raeumt die Tempdatei auch im Fehlerfall.
  setup_tmp=$(mktemp "${TMPDIR:-$REPO_ROOT}/nomount-setup.XXXXXX")
  trap 'rm -f "$setup_tmp"' EXIT
  curl -fsSL "https://raw.githubusercontent.com/maxsteeel/nomount/${NOMOUNT_REF}/kernel/setup.sh" \
    -o "$setup_tmp"
  echo "${NOMOUNT_SETUP_SHA256}  ${setup_tmp}" | sha256sum -c -
  bash "$setup_tmp" "${NOMOUNT_REF}"
  rm -f "$setup_tmp"
  trap - EXIT
  if ! nomount_integrated; then
    echo "prepare-tree: NoMount-Integration unvollstaendig (nomount.c oder Marker fehlen)" >&2
    exit 1
  fi
  echo "prepare-tree: NoMount integriert"
fi

# --- 3) KSU-Patches ----------------------------------------------------
# Idempotenz pro Patch: Reverse-Dry-run -> schon drauf, sonst Dry-run -> anwenden,
# sonst passt es nicht mehr auf den gepinnten Submodul-Stand.
# -F0: kein Fuzz (abgelehnt = Build bricht ab), Offset weiter erlaubt —
# Dependent-Bump-Verschiebungen sollen hart failen, nicht unscharf landen.
apply_one_patch() {
  local p="$1"
  if [ ! -f "$p" ]; then
    echo "prepare-tree: $p fehlt" >&2
    exit 1
  fi
  if patch -p1 --no-backup-if-mismatch --dry-run -R < "$p" >/dev/null 2>&1; then
    echo "prepare-tree: $p bereits angewendet"
    return 0
  fi
  if patch -p1 -F0 --no-backup-if-mismatch --dry-run < "$p" >/dev/null 2>&1; then
    echo "prepare-tree: $p anwenden"
    patch -p1 -F0 --no-backup-if-mismatch < "$p"
    return 0
  fi
  echo "prepare-tree: $p passt nicht auf den gepinnten Submodul-Stand (fuzz=0)" >&2
  return 1
}

if [ "$SKIP_PATCHES" -eq 1 ]; then
  echo "prepare-tree: KSU-Patches uebersprungen"
else
  for p in "${KSU_PATCHES[@]}"; do
    apply_one_patch "$p"
  done
fi

echo "prepare-tree: OK"
