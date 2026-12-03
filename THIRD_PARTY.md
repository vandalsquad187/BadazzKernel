# Third-party components

Stand: 2026-12-03, geprüft gegen `main @ a10c1134a867`. Prüfmethode für die
Tabellen: **git-blob-sha-Gleichheit** gegen den jeweiligen Upstream (nicht nur
Inhaltsvergleich) — bei Änderung eines Pins sha256 neu ausrechnen und hier
nachtragen.

## 1. `anykernel/` — osm0sis/AnyKernel3

- Quelle: <https://github.com/osm0sis/AnyKernel3>
- **Snapshot: `dca9dc370838d919d56c1f59ec78b27a14a72c68`** (2026-02-25,
  „tools: update magisk utils to v30.7(30700) stable")
- Beweis: alle acht Dateien unter `anykernel/tools/` sind byte-identisch
  (git-blob-sha) mit `dca9dc3:tools/<datei>`; geprüft über die vollständige
  AK3-Historie (548 Commits). **Keine lokalen Änderungen** an den acht Dateien.
- Lizenz: `anykernel/LICENSE` (wörtlich aus Upstream `41f04bd:LICENSE`,
  11630 B, sha256 `df6f65da47d459fdf2a2ef0eadb34f37d838befc91352b64a84f35507bea95cd`)
  — „AnyKernel3 (AK3), and AnyKernel2/AnyKernel 2.0 (AK2) Scripts License",
  Copyright (c) 2019 Chris Renshaw (osm0sis @ xda-developers), BSD-artig.

| Datei | sha256 | Bytes | Stand vs. Upstream `41f04bd` (2026-10-27) |
|---|---|---:|---|
| `ak3-core.sh` | `1d6753c4dd59ab31a7352a720daaa4b725f7b028b0d1ae20837f5b86dce8db65` | 34379 | abweichend — Upstream weiterentwickelt (zuletzt geändert in `63c886e`, 2026-02-08, u. a. `vendor_ramdisk`/`unpack_vendorrd`) |
| `busybox` | `66436dc1e97d22886ed2d35bd69a9cb82bb0fdba4e4267c5184cee1d39a2f5f4` | 1399484 | identisch |
| `fec` | `93e567ffbdfb5be127bfaa87c803d1d3189cc0a88a3c50034927ca00fec663a8` | 112836 | identisch |
| `httools_static` | `14452e76ac06ea982a8ec597eeca96c91fe20fce12a784de547cd763d508b33f` | 497540 | identisch |
| `lptools_static` | `28f288a0312fecbab4422d3d425d9c973591f92400036a19d9536f7f22299d67` | 430756 | identisch |
| `magiskboot` | `0b19472b291ce9033c29a83155ff4c1b18be9d1d17d901d63e50f57436378762` | 751684 | abweichend — Upstream hat Magisk-Utils nach v30.7 aktualisiert (`f13d59e4…`) |
| `magiskpolicy` | `e5fafc1fa9486950ce9ba476f5723754d260014515ced72b4560238e6c560f3a` | 256104 | abweichend — dasselbe Update (`71f37252…`) |
| `snapshotupdater_static` | `80114a51ed79f4f96d0fc6d6e002496c7c11b7e4308293a0c618392cb0e6168c` | 1718412 | identisch |

Anmerkung `ak3-core.sh`: der sichtbare Diff gegen `41f04bd` (+82/−132 Zeilen)
ist **Upstream-Weiterentwicklung**, keine lokale Anpassung — der Blob ist
identisch mit dem Upstream-Stand vom Snapshot-Datum.

Quellen der prebuilt-Tools (Upstream-Link je Tool; sha256 siehe Tabelle):

- `busybox` — GPLv2, Quelle: <https://git.busybox.net/busybox/>
- `magiskboot` — GPLv3, Quelle: <https://github.com/topjohnwu/Magisk>

Zusätzlich laufen `NOMOUNT_REF` und der KernelSU-Next-Pin in `build-info.txt`
jedes Flash-ZIPs und im Release-Body mit — zu jedem ZIP ist der exakte
Quellstand damit auffindbar.

## 2. `fs/nomount` — maxsteeel/nomount (nur zur Build-Zeit, nicht committet)

- Quelle: <https://github.com/maxsteeel/nomount>
- **Pin: `8f05de794901a637e554c6566866be893748df69`** (2026-11-10) —
  `NOMOUNT_REF` in `scripts/prepare-tree.sh` (Gegenstelle des Pin-Drift-Guards).
- Einbindung: der NoMount-Block in `scripts/prepare-tree.sh` lädt
  `kernel/setup.sh` herunter, prüft sie mit `sha256sum -c` gegen die im
  Skript stehende Konstante `NOMOUNT_SETUP_SHA256` und führt sie erst danach
  aus (kein `curl | bash`). Das Skript klont nach
  `NoMount/` und legt den Symlink `fs/nomount → NoMount/kernel/src` an
  (deshalb fehlt `fs/nomount` im Baum; die `obj-$(CONFIG_NOMOUNT) += nomount/`-Zeile
  in `fs/Makefile` und die `source "fs/nomount/Kconfig"`-Zeile in `fs/Kconfig`
  sind dagegen im Repo gesetzt und werden von `setup.sh` idempotent
  wiedergefunden).
- Lizenz: `kernel/LICENSE` = **GPLv2** (18092 B,
  sha256 `8177f97513213526df2cf6184d8ff986c675afb514d4e68a404010521b880643`);
  Root-`LICENSE` des Upstreams = GPLv3 (35149 B,
  sha256 `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`).

| Datei (Upstream, Pin-Stand) | sha256 | Bytes |
|---|---|---:|
| `kernel/setup.sh` | `d87fa9eec2b5b886a1d77f3cc28b04d4e8b466dcbe5408764f14663387ab3838` | 3311 |
| `kernel/src/nomount.c` | `08e808b193677edc459dfd3f9830a7ad377f97a9ce15f528c9d6f47df97042f9` | 82093 |
| `kernel/src/nomount.h` | `652140b2a12ae35041c520649be6dddb94bae132f0cb024bc276772afe21f21a` | 16209 |
| `kernel/src/Kconfig` | `1df7ad3589a282128f797f7a46b28aee315d080550aae26b681a898f11c7abc7` | 234 |
| `kernel/src/Makefile` | `1191fe9ef8e2f3549419fd90a118fbe3d11fc02a04b6353bae0e81be27e03e62` | 839 |
| `kernel/LICENSE` | `8177f97513213526df2cf6184d8ff986c675afb514d4e68a404010521b880643` | 18092 |

## 3. `KernelSU-Next/` — Submodul

- Quelle: <https://github.com/vandalsquad187/KernelSU-Next>
- **Pin: `507203ee5ad63e8da25f266fb8fa4dc48010b389`** (gitlink, AGENTS
  „Working Agreements"). In den Flash-Images als gebauter Kernel enthalten.
- Lizenz: GPLv3 (35149 B, sha256
  `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`).
