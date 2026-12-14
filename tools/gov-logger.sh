#!/system/bin/sh
# gov-logger.sh — read-only CSV für k6a_gov / Akku / Zonen / cpufreq-Policy
# 25 min, 5 s, setsid-unabhängig; NICHTS an Sysfs schreiben.
# Start: su -c 'setsid nohup sh /data/adb/gov-logger.sh >/dev/null 2>&1 &'
#
# Session-Wrapper (nicht dieser Logger) macht:
#   dumpsys SurfaceFlinger --timestats -enable && ... -clear   (Start)
#   dumpsys SurfaceFlinger --timestats -disable                (Ende)
# Dieser Logger hängt alle 10 s einen -dump an /data/adb/gov-timestats.log an.

DURATION_S=1500
INTERVAL_S=5
PIDFILE=/data/adb/gov-logger.pid
OUT=/data/adb/gov-logger.csv
FOOTER=/data/adb/gov-logger.footer.txt
TIMESTATS=/data/adb/gov-timestats.log
SF_LAYER_FILE=/data/adb/gov-sf-layer.txt
START_EPOCH=$(date +%s)
TICKS=$((DURATION_S / INTERVAL_S))
ALERT_SENT=0
BATT_ALERT_DC=395

# eigene PID (setsid → neue Session)
echo $$ > "$PIDFILE" 2>/dev/null

# ── Zonen einmalig über type auflösen (keine festen Nummern) ──────────
G0= G1= G2= G3= SILVER= XO= SOC=
for z in /sys/class/thermal/thermal_zone*; do
    [ -f "$z/type" ] || continue
    read t < "$z/type" || continue
    case "$t" in
        cpu-1-0-usr) G0=$z/temp ;;
        cpu-1-1-usr) G1=$z/temp ;;
        cpu-1-2-usr) G2=$z/temp ;;
        cpu-1-3-usr) G3=$z/temp ;;
        cpu-0-0-usr) SILVER=$z/temp ;;
        xo-therm)    XO=$z/temp ;;
        soc-therm)   SOC=$z/temp ;;
    esac
done

# ── Gold-Policy (sd732g: policy6 = cpus 6,7) einmalig auflösen ────────
POLICY=
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -f "$p/related_cpus" ] || continue
    read rc < "$p/related_cpus" 2>/dev/null || continue
    case " $rc " in
        *" 6 "*) POLICY=$p; break ;;
    esac
done
[ -n "$POLICY" ] || POLICY=/sys/devices/system/cpu/cpufreq/policy6

# ── Daemons einmalig: pidof (AGENTS: pidof sieht diese Daemons evtl.
#    nicht — Scan-Fallback über /proc comm) ────────────────────────────
find_pid() { # $1 = Muster für comm
    for d in /proc/[0-9]*; do
        [ -r "$d/comm" ] || continue
        read c < "$d/comm" 2>/dev/null || continue
        case "$c" in
            *"$1"*) echo "${d#/proc/}"; return 0 ;;
        esac
    done
    return 1
}
TH_PID=$(find_pid thermal-engine)
MI_PID=$(find_pid mi_thermald)
# pidof als Versuch, wenn comm-Match fehlschlägt
[ -n "$TH_PID" ] || TH_PID=$(pidof vendor.thermal-engine 2>/dev/null | awk '{print $1}')
[ -n "$MI_PID" ] || MI_PID=$(pidof mi_thermald 2>/dev/null | awk '{print $1}')

# ── CSV Header ────────────────────────────────────────────────────────
# ts epoch uptime_s state temp temp_peak throttle_events spike_drops
# gold_cap silver_cap policy_max bt batt_latched
# batt_uA batt_mV batt_pct batt_temp_dc
# gpu_kHz gpu_busy_pct
# pol_max pol_cur pol_min daemons_live
# vendor_sconfig vendor_cpu_limits gpu_caps gpu_last_idx gpu_floor gpu_floor_last
# bw_gpubw_cur bw_gpubw_min bw_gpubw_max
# gold0..gold3_mC silver_mC xo_mC soc_mC
# sf_l0 sf_l1   (optional, wenn SF_LAYER_FILE gesetzt)
{
    printf 'ts,epoch,uptime_s,state,temp,temp_peak,throttle_events,spike_drops,'
    printf 'gold_cap,silver_cap,policy_max,bt,batt_latched,'
    printf 'batt_uA,batt_mV,batt_pct,batt_temp_dc,'
    printf 'gpu_kHz,gpu_busy_pct,'
    printf 'pol_max,pol_cur,pol_min,daemons_live,'
    printf 'vendor_sconfig,vendor_cpu_limits,gpu_caps,gpu_last_idx,gpu_floor,gpu_floor_last,'
    printf 'bw_gpubw_cur,bw_gpubw_min,bw_gpubw_max,'
    printf 'gold0_mC,gold1_mC,gold2_mC,gold3_mC,silver_mC,xo_mC,soc_mC,'
    printf 'sf_l0,sf_l1\n'
} > "$OUT"

