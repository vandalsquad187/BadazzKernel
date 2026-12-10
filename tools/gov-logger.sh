#!/system/bin/sh
# gov-logger.sh — read-only CSV für k6a_gov / Akku / Zonen
# 25 min, 10 s, setsid-unabhängig; NICHTS an Sysfs schreiben.
# Start: su -c 'setsid nohup sh /data/adb/gov-logger.sh >/dev/null 2>&1 &'

DURATION_S=1500
INTERVAL_S=10
PIDFILE=/data/adb/gov-logger.pid
OUT=/data/adb/gov-logger.csv
FOOTER=/data/adb/gov-logger.footer.txt
START_EPOCH=$(date +%s)
TICKS=$((DURATION_S / INTERVAL_S))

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

# ── CSV Header ────────────────────────────────────────────────────────
# ts epoch uptime_s state temp temp_peak throttle_events spike_drops
# gold_cap silver_cap policy_max bt batt_latched
# batt_uA batt_mV batt_pct batt_temp_dc
# gpu_kHz gpu_busy_pct
# gold0..gold3_mC silver_mC xo_mC soc_mC
# sf_latency0 sf_latency1   (leer, wenn dumpsys nicht liefert)
{
    printf 'ts,epoch,uptime_s,state,temp,temp_peak,throttle_events,spike_drops,'
    printf 'gold_cap,silver_cap,policy_max,bt,batt_latched,'
    printf 'batt_uA,batt_mV,batt_pct,batt_temp_dc,'
    printf 'gpu_kHz,gpu_busy_pct,'
    printf 'gold0_mC,gold1_mC,gold2_mC,gold3_mC,silver_mC,xo_mC,soc_mC,'
    printf 'sf_l0,sf_l1\n'
} > "$OUT"

# ── Helfer: status-Felder per read+case (ein Open, keine Forks) ───────
read_status() {
    state=; temp=; temp_peak=; throttle_events=; spike_drops=
    gold_cap=; silver_cap=; policy_max=; bt=; batt_latched=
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
        esac
    done < /sys/kernel/k6a_gov/status
}

read_one() { # $1 = path → echo Wert oder leer
    read v < "$1" 2>/dev/null || v=
    printf '%s' "$v"
}

# ── Schleife ──────────────────────────────────────────────────────────
n=0
throttle_start=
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

    # Zonen (m°C)
    g0=; g1=; g2=; g3=; sil=; xo=; soc=
    [ -n "$G0" ]   && g0=$(read_one "$G0")
    [ -n "$G1" ]   && g1=$(read_one "$G1")
    [ -n "$G2" ]   && g2=$(read_one "$G2")
    [ -n "$G3" ]   && g3=$(read_one "$G3")
    [ -n "$SILVER" ] && sil=$(read_one "$SILVER")
    [ -n "$XO" ]   && xo=$(read_one "$XO")
    [ -n "$SOC" ]  && soc=$(read_one "$SOC")

    # SurfaceFlinger-Latenz alle 6. Tick (~60 s), best effort
    sf0=; sf1=
    if [ $((n % 6)) -eq 0 ]; then
        # --latency ohne Layer: refresh-Period; mit Name oft leer → best effort
        sf_line=$(dumpsys SurfaceFlinger --latency 2>/dev/null | sed -n '2p')
        # nur zwei Zahlen, falls Zeile "v1 v2 v3"
        set -- $sf_line
        sf0=${1:-}; sf1=${2:-}
    fi

    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$(date -u +%FT%TZ)" "$now" "$up" \
        "${state:-}" "${temp:-}" "${temp_peak:-}" \
        "${throttle_events:-}" "${spike_drops:-}" \
        "${gold_cap:-}" "${silver_cap:-}" "${policy_max:-}" \
        "${bt:-}" "${batt_latched:-}" \
        "${b_uA:-}" "${b_mV:-}" "${b_pct:-}" "${b_tdc:-}" \
        "${gpu_kHz:-}" "${gpu_busy:-}" \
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
    read_status
    echo "throttle_events_end=${throttle_events:-}"
    echo "spike_drops_end=${spike_drops:-}"
    echo "state_end=${state:-}"
    echo "temp_end=${temp:-}"
    echo "bt_end=${bt:-}"
    echo "--- hist ---"
    read_one /sys/kernel/k6a_gov/hist
    echo ""
} > "$FOOTER" 2>&1

rm -f "$PIDFILE"
exit 0
