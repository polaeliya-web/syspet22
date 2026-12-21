# Decision log

> For each main component: the options, our choice and **why, in our own words**.
> The "options" are listed as a start. ✏️ Write the "why" yourselves: the TA will ask.

## Senses: how to measure CPU %
- Options: `top -bn1` · `/proc/stat` sampled twice · `mpstat`
- Choice: `/proc/stat` sampled twice (busy jiffies / total jiffies between two reads)
- Why: ✏️

## Senses: history format
- Options: CSV with header · pipe-separated · JSON Lines · InfluxDB
- Choice: CSV with header
- Why: ✏️

## Brain: prediction method
- Options: moving average · linear trend (least squares) · exponential smoothing
- Choice: moving average + "normal ± 3σ" for CPU; linear trend for disk and memory
- Why: ✏️ (look at your stress-diary CSVs: is CPU spiky? does disk change steadily?)

## Guard dog: which checks
- Options: failed logins · new listening ports · unknown high-CPU processes · changed files · new users · new USB devices
- Choice: the first four
- Why: ✏️

## Guard dog: TCP only for new ports
- Options: TCP + UDP · TCP only
- Choice: TCP only
- Why: ✏️ (hint: watch `ss -uln` for a while, and see what happens to UDP ports)

## Face: web server
- Options: nginx · `python3 -m http.server` · busybox httpd
- Choice: `nginx-unprivileged` (runs as non-root, read-only, supports Range requests)
- Why: ✏️

## Skeleton: sharing data between containers
- Options: named volume · bind mount `./data` · HTTP API between services
- Choice: one named volume `syspet-data`
- Why: ✏️ (hint: file ownership for a non-root user on a clean machine)

## Skeleton: container base image
- Options: alpine · ubuntu · debian-slim
- Choice: ubuntu:24.04
- Why: ✏️
