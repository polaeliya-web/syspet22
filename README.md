# SysPet: Hanfy the pharaoh

> Your computer has feelings. Project 12 · Operating Systems · AASTMT

SysPet watches **your own computer** and shows its health as a creature on a
web page: happy, tired, hungry, feverish, scared, worried or sleeping.

Our creature is **Hanfy**, a little pharaoh who rules the kingdom inside the
computer. He sits in a golden cartouche on a lapis-blue, gold and sand page,
and each mood has its own Egyptian colour.

```
        _.-^-._
      .'  /S\  '.
     /===========\
    /==| ^ v ^ |==\       CPU 12%  MEM 41%  DISK 63%
   /===|       |===\      "By the Nile! My kingdom runs smoothly today."
  /====\_______/====\
         \|||/
          \|/
```

## Team and owners

| Part | Folder | Branch | Owner |
|------|--------|--------|-------|
| The senses (collect & log) | `collector/` | `senses` | _name_ |
| The face & skeleton (web, compose, README) | `web/`, `docker-compose.yml` | `face` | _name_ |
| The brain (predict + report) | `brain/` | `brain` | _name_ |
| The guard dog (protect) | `guard/` | `guard-dog` | _name_ |

### Who drew which face

| Mood | Face | Drawn by |
|------|------|----------|
| Happy | `^ v ^` | _name_ |
| Tired | `- _ -` | _name_ |
| Hungry | `o O o` | _name_ |
| Feverish | `> ~ <` | _name_ |
| Scared | `O _ O` | _name_ |
| Worried | `. _ .` | _name_ |
| Sleeping | `u _ u` | _name_ |

## Run it

On Linux (Ubuntu, Kali, WSL 2 with Docker Engine):

```bash
docker compose up -d --build
```

Then open <http://localhost:8080>. The report of the last hour is at
<http://localhost:8080/data/report.html>.

To see what each part says, and to stop:

```bash
docker compose logs -f
```

```bash
docker compose down
```

To also delete the recorded history, add `-v` to `docker compose down`.

Without Docker (while developing, or on **Docker Desktop for Mac/Windows**,
where containers only see Docker's small Linux VM, not your computer):

```bash
./run-native.sh start
```

## How it fits together

```
 your computer                     docker compose
 /proc /sys df  ──▶ collector ──▶ history.csv ──▶ brain ──▶ prediction.json, report.html
 ps ss auth.log ──▶ guard     ──▶ guard.state            │
                       │              │                  ▼
                       └──▶ alerts.log, state.json ──▶ web (nginx) ──▶ browser
```

All services share one Docker volume, `syspet-data` (mounted at `/data`):

| File | Written by | Read by |
|------|-----------|---------|
| `history.csv` | collector | brain, report, web chart |
| `state.json` | collector | web |
| `alerts.log` | collector, guard | web, report |
| `guard.state` | guard | collector (→ Scared) |
| `brain.state`, `prediction.json` | brain | collector (→ Worried), web |
| `report.html` | brain (`report.sh`) | browser |

### Moods (priority from top to bottom: the first true rule wins)

| Mood | Rule | Setting in `config/syspet.conf` |
|------|------|------|
| Scared | guard dog event in the last `SCARED_SECONDS` | `SCARED_SECONDS` |
| Feverish | temperature ≥ `TEMP_HOT`; without a sensor (VM/WSL): zombies ≥ `ZOMBIE_MAX` | `TEMP_HOT`, `ZOMBIE_MAX` |
| Hungry | free disk ≤ `DISK_FREE_MIN` % | `DISK_FREE_MIN` |
| Tired | CPU ≥ `CPU_TIRED` % or load per core ≥ `LOAD_TIRED` | `CPU_TIRED`, `LOAD_TIRED` |
| Worried | the brain predicts trouble in the next 30 min | `MEM_HIGH`, `CPU_ZSCORE`, ... |
| Sleeping | CPU < `SLEEP_CPU` % for `SLEEP_SECONDS` | `SLEEP_CPU`, `SLEEP_SECONDS` |
| Happy | none of the above | |

### Security hardening (guard dog part)

Every container runs as a **non-root** user (`user: 1000` or nginx's `101`), with
a **read-only** root filesystem, `cap_drop: ALL` and `no-new-privileges`. The host
filesystem is mounted **read-only** (`/:/host:ro`). The brain has **no network**.
`collector` and `guard` use `pid: host` and `network_mode: host` only so that they
can *see* the host's processes and ports.

## Where to change what (live-change cheat sheet)

| Task | Where |
|------|-------|
| Change the log interval | `INTERVAL` in `config/syspet.conf`. Read on every loop, no restart needed |
| Change a threshold | `config/syspet.conf` |
| Add a new mood | the rule in `collector/collect.sh` (the `if / elif` mood chain), then a face + sentence in `web/creature.js`, a colour in `web/style.css`, then `docker compose up -d --build` |
| Alert on a new metric | read it in `collect.sh` (new function), add a `check NAME 0/1 "message"` line, optionally a column in the CSV |
| "Sleeps after midnight" | in the mood chain: `elif [ "$(date +%H)" -lt 6 ]; then mood=sleeping; ...` |
| New guard check | new `check_xxx` function in `guard/guard.sh`, add it to `run_checks` |
| Rebuild one service | `docker compose up -d --build web` (or `collector`, `brain`, `guard`) |

## Useful commands

The first one prints statistics that help you choose thresholds:

```bash
tools/suggest-thresholds.sh
```

```bash
tools/stress.sh cpu your-name
```

```bash
tools/export-data.sh
```

```bash
docker compose exec collector tail -f /data/alerts.log
```

`tools/stress.sh` takes `cpu`, `disk` or `mem`. It writes a stress-diary entry to
`evidence/stress-diary/`. `tools/export-data.sh` copies the data out of the Docker volume.

## Documents

- [DESIGN.md](DESIGN.md): our five design choices (log format, thresholds, personality, extra metric, report)
- [AI_LOG.md](AI_LOG.md): every use of AI tools
- [evidence/](evidence/): stress diary, bug stories, decision log
