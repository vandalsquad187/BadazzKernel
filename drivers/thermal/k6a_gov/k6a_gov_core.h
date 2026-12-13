/* SPDX-License-Identifier: GPL-2.0 */
/*
 * k6a_gov_core.h — pure governor logic (state machine, caps, guards).
 * No I/O: no kgsl/devfreq/power_supply/cpufreq calls. Included by
 * k6a_gov.c (kernel) and tools/k6a_gov_host_test/harness.c (host).
 *
 * Forward declarations for I/O helpers used by pure functions live
 * above (read_bat_temp, gpu_table_locked) — definitions stay in the
 * includer, same pattern as enforce_max_freq.
 */
#ifndef K6A_GOV_CORE_H
#define K6A_GOV_CORE_H

#define K6A_GOV_MAX_FREQS     32
#define K6A_HIST_N            16
#define K6A_RAMP_UP_TICKS     4   /* Ticks pro OPP-Schritt beim Loesen des Gold-Caps */
#ifndef K6A_L4_MARGIN
#define K6A_L4_MARGIN     3   /* K unter cd_l4_temp, bevor L4 verlassen wird */
#endif
#define K6A_SPIKE_K       15  /* Build460: max K/Tick (250 ms) Sprung, darueber = Spike (Realraempfe ~0.1-2 K/Tick) */
#define K6A_L4_BACKSTOP_TICKS 8 /* Build463: Roh-Peak >= cd_l4_temp in 8 aufeinanderfolgenden Ticks (2 s) erzwingt L4 trotz Klemmen */

enum k6a_state { K6A_OFF=0, K6A_GAMING=1, K6A_CD_L2=2, K6A_CD_L3=3, K6A_CD_L4=4 };
enum k6a_tsrc { K6A_TSRC_NONE=0, K6A_TSRC_GOLD, K6A_TSRC_SILVER, K6A_TSRC_XO, K6A_TSRC_SOC, K6A_TSRC_ZONE0 };
enum k6a_profile { K6A_PROFILE_OFF=0, K6A_PROFILE_GAMING=1, K6A_PROFILE_BATTERY=2, K6A_PROFILE_BADAZZ=3, K6A_PROFILE_CUSTOM=4, K6A_PROFILE_BADAZZ_SAFE=5 };
#define K6A_PROFILE_MAX K6A_PROFILE_BADAZZ_SAFE

struct k6a_hist_entry {
    u64 ts_ms;
    s32 temp;
    u8 from, to;
};

struct k6a_gov {
    struct kobject *kobj;
    struct mutex lock;
    enum k6a_state state;
    u32 temp_celsius;
    u32 temp_peak;
    u8 temp_src;
    bool temp_valid;
    bool temp_warned;
    u32 invalid_ticks;     /* Build454: aufeinanderfolgende Ticks ohne Temp-Quelle */
    s32 temp_smooth;       /* Build460: gefilterte Referenz fuer den Spike-Filter, 0 = unset */
    u32 spike_drops;       /* Build460: geclampte Spike-Ticks (Telemetrie) */
    s32 tz_prev[4];        /* Build463: Vortick-Werte der 4 Gold-Zonen (Konsens-Gate) */
    s32 tsrc_prev;         /* Build463: Vortick-Wert der Fallback-Quelle (Konsens-Gate) */
    u32 temp_peak_raw;     /* Build463: Peak vor dem Spike-Filter (L4-Peak-Backstop) */
    u32 l4_back_cnt;       /* Build463: aufeinanderfolgende Roh-Peak-Ticks >= cd_l4_temp */
    bool cd_ladder;        /* Build461: Feinleiter (piecewise l2g->l3g->l4g), default an */
    u32 profile;
    bool thresholds_user;
    char vendor_sconfig[16];
    char vendor_cpu_limits[64];
    pid_t game_pid;
    u64 ticks;
    struct task_struct *kthread;
    bool enabled;
    bool legacy_mode;
    bool battery_guard;
    u32 battery_guard_temp;
    u32 poll_ms;
    u32 poll_adaptive;
    bool slow_poll;
    s32 slow_base;