# ── Helfer: status-Felder per read+case (ein Open, keine Forks) ───────
read_status() {
    state=; temp=; temp_peak=; throttle_events=; spike_drops=
    gold_cap=; silver_cap=; policy_max=; bt=; batt_latched=
    vendor_sconfig=; vendor_cpu_limits=; gpu_caps=; gpu_last_idx=
    gpu_floor=; gpu_floor_last=; bw_gpubw=
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            state=*)           state=${line#state=} ;;
            temp=*)            temp=${line#temp=} ;;
            temp_peak=*)       temp_peak=${line#temp_peak=} ;;
            throttle_events=*) throttle_events=${line#throttle_events=} ;;
            spike_drops=*)     spike_drops=${line#spike_drops=} ;;
            gold_cap_now=*)    gold_cap=${line#gold_cap_now=} ;;
            silver_cap_now=*)  silver_cap=${line#silver_cap_now=} ;;
            policy_max=*)      policy_max=${line#policy_max=} ;;
            bt=*)              bt=${line#bt=} ;;
            batt_latched=*)    batt_latched=${line#batt_latched=} ;;
            vendor_sconfig=*)  vendor_sconfig=${line#vendor_sconfig=} ;;
            vendor_cpu_limits=*) vendor_cpu_limits=${line#vendor_cpu_limits=} ;;
            gpu_caps=*)        gpu_caps=${line#gpu_caps=} ;;
            gpu_last_idx=*)    gpu_last_idx=${line#gpu_last_idx=} ;;
            gpu_floor=*)       gpu_floor=${line#gpu_floor=} ;;
            gpu_floor_last=*)  gpu_floor_last=${line#gpu_floor_last=} ;;
            bw_gpubw=*)        bw_gpubw=${line#bw_gpubw=} ;;
        esac
    done < /sys/kernel/k6a_gov/status
}

read_one() { # $1 = path → echo Wert oder leer
    read v < "$1" 2>/dev/null || v=
    printf '%s' "$v"
}

