#!/usr/bin/env bash
# Run SysPet directly on your Linux machine (no Docker): handy while
# developing a part, and on Docker Desktop (Mac/Windows), where the
# containers only see Docker's small Linux VM and not your computer.
#   ./run-native.sh start   -> http://localhost:8080
#   ./run-native.sh stop
#   ./run-native.sh status
set -u
cd "$(dirname "$0")"
mkdir -p data run
ln -sfn ../data web/data             # the page reads data/ next to it

# In WSL, "/" is Linux's virtual disk, not your real one: watch C: instead
DISK_ROOT=/
if grep -qi microsoft /proc/version 2>/dev/null && [ -d /mnt/c ]; then DISK_ROOT=/mnt/c; fi

start_web() {
    nohup python3 -m http.server 8080 --directory web > run/web.out 2>&1 & echo $! > run/web.pid
}

start() {
    ROOT=$DISK_ROOT nohup bash collector/collect.sh > run/collector.out 2>&1 & echo $! > run/collector.pid
    nohup bash guard/guard.sh       > run/guard.out     2>&1 & echo $! > run/guard.pid
    nohup bash brain/brain.sh       > run/brain.out     2>&1 & echo $! > run/brain.pid
    start_web
    sleep 2
    kill -0 "$(cat run/web.pid)" 2>/dev/null || { sleep 2; start_web; }   # one retry
    echo "SysPet started: http://localhost:8080   (logs in run/*.out, disk watched: $DISK_ROOT)"
}
stop() {
    for f in run/*.pid; do [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; rm -f "$f"; done
    echo "SysPet stopped"
}
status() {
    for f in run/*.pid; do
        [ -f "$f" ] || continue
        if kill -0 "$(cat "$f")" 2>/dev/null; then echo "$(basename "$f" .pid): running"
        else echo "$(basename "$f" .pid): DEAD (see run/$(basename "$f" .pid).out)"; fi
    done
}
case "${1:-}" in
    start) start ;; stop) stop ;; status) status ;;
    *) echo "usage: $0 start|stop|status" ;;
esac
