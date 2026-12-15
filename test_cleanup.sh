#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/tmp" "$TMP/cache/nested" "$TMP/trash"; printf old > "$TMP/tmp/old file"; printf fresh > "$TMP/tmp/fresh"; printf nested > "$TMP/cache/nested/old"; touch -d '10 days ago' "$TMP/tmp/old file"
export CLEANUP_TEST_MODE=1
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" --json "$TMP/report.json" --html "$TMP/report.html" > "$TMP/out"
test -f "$TMP/tmp/old file"; test -f "$TMP/cache/nested/old"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert len(d["candidates"]) == 1' "$TMP/report.json"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" --apply --yes --json "$TMP/applied.json" --html "$TMP/applied.html" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["deleted_count"] == 1 and d["bytes_reclaimed"] == 3' "$TMP/applied.json"
test ! -e "$TMP/tmp/old file"; test -e "$TMP/tmp/fresh"; test -e "$TMP/cache/nested/old"
if "$ROOT/scripts/cleanup.sh" --yes >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --days-home -1 >/dev/null 2>&1; then exit 1; fi
printf 'DAYS_TMP=11\nDAYS_HOME=22\n' > "$TMP/profile.conf"
"$ROOT/scripts/cleanup.sh" --profile "$TMP/profile.conf" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" >/dev/null
printf 'UNSAFE=1\n' > "$TMP/bad-profile.conf"
if "$ROOT/scripts/cleanup.sh" --profile "$TMP/bad-profile.conf" >/dev/null 2>&1; then exit 1; fi
echo 'cleanup safety tests passed'
# NUL-safe enumeration and conservative file-type boundaries.
printf special > "$TMP/tmp/line\nbreak"
touch -d '10 days ago' "$TMP/tmp/line\nbreak"
ln -s "$TMP/tmp/fresh" "$TMP/tmp/link"
mkdir -p "$TMP/tmp/subdir"; printf nested > "$TMP/tmp/subdir/old"; touch -d '10 days ago' "$TMP/tmp/subdir/old"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" --json "$TMP/special.json" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); paths=[x["path"] for x in d["candidates"]]; assert any("line\\nbreak" in p for p in paths); assert not any(p.endswith("/link") or p.endswith("/old") and "/subdir/" in p for p in paths)' "$TMP/special.json"
