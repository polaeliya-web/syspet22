#!/usr/bin/env bash
# =====================================================================
# SysPet: THE BRAIN (prediction)
# Learns "normal" from the recorded history and predicts the mood in
# the next HORIZON seconds (30 min):
#   * CPU  -> moving average of the last BRAIN_WINDOW lines, compared
#             with the threshold AND with "normal" (mean + Z * std-dev
#             over the whole history). CPU is spiky, so a straight-line
#             trend would over-react to one spike.
#   * disk -> linear trend (least squares), projected 30 min ahead.
#   * mem  -> linear trend (least squares), projected 30 min ahead.
#             Disk and memory change slowly and steadily, so a trend fits.
# Output: brain.state (key=value, read by the collector)
#         prediction.json (read by the web page)
#         one line on screen with the prediction and its reason.
# Usage:  brain.sh            run forever
#         brain.sh --once     one prediction and exit
#         brain.sh --once FILE   predict from another history file
#                                 (e.g. a stress-diary CSV)
# =====================================================================
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
CONFIG=${CONFIG:-$HERE/../config/syspet.conf}
DATA=${DATA:-$HERE/../data}
# shellcheck source=/dev/null
source "$CONFIG"

ONCE=0; HISTORY="$DATA/history.csv"
if [ "${1:-}" = "--once" ]; then ONCE=1; [ -n "${2:-}" ] && HISTORY=$2; fi

predict() {
    # "Normal" CPU: mean and standard deviation of the history BEFORE the
    # current window (so a long stress test does not become "normal").
    local normal
    normal=$(tail -n +2 "$HISTORY" | head -n "-$BRAIN_WINDOW" | awk -F, '
        { n++; s += $3; ss += $3 * $3 }
        END { if (n == 0) { print "0 0"; exit }
              m = s / n; v = ss / n - m * m; if (v < 0) v = 0
              printf "%.1f %.1f\n", m, sqrt(v) }')

    tail -n +2 "$HISTORY" | tail -n "$BRAIN_WINDOW" | awk -F, \
        -v H="$HORIZON" -v MIN="$BRAIN_MIN_SAMPLES" -v Z="$CPU_ZSCORE" \
        -v CPU_T="$CPU_TIRED" -v DISK_T="$DISK_FREE_MIN" -v MEM_T="$MEM_HIGH" \
        -v NORMAL="$normal" -v SPAN="$BRAIN_MIN_SPAN" '
    { n++; t[n] = $1; cpu[n] = $3; mem[n] = $5; disk[n] = $6 }

    function mean(y,   i, s) { s = 0; for (i = 1; i <= n; i++) s += y[i]; return s / n }
    # least-squares line through (t, y); returns the value at time "at"
    function trend_at(y, at,   i, mt, my, sxy, sxx) {
        mt = mean(t); my = mean(y); sxy = 0; sxx = 0
        for (i = 1; i <= n; i++) { sxy += (t[i] - mt) * (y[i] - my); sxx += (t[i] - mt) ^ 2 }
        if (sxx == 0) return my
        return my + (sxy / sxx) * (at - mt)
    }
    function clamp(v) { return v < 0 ? 0 : (v > 100 ? 100 : v) }

    END {
        if (n < MIN || t[n] - t[1] < SPAN) {
            printf "worried=0\nreason=still learning (%d samples over %d s, need %d samples over %d s)\n", n, t[n] - t[1], MIN, SPAN
            printf "samples=%d\n", n; exit
        }
        split(NORMAL, nm, " ")
        future    = t[n] + H
        cpu_avg   = mean(cpu)
        disk_pred = clamp(trend_at(disk, future))
        mem_pred  = clamp(trend_at(mem, future))
        cpu_limit = nm[1] + Z * nm[2]

        worried = 0; reason = ""
        if (cpu_avg >= CPU_T) {
            worried = 1; reason = reason sprintf("CPU average %.0f%% is over the %s%% limit; ", cpu_avg, CPU_T) }
        else if (nm[2] > 0 && cpu_avg > cpu_limit) {
            worried = 1; reason = reason sprintf("CPU average %.0f%% is far above normal (%.0f%% +- %.0f); ", cpu_avg, nm[1], nm[2]) }
        if (disk_pred <= DISK_T) {
            worried = 1; reason = reason sprintf("disk will be %.0f%% free in %d min; ", disk_pred, H / 60) }
        if (mem_pred >= MEM_T) {
            worried = 1; reason = reason sprintf("memory will be %.0f%% used in %d min; ", mem_pred, H / 60) }
        if (!worried) reason = sprintf("all fine in %d min: CPU ~%.0f%% (normal %.0f%%), disk %.0f%% free, mem %.0f%% used",
                                       H / 60, cpu_avg, nm[1], disk_pred, mem_pred)
        sub(/; $/, "", reason)

        printf "worried=%d\nreason=%s\nsamples=%d\n", worried, reason, n
        printf "cpu_avg=%.1f\ncpu_normal=%.1f\ncpu_sd=%.1f\n", cpu_avg, nm[1], nm[2]
        printf "disk_now=%.1f\ndisk_pred=%.1f\nmem_now=%.1f\nmem_pred=%.1f\n", disk[n], disk_pred, mem[n], mem_pred
    }'
}

# key=value lines -> flat JSON object (numbers stay numbers)
to_json() {
    awk -F= '{ k = $1; sub(/^[^=]*=/, ""); v = $0; gsub(/["\\]/, "", v)
               if (v !~ /^-?[0-9.]+$/) v = "\"" v "\""
               out = out (out ? "," : "") "\"" k "\":" v }
             END { print "{" out "}" }'
}

run_once() {
    [ -s "$HISTORY" ] || { echo "brain: no history yet at $HISTORY"; return; }
    local result
    result="$(predict)
ts=$(date +%s)
horizon_min=$((HORIZON / 60))"
    if [ "$ONCE" = 1 ] && [ -n "${2:-}" ]; then echo "$result"; return; fi
    echo "$result" > "$DATA/brain.state.tmp" && mv "$DATA/brain.state.tmp" "$DATA/brain.state"
    echo "$result" | to_json > "$DATA/prediction.json.tmp" && mv "$DATA/prediction.json.tmp" "$DATA/prediction.json"
    echo "[BRAIN] $(date '+%F %T') $(echo "$result" | awk -F= '$1=="worried"{w=$2} $1=="reason"{sub(/^[^=]*=/,""); r=$0} END{print (w==1 ? "WORRIED: " : "calm: ") r}')"
}

if [ "$ONCE" = 1 ]; then
    run_once "$@"
    exit 0
fi

echo "SysPet brain thinking every ${BRAIN_INTERVAL}s, horizon $((HORIZON / 60)) min"
last_report=0
while true; do
    source "$CONFIG"
    run_once
    now=$(date +%s)
    if [ $((now - last_report)) -ge "$REPORT_EVERY" ]; then
        bash "$HERE/report.sh" >/dev/null && last_report=$now
    fi
    sleep "$BRAIN_INTERVAL"
done