    u32 cd_l2_temp, cd_l3_temp, cd_l4_temp, cd_recover;
    u32 cd_l2_gold_max, cd_l3_gold_max, cd_l4_gold_max;
    u32 cd_l2_silver_max, cd_l3_silver_max, cd_l4_silver_max; /* Build460: Silver-Caps, 0 = aus */
    u32 silver_cap_now;    /* Build460: aktuell angewendeter Silver-Cap, 0 = keiner */
    u32 silver_enforced_max;
    u32 cd_l2_gpu_max, cd_l3_gpu_max, cd_l4_gpu_max;
    u32 cd_l2_bw_gpubw, cd_l3_bw_gpubw, cd_l4_bw_gpubw;
    u32 cd_l2_bw_llcc, cd_l3_bw_llcc, cd_l4_bw_llcc;
    s32 gpu_last_idx;
    s32 gpu_cap_saved_max;   /* user max_pwrlevel vor dem ersten Cap, -1 = keiner aktiv */
    u32 gpu_floor;
    s32 gpu_floor_last;
    s32 gpu_floor_saved_min;
    s32 gpu_live_max;      /* Build446: 1-Tick-Snapshot des kgsl max_idx, -1 = unbekannt */
    s32 gpu_live_min;      /* Build446: 1-Tick-Snapshot des kgsl min_idx, -1 = unbekannt */
    u32 bw_last_gpubw, bw_last_llcc;
    u32 hysteresis_fast, hysteresis_normal;
    s32 batt_temp_c;
    u32 bt_live;

    u64 state_ts;
    u64 state_ms[5];       /* abgeschlossene Verweilzeit pro State (ms) */
    u64 res_start_ms;      /* Beginn des Residency-Fensters (Init / stats_reset) */
    u64 entry_since;
    u64 throttle_events;

    struct k6a_hist_entry hist[K6A_HIST_N];
    u8 hist_pos, hist_len;

    struct thermal_cooling_device *cooling_dev;
    struct notifier_block cpufreq_nb;

    u32 gold_freqs[K6A_GOV_MAX_FREQS];
    u32 gold_num;
    int gold_cpu;
    u32 enforced_max;
    u32 cap_now;           /* aktuell angewendeter (gerampter) Gold-Cap, 0 = keiner */
    u32 ramp_up_wait;
    cpumask_t gold_mask;
    bool batt_latched;

    /* Build441: GPU-OPP-Tabelle cachen — die Frequenzen sind statisch,
     * pro Tick reicht der Index-Readback (kgsl_k6a_get_idx). */
    u32 gpu_freqs[K6A_GOV_MAX_FREQS];
    u32 gpu_num;

    /* Build441: psy-Handle cachen statt power_supply_get_by_name pro Tick */
    struct power_supply *bat_psy;

    struct thermal_zone_device *tz_gold[4];
    struct thermal_zone_device *tz_silver;
    struct thermal_zone_device *tz_xo;
    struct thermal_zone_device *tz_soc;
    struct thermal_zone_device *tz_zone0;
    struct thermal_zone_device *tz_quiet;  /* Build460: quiet_therm-Telemetrie (zone74) */

    u32 build_hash;

    struct delayed_work freq_init_work;
    int freq_init_retries;
    bool freq_init_warned;
    bool zone_init_logged; /* Build454: Zonen-Spiegel einmalig ins Log */
};

static struct k6a_gov *gov;

/* Fwd — definitions live in k6a_gov.c (I/O) / harness.c (host stubs) */
static int read_bat_temp(int *celsius);
static u32 gpu_table_locked(void);
static void gov_wake(void);

struct k6a_profile_def {
    u32 cd_l2_temp, cd_l3_temp, cd_l4_temp, cd_recover;
    u32 cd_l2_gold_max, cd_l3_gold_max, cd_l4_gold_max;
    u32 cd_l2_gpu_max, cd_l3_gpu_max, cd_l4_gpu_max;   /* 0 = disabled */
    u32 cd_l2_bw_gpubw, cd_l3_bw_gpubw, cd_l4_bw_gpubw;
    u32 cd_l2_bw_llcc, cd_l3_bw_llcc, cd_l4_bw_llcc;
};

