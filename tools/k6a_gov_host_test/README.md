# k6a_gov Host-Test

Testet `state_machine()`, `set_state_locked()`, `ramp_next_cap()` und `battery_guard_tick()`
auf dem PC, ohne Kernel. Die Logik liegt in `drivers/thermal/k6a_gov/k6a_gov_core.h`
(reines Header, kein I/O); `harness.c` inkludiert es direkt.

    tools/k6a_gov_host_test/run.sh                 # gegen drivers/thermal/k6a_gov/
    tools/k6a_gov_host_test/run.sh /pfad/k6a_gov.c

Voraussetzung: gcc. Szenarien: Einzelkern-Spitze (L4-Flapping), Aufheizen/Abkuehlen,
Profil off mit User-Schwellen, Battery-Latch, GAMING->L2-Dwell, Gold-Cap-Rampe,
Spike-Filter, Store-Validierung, L4-Peak-Backstop.

Neues Szenario: eine `sN_...()`-Funktion in `harness.c` schreiben und in `main()` aufrufen.
