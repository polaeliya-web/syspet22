#!/usr/bin/env bash
# =====================================================================
# SysPet: THE GUARD DOG (defensive checks on your own machine)
# Every GUARD_INTERVAL seconds it runs four checks:
#   1. failed logins       (auth.log / secure, or journalctl)
#   2. new listening ports (ss -tln compared with a learned baseline)
#   3. unknown processes with high CPU (ps, compared with KNOWN_PROCS)
#   4. changed files       (sha256sum of WATCH_FILES vs a baseline)
# Any finding -> alerts.log + guard.log + guard.state (the pet gets Scared)
# Usage: guard.sh          run forever
#        guard.sh --once   one round of checks and exit
# =====================================================================
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
CONFIG=${CONFIG:-$HERE/../config/syspet.conf}
ROOT=${ROOT:-/}
DATA=${DATA:-$HERE/../data}
# shellcheck source=/dev/null
source "$CONFIG"

BASE="$DATA/guard"            # baselines and counters live here
mkdir -p "$BASE"
R=${ROOT%/}                    # "/" -> "", "/host" -> "/host"

ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }
in_list() { [[ " $2 " == *" $1 "* ]]; }      # in_list WORD "LIST OF WORDS"

event() {   # event CHECK MESSAGE
    local now line
    now=$(date +%s)
    line="$now|$(date '+%F %T')|ALERT|guard:$1|$2"
    echo "$line" >> "$DATA/alerts.log"
    echo "$line" >> "$DATA/guard.log"
    printf 'last_event_ts=%s\nlast_event=%s: %s\n' "$now" "$1" "$2" > "$DATA/guard.state.tmp"
    mv "$DATA/guard.state.tmp" "$DATA/guard.state"
    echo "[GUARD] $line"
}

# ---- 1. failed logins -------------------------------------------------
PATTERN='Failed password|authentication failure|Invalid user|FAILED SU'
check_failed_logins() {
    local log="" f count prev
    for f in "$R/var/log/auth.log" "$R/var/log/secure"; do
        [ -r "$f" ] && { log=$f; break; }
    done
    if [ -n "$log" ]; then
        count=$(grep -cE "$PATTERN" "$log")
        prev=$(cat "$BASE/failed_logins.count" 2>/dev/null || echo "$count")
        [ "$count" -lt "$prev" ] && prev=0                       # log was rotated
        [ "$count" -gt "$prev" ] && event failed-login "$((count - prev)) new failed login(s) in $(basename "$log")"
        echo "$count" > "$BASE/failed_logins.count"
    elif command -v journalctl >/dev/null; then
        count=$(journalctl -q --no-pager --since "-${GUARD_INTERVAL}s" 2>/dev/null | grep -cE "$PATTERN")
        [ "$count" -gt 0 ] && event failed-login "$count failed login(s) in the journal"
    fi
}

# ---- 2. new listening TCP ports --------------------------------------
listening_ports() {   # one "port" per line, sorted
    ss -Htln 2>/dev/null | awk '{ n = split($4, a, ":"); print a[n] }' | sort -u
}
check_ports() {
    local base="$BASE/ports.baseline" cur="$BASE/ports.now" p
    listening_ports > "$cur"
    if [ ! -f "$base" ]; then
        mv "$cur" "$base"
        echo "[GUARD] learned $(wc -l < "$base") listening ports: $(tr '\n' ' ' < "$base")"
        return
    fi
    for p in $(comm -13 "$base" "$cur"); do
        in_list "$p" "$ALLOWED_PORTS" && continue
        [ "$p" -gt "${IGNORE_PORTS_ABOVE:-65535}" ] 2>/dev/null && continue   # temporary high ports
        event new-port "new listening TCP port $p"
    done
    sort -u "$base" "$cur" -o "$base"            # learn it: alert only once
}

# ---- 3. unknown processes with high CPU ------------------------------
# ps %cpu = CPU time / lifetime, so a process must be busy for a while.
# A process only milliseconds old (like our own "ps") can show 100%:
# skip processes younger than GUARD_MIN_AGE seconds (etimes = age).
check_processes() {
    local cpu age pid comm
    while read -r cpu age pid comm; do
        ge "$cpu" "$GUARD_CPU" || break           # list is sorted: stop early
        [ "$age" -lt "${GUARD_MIN_AGE:-10}" ] && continue
        in_list "$comm" "$KNOWN_PROCS" && continue
        grep -qx "$pid" "$BASE/procs.seen" 2>/dev/null && continue
        echo "$pid" >> "$BASE/procs.seen"
        event high-cpu "unknown process '$comm' (pid $pid) uses ${cpu}% CPU"
    done < <(ps -eo %cpu=,etimes=,pid=,comm= --sort=-%cpu | head -n 10)
}

# ---- 4. changed files (sha256sum) ------------------------------------
check_files() {
    local base="$BASE/files.sha256" cur="$BASE/files.now" f line
    : > "$cur"
    for f in $WATCH_FILES; do
        [ -r "$R$f" ] && sha256sum "$R$f" >> "$cur"
    done
    sort -o "$cur" "$cur"
    if [ ! -f "$base" ]; then
        mv "$cur" "$base"
        echo "[GUARD] learned the sha256 of $(wc -l < "$base") files"
        return
    fi
    comm -13 "$base" "$cur" | while read -r line; do
        f=${line##* }                             # "<hash>  /host/etc/passwd" -> path
        event file-changed "${f#"$R"} has a new sha256"
    done
    mv "$cur" "$base"
}

run_checks() {
    check_failed_logins
    check_ports
    check_processes
    check_files
}

if [ "${1:-}" = "--once" ]; then run_checks; exit 0; fi

echo "SysPet guard dog on duty every ${GUARD_INTERVAL}s"
while true; do
    source "$CONFIG"
    run_checks
    sleep "$GUARD_INTERVAL"
done