static const struct k6a_profile_def profiles[] = {
    [K6A_PROFILE_OFF]        = { 0,0,0,0,   0,0,0,   0,0,0,   0,0,0,   0,0,0 },
    [K6A_PROFILE_GAMING]     = { 96,99,102,93,   1708800,1209600,1094400,
                                 800000000,565000000,430000000,
                                 4000,3000,1500,   0,4000,3000 },
    [K6A_PROFILE_BATTERY]    = { 70,75,80,65,   1400000,1200000,1000000,
                                 585000000,430000000,305000000,
                                 1500,1000,500,   0,3000,2000 },
    [K6A_PROFILE_BADAZZ]     = { 85,90,95,80,   1800000,1600000,1400000,
                                 650000000,430000000,355000000,
                                 2500,2000,1500,   0,5000,4000 },
    [K6A_PROFILE_CUSTOM]     = { 0,0,0,0,       0,0,0,   0,0,0,   0,0,0,   0,0,0 },
    [K6A_PROFILE_BADAZZ_SAFE]= { 82,87,92,78,   1555200,1200000,1000000,
                                 585000000,430000000,305000000,
                                 2000,1500,1000,   0,4000,3000 },
};

/* Naechster Gold-Cap Richtung Ziel (0 = kein Cap). Runter: ein OPP pro Tick,
 * hoch: ein OPP alle K6A_RAMP_UP_TICKS Ticks, L4 und fehlende Tabelle sofort.
 * Caller haelt gov->lock. */
static u32 ramp_next_cap(u32 cur, u32 target) {
    u32 top = 0, cur_f, tgt_f, step = 0, f, i;

    if (!gov->gold_num || gov->state == K6A_CD_L4 || cur == target) {
        gov->ramp_up_wait = 0;
        return target;
    }
    for (i = 0; i < gov->gold_num; i++)
        if (gov->gold_freqs[i] > top) top = gov->gold_freqs[i];
    cur_f = cur ? cur : top;
    tgt_f = target ? target : top;
    if (cur_f == tgt_f) {
        gov->ramp_up_wait = 0;
        return target;
    }

    if (cur_f > tgt_f) {                 /* anziehen: naechst niedrigerer OPP, nicht unter Ziel */
        gov->ramp_up_wait = 0;
        for (i = 0; i < gov->gold_num; i++) {
            f = gov->gold_freqs[i];
            if (f < cur_f && f > step) step = f;
        }
        if (!step || step < tgt_f) step = tgt_f;
    } else {                             /* loesen: langsam hoch */
        if (gov->ramp_up_wait) {
            gov->ramp_up_wait--;
            return cur;
        }
        gov->ramp_up_wait = K6A_RAMP_UP_TICKS - 1;
        for (i = 0; i < gov->gold_num; i++) {
            f = gov->gold_freqs[i];
            if (f > cur_f && (!step || f < step)) step = f;
        }
        if (!step || step > tgt_f) step = tgt_f;
    }
    return (!target && step >= top) ? 0 : step;
}

/* ── Throttle History (KB7) ──────────────────────────────────────── */
/* caller must hold gov->lock */
static void k6a_hist_push(enum k6a_state from) {
    struct k6a_hist_entry *e = &gov->hist[gov->hist_pos];
    e->ts_ms = ktime_to_ms(ktime_get());
    e->temp = (s32)gov->temp_celsius;
    e->from = (u8)from;
    e->to = (u8)gov->state;
    gov->hist_pos = (gov->hist_pos + 1) % K6A_HIST_N;
    if (gov->hist_len < K6A_HIST_N) gov->hist_len++;
}

/* single entry point for every state transition */
static void set_state_locked(enum k6a_state ns) {
    enum k6a_state from = gov->state;
    u64 now;
    if (ns == from) return;
    now = ktime_to_ms(ktime_get());
    if ((unsigned int)from < ARRAY_SIZE(gov->state_ms))
        gov->state_ms[from] += now - max_t(u64, gov->state_ts, gov->res_start_ms);
    gov->state = ns;
    gov->state_ts = now;
    gov->entry_since = 0;
    k6a_hist_push(from);
    trace_k6a_state((unsigned int)from, (unsigned int)ns, (s32)gov->temp_celsius);
}

/* ── State Machine ───────────────────────────────────────────────── */
/* Escalation first (safety), always immediate. De-escalation is always
 * gated by hysteresis_normal; entering CD_L2 from GAMING needs
 * hysteresis_fast sustained, entering CD_L3 from GAMING never waits.
 * The old per-tick delta chose the dwell and made a ~770 ms noise
 * period flip between fast and normal. */
