#!/usr/bin/env bash
# Copy history.csv, alerts.log, report.html ... out of the Docker volume
# into ./data-export/ (for the evidence pack or to inspect them).
set -u
cd "$(dirname "$0")/.."
mkdir -p data-export
docker compose cp collector:/data/. data-export/ && ls -l data-export
