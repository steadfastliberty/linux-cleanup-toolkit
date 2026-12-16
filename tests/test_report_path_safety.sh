#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/tmp" "$TMP/cache" "$TMP/trash"
printf 'eligible cleanup target' > "$TMP/tmp/old-target"
: > "$TMP/tmp/report.json"
: > "$TMP/tmp/report.html"
: > "$TMP/tmp/activity.jsonl"
touch -d '10 days ago' "$TMP/tmp/old-target" "$TMP/tmp/report.json" "$TMP/tmp/report.html" "$TMP/tmp/activity.jsonl"

CLEANUP_TEST_MODE=1 "$ROOT/scripts/cleanup.sh" \
  --root-tmp "$TMP/tmp" \
  --root-cache "$TMP/cache" \
  --root-trash "$TMP/trash" \
  --apply --yes \
  --json "$TMP/tmp/report.json" \
  --html "$TMP/tmp/report.html" \
  --log "$TMP/tmp/activity.jsonl" >/dev/null

test ! -e "$TMP/tmp/old-target"
test -f "$TMP/tmp/report.json"
test -f "$TMP/tmp/report.html"
test -f "$TMP/tmp/activity.jsonl"

python3 - "$TMP/tmp/report.json" "$TMP/tmp/activity.jsonl" <<'PY'
import json
import sys

report = json.load(open(sys.argv[1], encoding="utf-8"))
assert report["count"] == 1, report
assert report["deleted_count"] == 1, report
lines = open(sys.argv[2], encoding="utf-8").read().splitlines()
assert len(lines) == 2, lines
for line in lines:
    json.loads(line)
PY

echo 'report-path safety tests passed'