static void state_machine(void) {
    u64 now = ktime_to_ms(ktime_get());
    u32 dwell_in = gov->hysteresis_fast;
    u32 dwell_out = gov->hysteresis_normal;
    u32 t = gov->temp_celsius;
    u32 tp = gov->temp_peak ? gov->temp_peak : t;

    if (gov->profile == K6A_PROFILE_OFF) {
        /* Profil "off": Governor inaktiv, egal was thresholds_user sagt */
        set_state_locked(K6A_OFF);
        gov->entry_since = 0;
        gov->l4_back_cnt = 0;
        return;
    }

    if (gov->state == K6A_OFF && gov->enabled &&
        gov->profile != K6A_PROFILE_OFF) {
        set_state_locked(K6A_GAMING);
        pr_info("Build345: OFF -> GAMING\n");
    }

    if (!gov->cd_l2_temp || !gov->cd_l3_temp || !gov->cd_l4_temp)
        goto done;

    if (gov->state < K6A_CD_L4 && tp >= gov->cd_l4_temp) {
        set_state_locked(K6A_CD_L4);
        gov->throttle_events++;
        pr_warn("Build347: escalate -> L4 @%u (peak)\n", tp);
        goto done;
    }
    if (gov->state == K6A_CD_L2 && t >= gov->cd_l3_temp) {
        set_state_locked(K6A_CD_L3);
        gov->throttle_events++;
        pr_warn("Build345: escalate L2 -> L3 @%u\n", t);
        goto done;
    }

    /* Build463: L4-Peak-Backstop — der gefilterte tp kann durch die
     * Klemmen (und das eingefrorene smooth) unterhalb von cd_l4_temp
     * kleben bleiben; ein Roh-Peak, der die L4-Schwelle in
     * K6A_L4_BACKSTOP_TICKS aufeinanderfolgenden Ticks haelt, erzwingt
     * L4 trotzdem (2 s Latenz, Ein-Tick-Ausreisser zaehlen nicht). */
    if (gov->state < K6A_CD_L4 &&
        gov->temp_peak_raw >= gov->cd_l4_temp) {
        if (++gov->l4_back_cnt >= K6A_L4_BACKSTOP_TICKS) {
            set_state_locked(K6A_CD_L4);
            gov->throttle_events++;
            gov->l4_back_cnt = 0;
            pr_warn("Build463: L4 peak-backstop @%u (raw >= %u, %u ticks)\n",
                    gov->temp_peak_raw, gov->cd_l4_temp,
                    K6A_L4_BACKSTOP_TICKS);
            goto done;
        }
    } else {
        gov->l4_back_cnt = 0;
    }

    switch (gov->state) {
    case K6A_CD_L4:
        /* Rueckstufung nur, wenn auch die Spitze klar unter der L4-Schwelle liegt,
         * sonst eskaliert der naechste Tick sofort wieder. Build463: der Roh-Peak
         * zaehlt mit — sonst flaegt die Backstop-Eskalation beim naechsten
         * Exit sofort wieder hoch, solange die heiße Zone noch druebersteht. */
        if (t < gov->cd_l3_temp &&
            tp + K6A_L4_MARGIN < gov->cd_l4_temp &&
            gov->temp_peak_raw + K6A_L4_MARGIN < gov->cd_l4_temp &&
            (now - gov->state_ts) >= dwell_out)
            set_state_locked(K6A_CD_L3);
        break;
    case K6A_CD_L3:
        if (t < gov->cd_l2_temp && (now - gov->state_ts) >= dwell_out)
            set_state_locked(K6A_CD_L2);
        break;
    case K6A_CD_L2:
        if (t <= gov->cd_recover && !gov->batt_latched &&
            (now - gov->state_ts) >= dwell_out)
            set_state_locked(K6A_GAMING);
        break;
    case K6A_GAMING:
        if (t >= gov->cd_l3_temp) {
            set_state_locked(K6A_CD_L3);
            gov->throttle_events++;
            pr_warn("Build347: enter CD_L3 @%u without dwell\n", t);
            break;
        }
        if (t >= gov->cd_l2_temp) {
            if (!gov->entry_since) {
                gov->entry_since = now;
            } else if ((now - gov->entry_since) >= dwell_in) {
                set_state_locked(K6A_CD_L2);
                gov->throttle_events++;
            }
        } else {
            gov->entry_since = 0;
        }
        break;
    default:
        break;
    }
done:
    return;
}

