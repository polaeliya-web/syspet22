# DESIGN.md: our five design choices

> Decide these as a team **before** writing code, then update them as you learn.
> Git keeps the history of this file, so change it, don't rewrite it at the end.
> Everything marked ✏️ must be filled in with **your** data and **your** words.

## A. Log format

One CSV line every `INTERVAL` seconds in `history.csv`, with a header:

```
ts,time,cpu_pct,load1,mem_pct,disk_free_pct,rx_kbs,tx_kbs,temp_c,zombies,mood
1797861854,2026-12-21 14:04:14,0.2,0.00,2.2,87.3,2.4,0.1,NA,0,happy
```

| Field | Meaning | Source |
|-------|---------|--------|
| `ts` | Unix time (seconds) | `date +%s` |
| `time` | readable local time | `date '+%F %T'` |
| `cpu_pct` | CPU busy % since the last line | `/proc/stat` (two samples) |
| `load1` | 1-minute load average | `/proc/loadavg` |
| `mem_pct` | memory used % = (MemTotal − MemAvailable) / MemTotal | `/proc/meminfo` |
| `disk_free_pct` | free % of the root filesystem | `df -P` |
| `rx_kbs`, `tx_kbs` | network in/out KB/s (all interfaces except `lo`) | `/proc/net/dev` |
| `temp_c` | hottest sensor °C, `NA` if none | `/sys/class/thermal`, `/sys/class/hwmon` |
| `zombies` | number of zombie processes (extra metric) | state `Z` in `/proc/*/stat` |
| `mood` | the mood decided for this line | collector |

Alerts go to `alerts.log`, one per line: `ts|time|LEVEL|source|message`
(`LEVEL` is `INFO`, `WARN` or `ALERT`).

✏️ Why CSV and not JSON Lines: _..._

## B. Thresholds (from our stress diary)

✏️ Fill this table from `tools/suggest-thresholds.sh` and `evidence/stress-diary/`.
Then put the same numbers in `config/syspet.conf`.

| Setting | Our idle value | Our stress value | Chosen | Why |
|---------|---------------|------------------|--------|-----|
| `CPU_TIRED` | ✏️ e.g. p95 = 9% | ✏️ 100% | ✏️ 70 | ✏️ |
| `LOAD_TIRED` (per core) | ✏️ | ✏️ | ✏️ | ✏️ |
| `DISK_FREE_MIN` | ✏️ | ✏️ (after `fallocate`) | ✏️ | ✏️ |
| `TEMP_HOT` / `ZOMBIE_MAX` | ✏️ | ✏️ | ✏️ | ✏️ |
| `SLEEP_CPU` / `SLEEP_SECONDS` | ✏️ | | ✏️ | ✏️ |
| `MEM_HIGH` (brain) | ✏️ | ✏️ (many tabs) | ✏️ | ✏️ |

## C. Personality

✏️ Register Hanfy with the TA: a pharaoh is one of the brief's examples, and creatures are first come, first served.

- **Name:** Hanfy
- **What he is:** a little pharaoh who rules the kingdom inside the computer. He wears
  the striped royal headdress with the cobra on his forehead and the royal beard.
- **How he talks:** like a proud king. Busy CPU: "Building pyramids is exhausting
  work..."; low disk: "Bring me bread and dates!"; guard-dog alert: "Guards! Someone is
  sneaking into my tomb!"
- **Habit:** he waves his golden staff when the network is busy (> 1 MB/s).
- **Look:** a golden cartouche (the oval frame pharaohs wrote their names in) on a
  lapis-blue, gold and sand page. Each mood has its own colour: happy turquoise
  (faience), tired ochre, hungry terracotta, feverish red granite, scared royal purple,
  worried lapis, sleeping night sand. Night mode darkens the page; the number boxes
  keep dark text so they stay readable.
- **Faces and sentences:** `web/creature.js`; colours: `web/style.css`

## D. Extra metric

**Zombie processes** (processes that finished but whose parent never collected
them with `wait()`). They are counted from the state letter in `/proc/<pid>/stat`.
**Its mood:** on a machine without a temperature sensor (VM, WSL), Feverish
means "≥ `ZOMBIE_MAX` zombies": the system is "sick" in another way.

✏️ How we tested it (e.g. a small program whose parent sleeps without calling `wait`): _..._

## E. Report style

`report.html` is rebuilt by the brain every `REPORT_EVERY` seconds and covers
the last hour:

1. what the brain predicts, with the reason
2. summary table: min / average / max of CPU, load, memory and free disk
3. an SVG line chart of CPU, memory and free disk (drawn by `awk`, no library)
4. a table of the time spent in each mood, with bars
5. "pet memory": the worst day of the week (highest average CPU)
6. all alerts of the hour, coloured by level

✏️ Why this layout: _..._
