#!/usr/bin/env bash
# =====================================================================
# Stress-diary helper: runs one experiment on YOUR computer, records the
# start/end times and copies the matching history lines into
# evidence/stress-diary/<member>/.
#   tools/stress.sh cpu  <member>    yes > /dev/null for 2 minutes
#   tools/stress.sh disk <member>    fallocate a big file, wait, delete it
#   tools/stress.sh mem  <member>    you open many tabs/programs, then press Enter
# Run SysPet first (docker compose up, or ./run-native.sh start).
# You still take the screenshots yourself (username + hostname visible).
# =====================================================================
set -u
cd "$(dirname "$0")/.."
EXP=${1:-}; MEMBER=${2:-}
[ -n "$EXP" ] && [ -n "$MEMBER" ] || { echo "usage: $0 cpu|disk|mem <member-name>"; exit 1; }
OUT="evidence/stress-diary/$MEMBER"; mkdir -p "$OUT"
STAMP=$(date +%Y%m%d-%H%M%S)
CPU_SECONDS=${CPU_SECONDS:-120}
DISK_SIZE=${DISK_SIZE:-1G}

start=$(date +%s)
echo "START $(date '+%F %T')  experiment=$EXP  user=$(whoami)  host=$(hostname)"
case "$EXP" in
    cpu)
        cmd="yes > /dev/null &  (x $(nproc) cores, ${CPU_SECONDS}s)  then kill"
        pids=()
        for _ in $(seq "$(nproc)"); do yes > /dev/null & pids+=($!); done
        sleep "$CPU_SECONDS"
        kill "${pids[@]}" ;;
    disk)
        cmd="fallocate -l $DISK_SIZE big.tmp; sleep 60; rm big.tmp"
        fallocate -l "$DISK_SIZE" big.tmp && df -h . && sleep 60
        rm -f big.tmp ;;
    mem)
        cmd="(manual) opened many tabs/programs"
        read -rp "Open many tabs/programs now. Press Enter when you are done and have closed them... " ;;
    *) echo "unknown experiment $EXP"; exit 1 ;;
esac
end=$(date +%s)
echo "END   $(date '+%F %T')"
sleep 15   # let the collector write a few lines after the end

# get the history: native run (data/) or from the collector container
HIST=data/history.csv
if [ ! -s "$HIST" ]; then
    HIST=$(mktemp); docker compose cp collector:/data/history.csv "$HIST" >/dev/null 2>&1
fi
CSV="$OUT/$EXP-$STAMP.csv"
awk -F, -v a=$((start - 30)) -v b=$((end + 30)) 'NR == 1 || ($1 >= a && $1 <= b)' "$HIST" > "$CSV"

cat > "$OUT/$EXP-$STAMP.md" <<EOF
# Stress test: $EXP ($MEMBER)

- Machine: $(hostname) ($(uname -sr)), user $(whoami)
- Command: \`$cmd\`
- Start: $(date -d "@$start" '+%F %T')   End: $(date -d "@$end" '+%F %T')
- History lines: [$EXP-$STAMP.csv]($EXP-$STAMP.csv) ($(($(wc -l < "$CSV") - 1)) lines)
- Moods seen: $(awk -F, 'NR > 1 { print $11 }' "$CSV" | uniq | paste -sd '>' -)

## Screenshots
<!-- add your screenshot(s): pet before / during / after, terminal with user@host visible -->
![before](./$EXP-$STAMP-before.png)
![during](./$EXP-$STAMP-during.png)

## What we saw (write in your own words)
- Idle value before the test:
- Peak value during the test:
- How long until the pet changed mood:
- What this tells us about the threshold:
EOF
echo "saved: $CSV and $OUT/$EXP-$STAMP.md (now add your screenshots and notes)"
