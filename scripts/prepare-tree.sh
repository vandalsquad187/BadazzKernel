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
KSU_PATCHES=(
  patches/ksu-prctl-gate.patch
  patches/fix-sucompat-sh-redirect.patch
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
  curl -fsSL "https://raw.githubusercontent.com/maxsteeel/nomount/${NOMOUNT_REF}/kernel/setup.sh" \
    | bash -s "${NOMOUNT_REF}"
  if ! nomount_integrated; then
    echo "prepare-tree: NoMount-Integration unvollstaendig (nomount.c oder Marker fehlen)" >&2
    exit 1
  fi
  echo "prepare-tree: NoMount integriert"
fi

# --- 3) KSU-Patches ----------------------------------------------------
# Idempotenz pro Patch: Reverse-Dry-run -> schon drauf, sonst Dry-run -> anwenden,
# sonst passt es nicht mehr auf den gepinnten Submodul-Stand.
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
  if patch -p1 --no-backup-if-mismatch --dry-run < "$p" >/dev/null 2>&1; then
    echo "prepare-tree: $p anwenden"
    patch -p1 --no-backup-if-mismatch < "$p"
    return 0
  fi
  echo "prepare-tree: $p passt nicht auf den gepinnten Submodul-Stand" >&2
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
