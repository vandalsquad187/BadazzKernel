#!/bin/sh
# Aufruf: ./run.sh [pfad/zur/k6a_gov.c]   (Default: ../../drivers/thermal/k6a_gov/k6a_gov.c)
set -e
cd "$(dirname "$0")"
SRC="${1:-../../drivers/thermal/k6a_gov/k6a_gov.c}"
SRCDIR=$(dirname "$SRC")
CORE="$SRCDIR/k6a_gov_core.h"
[ -f "$CORE" ] || { echo "MISSING: $CORE"; exit 1; }
gcc -std=gnu11 -Wall -Wextra -Wno-unused-function -I"$SRCDIR" -o k6a_host_test harness.c
./k6a_host_test

# Build454: Doc-Drift-Guard — dokumentierte Defaults/Versionsrefs gegen Code
# (Searches k6a_gov.c AND k6a_gov_core.h — Schritt-1 Split.)
README=../../README.md
CODE_FAST=$(grep -o 'hysteresis_fast = [0-9][0-9]*' "$SRC" | head -1 | grep -o '[0-9]*$' || true)
CODE_NORM=$(grep -o 'hysteresis_normal = [0-9][0-9]*' "$SRC" | head -1 | grep -o '[0-9]*$' || true)
VERCODE=$(grep '^#define K6A_GOV_VERSION' "$SRC" | grep -o '[0-9]*\.[0-9]*\.[0-9]*' || true)
RD_LINE=$(grep '`hysteresis` | RW' "$README" | head -1 || true)
RD_F=$(printf '%s\n' "$RD_LINE" | awk -F'default ' '{split($2,a,")"); print a[1]}' | head -1 || true)
RD_N=$(printf '%s\n' "$RD_LINE" | awk -F'default ' '{split($3,a,")"); print a[1]}' | head -1 || true)
[ -n "$CODE_FAST" ] && [ "$CODE_FAST" = "$RD_F" ] || { echo "DOC-DRIFT: hysteresis_fast Code=${CODE_FAST:-?} vs README=${RD_F:-?}"; exit 1; }
[ -n "$CODE_NORM" ] && [ "$CODE_NORM" = "$RD_N" ] || { echo "DOC-DRIFT: hysteresis_normal Code=${CODE_NORM:-?} vs README=${RD_N:-?}"; exit 1; }
grep -q "$VERCODE" "$README" || { echo "DOC-DRIFT: README fehlt Kernel-Version $VERCODE"; exit 1; }

# Doc-Drift-Guard Teil 2: cd_ladder-Default + GAMING cd_thresholds/gpu_caps gegen profiles[]
# (profiles[] lives in k6a_gov_core.h after Schritt-1 split)
grep -q 'gov->cd_ladder = true' "$SRC" || { echo "DOC-DRIFT: cd_ladder Code-Default fehlt (gov->cd_ladder = true)"; exit 1; }
grep '`cd_ladder` | RW' "$README" | grep -q 'default 1' || { echo "DOC-DRIFT: README cd_ladder-Row fehlt 'default 1'"; exit 1; }
G_NUMS=$(awk '/K6A_PROFILE_GAMING\]/{f=1} f{print; if(/},/) exit}' "$CORE" | sed 's/.*{//' | grep -o '[0-9][0-9]*' | tr '\n' ' ' | sed 's/ $//')
G_CDT=$(printf '%s\n' "$G_NUMS" | awk '{print $1,$2,$3,$4,$5,$6,$7}')
G_GPU=$(printf '%s\n' "$G_NUMS" | awk '{print $8,$9,$10}')
RD_CDT=$(grep '`cd_thresholds` | RW' "$README" | grep -o '`[0-9][0-9 ]*`' | head -1 | tr -d '`')
RD_GPU=$(grep '`gpu_caps` | RW' "$README" | grep -o '`[0-9][0-9 ]*`' | head -1 | tr -d '`')
[ -n "$G_CDT" ] && [ "$G_CDT" = "$RD_CDT" ] || { echo "DOC-DRIFT: cd_thresholds GAMING Code=$G_CDT vs README=$RD_CDT"; exit 1; }
[ -n "$G_GPU" ] && [ "$G_GPU" = "$RD_GPU" ] || { echo "DOC-DRIFT: gpu_caps GAMING Code=$G_GPU vs README=$RD_GPU"; exit 1; }