#define K6A_W_NONE    0
#define K6A_W_RELEASE 1
#define K6A_W_APPLY   2

struct k6a_gpu_work {
    int action;
    int target;      /* APPLY: pwrlevel-Index */
    bool save_live;  /* APPLY: User-Level erst im Commit-Readback merken */
    s32 ref;         /* Log-Arg: Cap-/Floor-Hz */
};
struct k6a_gpu_res {
    int ok;          /* 1 = I/O ok oder nichts zu tun */
    bool live_have;  /* Commit-Readback gelungen */
    u32 live_cur, live_max, live_min;
    bool save_have;
    u32 save_idx;
};
struct k6a_bw_work { int gpubw, llcc; };   /* <0 = nichts tun */
struct k6a_bw_res  { int ok_gpubw, ok_llcc; };
struct k6a_limits_work {
    struct k6a_gpu_work gpu;
    struct k6a_gpu_work floor;
    struct k6a_bw_work bw;
    bool any;
};
struct k6a_limits_res {
    struct k6a_gpu_res gpu;
    struct k6a_gpu_res floor;
    struct k6a_bw_res bw;
};

static u32 get_cd_gpu_cap(void) {
    switch (gov->state) {
    case K6A_CD_L2: return gov->cd_l2_gpu_max;
    case K6A_CD_L3: return gov->cd_l3_gpu_max;
    case K6A_CD_L4: return gov->cd_l4_gpu_max;
    default: return 0;
    }
}

/* GPU-Cap-Plan — caller haelt gov->lock, schreibt nichts */
static void gpu_cap_plan(struct k6a_gpu_work *w) {
    u32 cap, n;
    int i, best = -1, user_max;

    w->action = K6A_W_NONE;
    w->target = 0;
    w->save_live = false;
    w->ref = 0;
    if (!gov->enabled || !gov->legacy_mode) { w->action = K6A_W_RELEASE; return; }
    cap = get_cd_gpu_cap();
    if (!cap) { w->action = K6A_W_RELEASE; return; }

    n = gpu_table_locked();
    if (!n) return;   /* Tabelle fehlt: nichts planbar, naechster Tick erneut */
    for (i = 0; i < (int)n; i++)
        if (gov->gpu_freqs[i] <= cap &&
            (best < 0 || gov->gpu_freqs[i] > gov->gpu_freqs[best]))
            best = i;
    if (best < 0) best = (int)n - 1;   /* nothing fits: lowest level */

    /* Max-Level des Users: solange wir cappen, der gemerkte Wert,
     * sonst der 1-Tick-Snapshot vom letzten Commit (Build446 statt des
     * Live-Reads unter dem Lock; erster Tick nach Boot liest im Commit). */
    user_max = gov->gpu_last_idx >= 0 ? gov->gpu_cap_saved_max : gov->gpu_live_max;

    if (user_max >= best) {   /* user max already at or below our cap */
        w->action = K6A_W_RELEASE;
        return;
    }
    if (best == gov->gpu_last_idx) {
        /* Cap steht: unsere Grenze oder eine strengere (z. B. opp_notify) */
        if (gov->gpu_live_max >= best)
            return;
        pr_info_ratelimited("Build446: gpu cap idx %d was lowered externally (live_max=%d), re-applying\n",
                            best, gov->gpu_live_max);
    } else if (gov->gpu_last_idx < 0) {
        w->save_live = true;   /* vor dem ersten Cap merken (Commit-Readback) */
    }
    w->action = K6A_W_APPLY;
    w->target = best;
    w->ref = (s32)cap;
}

