#!/usr/bin/env bash
# Scan a saved image without mounting the Docker socket. Fails on HIGH/CRITICAL findings.
set -euo pipefail
image=${1:?Use a local Docker image reference}
report=${2:?Use an absolute JSON output path}
[[ "$report" == /* ]]
scanner='aquasec/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36'
scan_dir=$(mktemp -d -t smartway-image-scan-XXXXXXXX)
trap 'rm -rf "$scan_dir"' EXIT
mkdir -p "$scan_dir/output" "$scan_dir/cache"
docker save "$image" -o "$scan_dir/image.tar"
scan_exit=0
docker run --rm --network host --user "$(id -u):$(id -g)" --cap-drop ALL --security-opt no-new-privileges:true \
  --mount "type=bind,source=$scan_dir/image.tar,target=/input/image.tar,readonly" \
  --mount "type=bind,source=$scan_dir/output,target=/output" \
  --mount "type=bind,source=$scan_dir/cache,target=/cache" \
  "$scanner" image --quiet --timeout 15m --cache-dir /cache --input /input/image.tar --scanners vuln \
  --severity HIGH,CRITICAL --format json --output /output/report.json --exit-code 1 || scan_exit=$?
if [[ -f "$scan_dir/output/report.json" ]]; then
  install -m 0600 "$scan_dir/output/report.json" "$report"
fi
exit "$scan_exit"
