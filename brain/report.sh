#!/usr/bin/env bash
# =====================================================================
# SysPet: HTML report of the last hour  ->  $DATA/report.html
#   * summary table (min / average / max of each metric)
#   * SVG line chart of CPU, memory and free disk
#   * table: how much of the hour the pet spent in each mood
#   * alerts of the last hour, the brain's prediction
#   * bonus "pet memory": the worst day of the week (highest avg CPU)
# =====================================================================
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
CONFIG=${CONFIG:-$HERE/../config/syspet.conf}
DATA=${DATA:-$HERE/../data}
# shellcheck source=/dev/null
source "$CONFIG"

HISTORY="$DATA/history.csv"
OUT="$DATA/report.html"
NOW=$(date +%s)
FROM=$((NOW - 3600))
# local time offset in seconds (e.g. +0200 -> 7200), used for weekdays
TZ_OFF=$(date +%z | awk '{ s = substr($0,1,1); h = substr($0,2,2); m = substr($0,4,2)
                           print (s == "-" ? -1 : 1) * (h * 3600 + m * 60) }')
PRED=$(awk -F= '$1 == "reason" { sub(/^[^=]*=/, ""); print }' "$DATA/brain.state" 2>/dev/null)
ESC_PRED=$(printf '%s' "${PRED:-no prediction yet}" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')

{
cat <<EOF
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<title>${PET_NAME} report: last hour</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 0; background: #f3e8cf; color: #2b2118; }
  header { background: #1b2f6e; color: #f6e7b8; padding: 24px 40px; border-bottom: 6px solid #c9a227; }
  header h1 { margin: 0 0 4px; color: #c9a227; } header p { margin: 0; opacity: .8; }
  main { max-width: 960px; margin: 24px auto; padding: 0 16px; }
  section { background: #fffaf0; border: 1px solid rgba(201,162,39,.45); border-radius: 12px; padding: 16px 24px; margin-bottom: 18px;
            box-shadow: 0 1px 3px rgba(0,0,0,.08); }
  h2 { margin-top: 0; font-size: 1.1rem; color: #1b2f6e; }
  table { border-collapse: collapse; width: 100%; }
  th, td { text-align: left; padding: 6px 10px; border-bottom: 1px solid #e3e9e7; }
  th { background: #f1e2b6; }
  .bar { height: 12px; background: #c9a227; border-radius: 6px; }
  .WARN { color: #b35900; } .ALERT { color: #c0262d; font-weight: bold; } .INFO { color: #456; }
  svg text { font-size: 11px; fill: #567; }
  .legend span { display: inline-block; margin-right: 16px; }
  .legend i { display: inline-block; width: 14px; height: 4px; vertical-align: middle; margin-right: 4px; }
</style></head><body>
<header><h1>${PET_NAME}'s report</h1>
<p>Last hour: $(date -d "@$FROM" '+%F %T' 2>/dev/null || date '+%F') to $(date '+%F %T')</p></header>
<main>
<section><h2>The brain says</h2><p>${ESC_PRED}</p></section>
EOF

# ---- everything that needs the history: one awk program ----
tail -n +2 "$HISTORY" | awk -F, -v FROM="$FROM" -v NOW="$NOW" -v OFF="$TZ_OFF" '
BEGIN { split("Sun Mon Tue Wed Thu Fri Sat", DAY, " ") }
{
    # pet memory: average CPU per weekday over the WHOLE history
    wd = (int(($1 + OFF) / 86400) + 4) % 7 + 1      # 1 Jan 1970 was a Thursday
    dsum[wd] += $3; dn[wd]++
    if ($1 < FROM) next
    n++; t[n] = $1; c[n] = $3; m[n] = $5; d[n] = $6; mood[$11]++
    for (k = 3; k <= 6; k++) { v = $k + 0
        if (n == 1 || v < mn[k]) mn[k] = v
        if (n == 1 || v > mx[k]) mx[k] = v
        sm[k] += v }
}
function line(arr, color,   i, x, y, pts) {
    pts = ""
    for (i = 1; i <= n; i++) {
        x = 40 + (t[i] - FROM) / 3600 * 740; y = 210 - arr[i] / 100 * 190
        pts = pts sprintf("%.1f,%.1f ", x, y) }
    printf "<polyline fill=\"none\" stroke=\"%s\" stroke-width=\"2\" points=\"%s\"/>\n", color, pts
}
END {
    if (n == 0) { print "<section><h2>No data in the last hour</h2><p>Is the collector running?</p></section>"; exit }
    name[3] = "CPU %"; name[4] = "Load (1 min)"; name[5] = "Memory used %"; name[6] = "Disk free %"
    print "<section><h2>Summary (" n " samples)</h2><table><tr><th>Metric</th><th>Min</th><th>Average</th><th>Max</th></tr>"
    for (k = 3; k <= 6; k++)
        printf "<tr><td>%s</td><td>%.1f</td><td>%.1f</td><td>%.1f</td></tr>\n", name[k], mn[k], sm[k] / n, mx[k]
    print "</table></section>"

    print "<section><h2>The hour in a chart</h2>"
    print "<div class=\"legend\"><span><i style=\"background:#b5521b\"></i>CPU %</span><span><i style=\"background:#1f4fa0\"></i>Memory %</span><span><i style=\"background:#138a82\"></i>Disk free %</span></div>"
    print "<svg viewBox=\"0 0 800 240\" width=\"100%\">"
    for (p = 0; p <= 100; p += 25) {
        y = 210 - p / 100 * 190
        printf "<line x1=\"40\" x2=\"780\" y1=\"%.1f\" y2=\"%.1f\" stroke=\"#e3e9e7\"/><text x=\"8\" y=\"%.1f\">%d%%</text>\n", y, y, y + 4, p }
    print "<text x=\"40\" y=\"232\">-60 min</text><text x=\"400\" y=\"232\">-30 min</text><text x=\"750\" y=\"232\">now</text>"
    line(c, "#b5521b"); line(m, "#1f4fa0"); line(d, "#138a82")
    print "</svg></section>"

    print "<section><h2>Moods this hour</h2><table><tr><th>Mood</th><th>Share</th><th></th></tr>"
    for (k in mood) {
        pct = mood[k] * 100 / n
        printf "<tr><td>%s</td><td>%.0f%%</td><td style=\"width:60%%\"><div class=\"bar\" style=\"width:%.0f%%\"></div></td></tr>\n", k, pct, pct }
    print "</table></section>"

    worst = 0
    for (w = 1; w <= 7; w++) if (dn[w] && (worst == 0 || dsum[w] / dn[w] > dsum[worst] / dn[worst])) worst = w
    if (worst) printf "<section><h2>Pet memory</h2><p>The worst day of the week so far is <b>%s</b> (average CPU %.1f%%).</p></section>\n", DAY[worst], dsum[worst] / dn[worst]
}'

# ---- alerts of the last hour ----
echo "<section><h2>Alerts in the last hour</h2><table><tr><th>Time</th><th>Level</th><th>Source</th><th>Message</th></tr>"
awk -F'|' -v FROM="$FROM" '$1 >= FROM {
    gsub(/&/, "\\&amp;"); gsub(/</, "\\&lt;"); gsub(/>/, "\\&gt;")
    printf "<tr class=\"%s\"><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>\n", $3, $2, $3, $4, $5 }' \
    "$DATA/alerts.log" 2>/dev/null | tail -n 50
echo "</table></section>"
echo "<p style=\"text-align:center;color:#789\">Generated by SysPet at $(date '+%F %T')</p></main></body></html>"
} > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"

echo "report written: $OUT"