/* GPU-Floor-Plan — caller haelt gov->lock, schreibt nichts */
static void gpu_floor_plan(struct k6a_gpu_work *w) {
    u32 n;
    int i, best = -1, user_min;

    w->action = K6A_W_NONE;
    w->target = 0;
    w->save_live = false;
    w->ref = 0;
    if (!gov->enabled || !gov->legacy_mode ||
        gov->state != K6A_GAMING || !gov->gpu_floor) {
        w->action = K6A_W_RELEASE;
        return;
    }

    n = gpu_table_locked();
    if (!n) return;
    for (i = (int)n - 1; i >= 0; i--)
        if (gov->gpu_freqs[i] >= gov->gpu_floor) { best = i; break; }
    if (best < 0) best = 0;   /* floor above the whole table: top level */

    user_min = gov->gpu_floor_last >= 0 ? gov->gpu_floor_saved_min : gov->gpu_live_min;

    if (user_min <= best) {   /* user min already covers this */
        w->action = K6A_W_RELEASE;
        return;
    }
    if (best == gov->gpu_floor_last) {
        /* Floor steht: unsere Grenze oder eine strengere */
        if (gov->gpu_live_min <= best)
            return;
        pr_info_ratelimited("Build446: gpu floor idx %d was loosened externally (live_min=%d), re-applying\n",
                            best, gov->gpu_live_min);
    } else if (gov->gpu_floor_last < 0) {
        w->save_live = true;   /* vor dem ersten Pin merken (Commit-Readback) */
    }
    w->action = K6A_W_APPLY;
    w->target = best;
    w->ref = (s32)gov->gpu_floor;
}

static void get_cd_bw_floors(u32 *gpubw, u32 *llcc) {
    switch (gov->state) {
    case K6A_CD_L2:
        *gpubw = gov->cd_l2_bw_gpubw;
        *llcc = gov->cd_l2_bw_llcc;
        break;
    case K6A_CD_L3:
        *gpubw = gov->cd_l3_bw_gpubw;
        *llcc = gov->cd_l3_bw_llcc;
        break;
    case K6A_CD_L4:
        *gpubw = gov->cd_l4_bw_gpubw;
        *llcc = gov->cd_l4_bw_llcc;
        break;
    default:
        *gpubw = 0;
        *llcc = 0;
        break;
    }
}

/* BW-Floors-Plan — caller haelt gov->lock, schreibt nichts */
static void bw_floors_plan(struct k6a_bw_work *w) {
    u32 gpubw, llcc;

    w->gpubw = -1;
    w->llcc = -1;
    if (!gov->enabled || !gov->legacy_mode) {
        w->gpubw = 0;
        w->llcc = 0;
        return;
    }
    get_cd_bw_floors(&gpubw, &llcc);
    if (gpubw != gov->bw_last_gpubw) w->gpubw = (int)gpubw;
    if (llcc != gov->bw_last_llcc) w->llcc = (int)llcc;
}

/* ── Battery Guard ─────────────────────────────────────────────── */

/* caller holds gov->lock */
static void battery_guard_apply(int bt_ok, int bt) {
    if (!bt_ok) {
        if (!gov->battery_guard)
            gov->batt_temp_c = -1;
        return;
    }

    gov->batt_temp_c = bt;
    if (!gov->bt_live) {
        gov->bt_live = 1;
        pr_info("Build434: bt live %dC guard=%u\n", bt, gov->battery_guard);
    }
    if (!gov->battery_guard) {
        gov->batt_latched = false;
        return;
    }
    if (bt >= (int)gov->battery_guard_temp)
        gov->batt_latched = true;
    else if (bt < (int)gov->battery_guard_temp - 5)
        gov->batt_latched = false;

    if (gov->batt_latched && gov->state == K6A_GAMING) {
        set_state_locked(K6A_CD_L2);
        gov->throttle_events++;
        pr_warn_ratelimited("Build434: battery guard %dC -> CD_L2\n", bt);
    }
}

static void battery_guard_tick(void) {
    int bt = 0;
    int ok = read_bat_temp(&bt) == 0;   /* Build435: unsequenced-UB vermeiden — Write(bt) und Read(bt) in einem Ausdruck liess gcc das Arg-Reihenfolge frei waelhlen (CI-S4-Fail: bt war Garbage) */

    battery_guard_apply(ok, bt);
}

