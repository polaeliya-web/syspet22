#!/usr/bin/env bash
# =====================================================================
# Prints statistics of a history file to help you CHOOSE thresholds
# (DESIGN.md §B). It does not choose for you.
#   tools/suggest-thresholds.sh [history.csv]
# Tip: run it on an idle-only file and on a stress-test file and compare.
# =====================================================================
set -u
cd "$(dirname "$0")/.."
F=${1:-data/history.csv}
if [ ! -s "$F" ]; then
    F=$(mktemp); docker compose cp collector:/data/history.csv "$F" >/dev/null 2>&1 || { echo "no history found"; exit 1; }
fi

# pct COLUMN  -> min p50 p90 p95 p99 max of that column
pct() {
    tail -n +2 "$F" | cut -d, -f"$1" | grep -v NA | sort -n | awk '
        { v[NR] = $1 }
        END { if (!NR) { print "no data"; exit }
              p = "50 90 95 99"; split(p, q, " ")
              printf "min %-7s", v[1]
              for (i = 1; i <= 4; i++) { k = int(NR * q[i] / 100); if (k < 1) k = 1; printf "p%-2s %-7s", q[i], v[k] }
              printf "max %s   (%d samples)\n", v[NR], NR }'
}

echo "History: $F ($(($(wc -l < "$F") - 1)) lines)"
printf "%-15s " "CPU %";        pct 3
printf "%-15s " "load1";        pct 4
printf "%-15s " "memory %";     pct 5
printf "%-15s " "disk free %";  pct 6
printf "%-15s " "net in KB/s";  pct 7
printf "%-15s " "temp C";       pct 9
printf "%-15s " "zombies";      pct 10
echo
echo "Example reasoning: if idle CPU p95 is 15% and the stress test sits at 100%,"
echo "a Tired threshold between them (e.g. 60-70%) never fires when idle but"
echo "fires within one interval under stress. Write YOUR numbers in DESIGN.md."