# ── Schleife ──────────────────────────────────────────────────────────
n=0
while [ "$n" -lt "$TICKS" ]; do
    now=$(date +%s)
    up=$(read_one /proc/uptime)
    up=${up%% *}

    read_status

    # Akku
    b_uA=$(read_one /sys/class/power_supply/battery/current_now)
    b_mV=$(read_one /sys/class/power_supply/battery/voltage_now)
    b_pct=$(read_one /sys/class/power_supply/battery/capacity)
    b_tdc=$(read_one /sys/class/power_supply/battery/temp)

    # GPU (clock_mhz → kHz; busy optional)
    gpu_mhz=$(read_one /sys/class/kgsl/kgsl-3d0/clock_mhz)
    gpu_kHz=
    [ -n "$gpu_mhz" ] && gpu_kHz=$((gpu_mhz * 1000))
    gpu_busy=$(read_one /sys/class/kgsl/kgsl-3d0/gpu_busy_percentage)

    # Gold-Policy: effektiver Max = Minimum aller Begrenzer
    pol_max=$(read_one "$POLICY/scaling_max_freq")
    pol_cur=$(read_one "$POLICY/scaling_cur_freq")
    pol_min=$(read_one "$POLICY/scaling_min_freq")

    # Daemons: nur /proc-PID-Existenz (kein pidof pro Tick)
    if [ -n "$TH_PID" ] && [ -n "$MI_PID" ]; then
        th=0; mi=0
        [ -d "/proc/$TH_PID" ] && th=1
        [ -d "/proc/$MI_PID" ] && mi=1
        daemons_live="$th$mi"
    else
        daemons_live=x
    fi

    # bw_gpubw "cur min max" → drei Spalten
    bw_cur=; bw_min=; bw_max=
    set -- $bw_gpubw
    bw_cur=${1:-}; bw_min=${2:-}; bw_max=${3:-}

    # gpu_caps enthält Leerzeichen → für CSV mit ; verbinden
    gpu_caps_csv=$(printf '%s' "$gpu_caps" | tr ' ' ';')
    # vendor_cpu_limits kann Leerzeichen/Kommata enthalten → ; und |
    vendor_cpu_limits_csv=$(printf '%s' "$vendor_cpu_limits" | tr ' ,\t' ';||')

    # Zonen (m°C)
    g0=; g1=; g2=; g3=; sil=; xo=; soc=
    [ -n "$G0" ]   && g0=$(read_one "$G0")
    [ -n "$G1" ]   && g1=$(read_one "$G1")
    [ -n "$G2" ]   && g2=$(read_one "$G2")
    [ -n "$G3" ]   && g3=$(read_one "$G3")
    [ -n "$SILVER" ] && sil=$(read_one "$SILVER")
    [ -n "$XO" ]   && xo=$(read_one "$XO")
    [ -n "$SOC" ]  && soc=$(read_one "$SOC")

    # timestats: alle 10 s (2 Ticks) -dump anhängen (kumulativ, keine Lücken)
    if [ $((n % 2)) -eq 0 ]; then
        {
            echo "=== tick=$n epoch=$now ==="
            dumpsys SurfaceFlinger --timestats -dump 2>/dev/null
        } >> "$TIMESTATS" 2>/dev/null
    fi

    # SurfaceFlinger-Latenz: optional, nur wenn Layer-Datei existiert
    sf0=; sf1=
    if [ -f "$SF_LAYER_FILE" ]; then
        sf_layer=$(read_one "$SF_LAYER_FILE")
        if [ -n "$sf_layer" ]; then
            sf_line=$(dumpsys SurfaceFlinger --latency "$sf_layer" 2>/dev/null | sed -n '2p')
            set -- $sf_line
            sf0=${1:-}; sf1=${2:-}
        fi
    fi

    # Notbremse: Akku ≥ 39,5 °C → einmal ALERT (Log + Notification)
    if [ "$ALERT_SENT" -eq 0 ] && [ -n "$b_tdc" ] && [ "$b_tdc" -ge "$BATT_ALERT_DC" ]; then
        ALERT_SENT=1
        echo "ALERT epoch=$now batt_temp_dc=$b_tdc (>=395) state=$state temp=$temp pol_max=$pol_max gold_cap=$gold_cap" >> "$FOOTER" 2>/dev/null
        cmd notification post -t "k6a-logger" -S bigtext \
            "ALERT: Akku ${b_tdc} dC — Session abbrechen" \
            "gov-logger: batt=${b_tdc} dC state=${state} t=${temp}" \
            >/dev/null 2>&1
    fi

    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$(date -u +%FT%TZ)" "$now" "$up" \
        "${state:-}" "${temp:-}" "${temp_peak:-}" \
        "${throttle_events:-}" "${spike_drops:-}" \
        "${gold_cap:-}" "${silver_cap:-}" "${policy_max:-}" \
        "${bt:-}" "${batt_latched:-}" \
        "${b_uA:-}" "${b_mV:-}" "${b_pct:-}" "${b_tdc:-}" \
        "${gpu_kHz:-}" "${gpu_busy:-}" \
        "${pol_max:-}" "${pol_cur:-}" "${pol_min:-}" "${daemons_live:-}" \
        "${vendor_sconfig:-}" "${vendor_cpu_limits_csv:-}" "${gpu_caps_csv:-}" \
        "${gpu_last_idx:-}" "${gpu_floor:-}" "${gpu_floor_last:-}" \
        "${bw_cur:-}" "${bw_min:-}" "${bw_max:-}" \
        "${g0:-}" "${g1:-}" "${g2:-}" "${g3:-}" \
        "${sil:-}" "${xo:-}" "${soc:-}" \
        "${sf0:-}" "${sf1:-}" >> "$OUT"

    n=$((n + 1))
    # Schlaf; unterbrochen durch SIGTERM → Footer trotzdem
    sleep "$INTERVAL_S" &
    wait $! 2>/dev/null
done

# ── Footer ────────────────────────────────────────────────────────────
{
    echo "end=$(date -u +%FT%TZ)"
    echo "end_epoch=$(date +%s)"
    echo "start_epoch=$START_EPOCH"
    echo "ticks=$n"
    echo "interval_s=$INTERVAL_S"
    echo "policy=$POLICY"
    echo "th_pid=${TH_PID:-} mi_pid=${MI_PID:-}"
    read_status
    echo "throttle_events_end=${throttle_events:-}"
    echo "spike_drops_end=${spike_drops:-}"
    echo "state_end=${state:-}"
    echo "temp_end=${temp:-}"
    echo "bt_end=${bt:-}"
    echo "vendor_sconfig_end=${vendor_sconfig:-}"
    echo "vendor_cpu_limits_end=${vendor_cpu_limits:-}"
    echo "alert_sent=$ALERT_SENT"
    echo "--- hist ---"
    read_one /sys/kernel/k6a_gov/hist
    echo ""
} > "$FOOTER" 2>&1

rm -f "$PIDFILE"
exit 0