/* Build454: Sensor-Tod = Eskalations-fail-open — die State Machine haelt den
 * letzten State, und war das GAMING, kann kein CD-Einstieg mehr feuern waehrend
 * das Geraet heizt. Nach 10 aufeinanderfolgenden invalid Ticks (2,5 s bei
 * poll_ms=250) wird deshalb CD_L2 erzwungen; nur der ungedrosselte GAMING-Fall
 * ist gefaehrlich, ein gehaltener CD_L2/L3/L4 ist schon konservativ. Recovery
 * ist automatisch: sobald eine Quelle wieder liefert, nimmt die State Machine
 * den CD_L2-Zustand normal auf. Caller haelt gov->lock. */
static void sensor_failsafe_tick(void) {
    gov->invalid_ticks++;
    gov->l4_back_cnt = 0;   /* Build463: kein Zaehlerstand ueber einen Sensor-Ausfall */
    if (gov->invalid_ticks < 10 || gov->state != K6A_GAMING) return;
    pr_warn("Build454: sensor fail-safe after %u invalid ticks, forcing CD_L2\n",
            gov->invalid_ticks);
    set_state_locked(K6A_CD_L2);
}

/* Build462: Spike-Filter als Helper — Refactor des Inline-Blocks aus
 * gov_thread (Build460-Logik), Build463 mit Konsens-Gate. Zwei Klemmen
 * (Tick-Rate gegen die gefilterte Referenz, Zonen-Spread gegen den
 * 2nd-highest) plus die smooth-Aktualisierung: aufwaerts nur bei
 * Konsens (alle lebenden Gold-Zonen steigen gemeinsam, aus read_temp()),
 * abwaerts und beim Bootstrap (smooth==0) immer. Ohne Konsens friert
 * die Referenz ein — die +15-K-Klemme absorbiert einen anhaltend
 * falsch-hohen Wert dauerhaft (Bias eingefroren statt mitgetrackt,
 * docs/k6a_gov_rules.md). Liefert 1, wenn eine Klemme zuschlug,
 * 0 bei unberuehrten realen Anstiegen. */
static int k6a_spike_filter(int *t, int *t_peak, s32 *smooth, bool consensus)
{
    int spike = 0;

    /* Build460: Spike-Filter vor der Zustandsentscheidung. Ein
     * Lesefehler einer Zone mit plausibel positivem Wert liess
     * sonst tp (= Max aller 4 Gold-Zonen) L4 sofort ausloesen
     * (state_machine: tp >= cd_l4_temp). Zwei Klemmen:
     * (a) Tick-Rate gegen die gefilterte Referenz,
     * (b) Zonen-Spread gegen den 2nd-highest (Ein-Ausreisser
     * unterm Max). Keine Latenz fuer reale Anstiege: alle
     * Zonen steigen gemeinsam (< 15 K/Tick Spread) = Konsens. */
    if (*smooth > 0 &&
        *t > *smooth + K6A_SPIKE_K) {
        *t = *smooth + K6A_SPIKE_K;
        spike = 1;
    }
    if (*t > 0 && *t_peak > *t + K6A_SPIKE_K) {
        *t_peak = *t + K6A_SPIKE_K;
        spike = 1;
    }
    if (*smooth <= 0 || *t <= *smooth || consensus)
        *smooth = *t;
    return spike;
}

static ssize_t cd_ladder_store(struct kobject *k, struct kobj_attribute *a, const char *b, size_t c) {
    unsigned long v;
    if (kstrtoul(b, 10, &v)) return -EINVAL;
    if (v > 1) return -EINVAL;
    mutex_lock(&gov->lock);
    gov->cd_ladder = (v != 0);
    mutex_unlock(&gov->lock);
    gov_wake();
    return c;
}

static ssize_t cd_silver_caps_store(struct kobject *k, struct kobj_attribute *a, const char *b, size_t c) {
    u32 s2, s3, s4;
    if (sscanf(b, "%u %u %u", &s2, &s3, &s4) != 3) return -EINVAL;
    if (s2 > 2000000000 || s3 > 2000000000 || s4 > 2000000000)
        return -EINVAL;
    if ((s2 || s3 || s4) && (!s2 || !s3 || !s4))
        return -EINVAL;
    if (s2 < s3 || s3 < s4)
        return -EINVAL;
    mutex_lock(&gov->lock);
    gov->cd_l2_silver_max = s2; gov->cd_l3_silver_max = s3; gov->cd_l4_silver_max = s4;
    mutex_unlock(&gov->lock);
    gov_wake();
    return c;
}

#endif /* K6A_GOV_CORE_H */
