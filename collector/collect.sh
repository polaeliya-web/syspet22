#!/usr/bin/env bash
# =====================================================================
# SysPet: THE SENSES (collector)
# Every INTERVAL seconds:
#   1. read CPU, load, memory, disk, network, temperature, zombies
#   2. decide the pet's mood
#   3. append one line to history.csv
#   4. write state.json for the web page
#   5. write an alert when a threshold is crossed (screen + alerts.log)
# =====================================================================
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
CONFIG=${CONFIG:-$HERE/../config/syspet.conf}
PROC=${PROC:-/proc}          # where /proc is
SYS=${SYS:-/sys}             # where /sys is
ROOT=${ROOT:-/}              # filesystem whose free space we watch
DATA=${DATA:-$HERE/../data}  # shared folder (history, alerts, state)

# shellcheck source=/dev/null
source "$CONFIG"
mkdir -p "$DATA"
HISTORY="$DATA/history.csv"
ALERTS="$DATA/alerts.log"
STATE="$DATA/state.json"
HEADER="ts,time,cpu_pct,load1,mem_pct,disk_free_pct,rx_kbs,tx_kbs,temp_c,zombies,mood"
[ -s "$HISTORY" ] || echo "$HEADER" > "$HISTORY"
touch "$ALERTS"

CORES=$(grep -c '^processor' "$PROC/cpuinfo")
[ "$CORES" -ge 1 ] 2>/dev/null || CORES=1
HOST=$(cat "${ROOT%/}/etc/hostname" 2>/dev/null || hostname)

# ---------------- helpers ----------------
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }   # a >= b (decimals)
le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a <= b) }'; }   # a <= b (decimals)

# alert LEVEL SOURCE MESSAGE   ->  ts|time|LEVEL|SOURCE|MESSAGE
alert() {
    local level=$1 src=$2; shift 2
    local line
    line="$(date +%s)|$(date '+%F %T')|$level|$src|$*"
    echo "$line" >> "$ALERTS"
    echo "[ALERT] $line"
}

# key=value lookup in a small state file written by the brain or guard dog
get_key() { awk -F= -v k="$2" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "$1" 2>/dev/null; }

# ---------------- the senses ----------------
# First line of /proc/stat: cpu user nice system idle iowait irq softirq steal ...
cpu_sample() {
    local _ user nice system idle iowait irq softirq steal
    read -r _ user nice system idle iowait irq softirq steal _ < "$PROC/stat"
    echo "$((user + nice + system + idle + iowait + irq + softirq + steal)) $((idle + iowait))"
}

# Total received / sent bytes of every interface except loopback
net_sample() {
    awk 'NR > 2 { sub(/^ +/, ""); split($0, f, /[: ]+/)
                  if (f[1] != "lo") { rx += f[2]; tx += f[10] } }
         END    { printf "%.0f %.0f\n", rx, tx }' "$PROC/net/dev"
}

mem_used_pct() {
    awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2 }
         END { printf "%.1f", (t - a) * 100 / t }' "$PROC/meminfo"
}

disk_free_pct() {
    df -P "$ROOT" | awk 'NR == 2 { printf "%.1f", $4 * 100 / ($3 + $4) }'
}

# Hottest sensor in degrees C, or NA (most VMs and WSL have no sensor)
temp_c() {
    cat "$SYS"/class/thermal/thermal_zone*/temp "$SYS"/class/hwmon/hwmon*/temp*_input 2>/dev/null |
        awk '$1 > 0 && $1 > m { m = $1 } END { if (m == "") print "NA"; else printf "%.1f", m / 1000 }'
}

# Extra metric: zombie processes. The state letter comes after the last ") "
zombies() {
    cat "$PROC"/[0-9]*/stat 2>/dev/null |
        awk '{ sub(/.*\) /, ""); if ($1 == "Z") z++ } END { print z + 0 }'
}

# ---------------- alerts on rising / falling edges ----------------
declare -A active=()
check() {   # check NAME 0|1 MESSAGE
    local name=$1 on=$2 msg=$3
    if [ "$on" = 1 ] && [ -z "${active[$name]:-}" ]; then
        active[$name]=1
        alert WARN senses "$msg"
    elif [ "$on" = 0 ] && [ -n "${active[$name]:-}" ]; then
        unset 'active[$name]'
        alert INFO senses "$name is back to normal"
    fi
}

# ---------------- main loop ----------------
read -r prev_total prev_idle < <(cpu_sample)
read -r prev_rx prev_tx < <(net_sample)
prev_t=$(date +%s)
quiet_secs=0
last_mood=""
echo "SysPet senses awake on $HOST: every ${INTERVAL}s -> $HISTORY"