# Doc-Drift-Guard Teil 3: Versionsquellen (File VERSION) gegen ihre
# Verbraucher — faengt die -X-ours-Drift auf miui/test (anykernel.sh,
# sweet_defconfig) und die Versionsdrift in README/AGENTS (k6a-ctl,
# Submodul-Pin).
ROOT=../..
BADAZZ=$(sed -n 's/^BADAZZ=//p' "$ROOT/VERSION" | head -1)
K6A_CTL=$(sed -n 's/^K6A_CTL=//p' "$ROOT/VERSION" | head -1)
[ -n "$BADAZZ" ] || { echo "DOC-DRIFT: VERSION ohne BADAZZ"; exit 1; }
[ -n "$K6A_CTL" ] || { echo "DOC-DRIFT: VERSION ohne K6A_CTL"; exit 1; }
grep -qE "^kernel\.string=.* v${BADAZZ}$" "$ROOT/anykernel/anykernel.sh" || { echo "DOC-DRIFT: anykernel.sh kernel.string != v${BADAZZ} (VERSION)"; exit 1; }
grep -qE "^CONFIG_LOCALVERSION=\"-BadazzKernel-sweet-v${BADAZZ}" "$ROOT/arch/arm64/configs/sweet_defconfig" || { echo "DOC-DRIFT: sweet_defconfig LOCALVERSION != v${BADAZZ} (VERSION)"; exit 1; }
grep -q 'steps.proj_ver.outputs.badazz' "$ROOT/.github/workflows/build-kernel.yml" || { echo "DOC-DRIFT: build-kernel.yml liest LOCALVERSION nicht aus VERSION (hartkodiert?)"; exit 1; }
grep -q "Current release \*\*v${K6A_CTL}\*\*" "$README" || { echo "DOC-DRIFT: README k6a-ctl Current release != v${K6A_CTL} (VERSION)"; exit 1; }
grep -q "k6a-ctl v${K6A_CTL}" "$README" || { echo "DOC-DRIFT: README k6a-ctl-Version != v${K6A_CTL} (VERSION)"; exit 1; }
PIN=$(git -C "$ROOT" ls-tree HEAD KernelSU-Next | awk '{print substr($3,1,8)}')
[ -n "$PIN" ] || { echo "DOC-DRIFT: Gitlink KernelSU-Next nicht lesbar (kein Git-Checkout?)"; exit 1; }
grep -q "$PIN" "$README" || { echo "DOC-DRIFT: README nennt Submodul-Pin nicht $PIN"; exit 1; }
grep -q "$PIN" "$ROOT/AGENTS.md" || { echo "DOC-DRIFT: AGENTS.md nennt Submodul-Pin nicht $PIN"; exit 1; }
# THIRD_PARTY.md traegt den Voll-SHA (enthaelt den 8-stelligen Prefix).
# Root-Datei — im Cone-Mode des host-test sparse-checkouts immer enthalten.
grep -q "$PIN" "$ROOT/THIRD_PARTY.md" || { echo "DOC-DRIFT: THIRD_PARTY.md nennt Submodul-Pin nicht $PIN"; exit 1; }

echo "DOC-DRIFT: OK (hysteresis $CODE_FAST/$CODE_NORM, version $VERCODE, cd_ladder=1, GAMING cdt=$G_CDT gpu=$G_GPU, BADAZZ v$BADAZZ, k6a-ctl v${K6A_CTL}, pin $PIN)"