while true; do
    sleep "$INTERVAL"
    source "$CONFIG"                       # live changes to thresholds/interval

    now=$(date +%s)
    dt=$((now - prev_t)); [ "$dt" -gt 0 ] || dt=1
    read -r total idle < <(cpu_sample)
    read -r rx tx < <(net_sample)
    read -r load1 _ < "$PROC/loadavg"

    dtotal=$((total - prev_total)); [ "$dtotal" -gt 0 ] || dtotal=1
    cpu=$(awk -v d="$dtotal" -v i=$((idle - prev_idle)) 'BEGIN { printf "%.1f", (d - i) * 100 / d }')
    rx_kbs=$(awk -v b=$((rx - prev_rx)) -v t="$dt" 'BEGIN { printf "%.1f", b / 1024 / t }')
    tx_kbs=$(awk -v b=$((tx - prev_tx)) -v t="$dt" 'BEGIN { printf "%.1f", b / 1024 / t }')
    load_pc=$(awk -v l="$load1" -v c="$CORES" 'BEGIN { printf "%.2f", l / c }')
    mem=$(mem_used_pct)
    disk=$(disk_free_pct)
    temp=$(temp_c)
    zomb=$(zombies)

    # ---- which rules are true right now? ----
    tired=0;  { ge "$cpu" "$CPU_TIRED" || ge "$load_pc" "$LOAD_TIRED"; } && tired=1
    hungry=0; le "$disk" "$DISK_FREE_MIN" && hungry=1
    fever=0
    if [ "$temp" != NA ]; then ge "$temp" "$TEMP_HOT" && fever=1
    else [ "$zomb" -ge "$ZOMBIE_MAX" ] && fever=1; fi

    scared=0
    g_ts=$(get_key "$DATA/guard.state" last_event_ts)
    [ -n "$g_ts" ] && [ $((now - g_ts)) -lt "$SCARED_SECONDS" ] && scared=1

    worried=0
    [ "$(get_key "$DATA/brain.state" worried)" = 1 ] && worried=1

    if ge "$cpu" "$SLEEP_CPU"; then quiet_secs=0; else quiet_secs=$((quiet_secs + dt)); fi

    check cpu    "$tired"  "CPU ${cpu}% / load ${load_pc} per core (limits ${CPU_TIRED}% / ${LOAD_TIRED})"
    check disk   "$hungry" "free disk ${disk}% <= ${DISK_FREE_MIN}%"
    check fever  "$fever"  "temperature ${temp}C / zombies ${zomb} (limits ${TEMP_HOT}C / ${ZOMBIE_MAX})"

    # ---- one mood wins: most serious first ----
    if   [ $scared = 1 ];  then mood=scared;   reason="guard dog: $(get_key "$DATA/guard.state" last_event)"
    elif [ $fever = 1 ];   then mood=feverish; reason="temp ${temp}C, zombies ${zomb}"
    elif [ $hungry = 1 ];  then mood=hungry;   reason="only ${disk}% disk free"
    elif [ $tired = 1 ];   then mood=tired;    reason="CPU ${cpu}%, load ${load1}"
    elif [ $worried = 1 ]; then mood=worried;  reason="brain: $(get_key "$DATA/brain.state" reason)"
    elif [ "$quiet_secs" -ge "$SLEEP_SECONDS" ]; then mood=sleeping; reason="quiet for ${quiet_secs}s"
    else mood=happy; reason="everything below the warning levels"
    fi

    if [ "$mood" != "$last_mood" ]; then
        [ -n "$last_mood" ] && alert INFO mood "$last_mood -> $mood ($reason)"
        last_mood=$mood
    fi

    # ---- history line (format: see DESIGN.md §A) ----
    echo "$now,$(date '+%F %T'),$cpu,$load1,$mem,$disk,$rx_kbs,$tx_kbs,$temp,$zomb,$mood" >> "$HISTORY"

    # ---- state.json for the web page (write to a temp file, then rename) ----
    safe_reason=${reason//[\"\\]/}
    cat > "$STATE.tmp" <<EOF
{"ts":$now,"time":"$(date '+%F %T')","host":"$HOST","interval":$INTERVAL,
 "cpu":$cpu,"load1":$load1,"load_per_core":$load_pc,"cores":$CORES,"mem":$mem,"disk_free":$disk,
 "rx_kbs":$rx_kbs,"tx_kbs":$tx_kbs,"temp":"$temp","zombies":$zomb,
 "mood":"$mood","reason":"$safe_reason","quiet_secs":$quiet_secs}
EOF
    mv "$STATE.tmp" "$STATE"

    prev_total=$total; prev_idle=$idle; prev_rx=$rx; prev_tx=$tx; prev_t=$now
done
