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
printf '=malformed\n' > "$TMP/blank-key-profile.conf"
if "$ROOT/scripts/cleanup.sh" --profile "$TMP/blank-key-profile.conf" >/dev/null 2>&1; then exit 1; fi
# NUL-safe enumeration and conservative file-type boundaries.
special_file="$TMP/tmp/line
break"
printf special > "$special_file"
touch -d '10 days ago' "$special_file"
ln -s "$TMP/tmp/fresh" "$TMP/tmp/link"
mkdir -p "$TMP/tmp/subdir"; printf nested > "$TMP/tmp/subdir/old"; touch -d '10 days ago' "$TMP/tmp/subdir/old"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" --json "$TMP/special.json" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); paths=[x["path"] for x in d["candidates"]]; assert any("\n" in p for p in paths); assert not any(p.endswith("/link") or p.endswith("/old") and "/subdir/" in p for p in paths)' "$TMP/special.json"

# Regression: deleting a zero-byte file must not trip Bash errexit arithmetic.
mkdir -p "$TMP/zero/tmp" "$TMP/zero/cache" "$TMP/zero/trash"
: > "$TMP/zero/tmp/empty"
touch -d '10 days ago' "$TMP/zero/tmp/empty"
if ! "$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/zero/tmp" --root-cache "$TMP/zero/cache" --root-trash "$TMP/zero/trash" --apply --yes --json "$TMP/empty-applied.json" >/dev/null; then
  echo 'zero-byte apply unexpectedly failed' >&2
  exit 1
fi
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["deleted_count"] == 1 and d["bytes_reclaimed"] == 0' "$TMP/empty-applied.json"
test ! -e "$TMP/zero/tmp/empty"

# The test suite must exercise the checked-in paths and documentation commands.
test -x "$ROOT/scripts/cleanup.sh" || chmod +x "$ROOT/scripts/cleanup.sh"
test -f "$ROOT/config/profiles.example.conf"
grep -Fq './scripts/cleanup.sh' "$ROOT/README.md"

# CLI rejects unsafe overrides, malformed options, and unreasonable retention.
if env -u CLEANUP_TEST_MODE "$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/tmp" --root-cache "$TMP/cache" --root-trash "$TMP/trash" >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --days-home 36501 >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --days-home 99999999999999999999 >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --json same.out --html same.out >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --does-not-exist >/dev/null 2>&1; then exit 1; fi
if "$ROOT/scripts/cleanup.sh" --apply </dev/null >/dev/null 2>&1; then exit 1; fi

# A missing root is reported as a partial scan, while other roots are still scanned.
mkdir -p "$TMP/partial/tmp" "$TMP/partial/cache"
if "$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/partial/tmp" --root-cache "$TMP/partial/cache" --root-trash "$TMP/partial/missing" --json "$TMP/partial.json" >/dev/null 2>"$TMP/partial.err"; then
  echo 'missing cleanup root should return a partial-scan status' >&2
  exit 1
fi
grep -Fq 'Warning: unavailable' "$TMP/partial.err"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["partial_scan"] is True' "$TMP/partial.json"

# Filenames containing a real newline survive NUL-safe discovery and JSON encoding.
mkdir -p "$TMP/newline/tmp" "$TMP/newline/cache" "$TMP/newline/trash"
newline_file="$TMP/newline/tmp/line
break"
printf data > "$newline_file"
touch -d '10 days ago' "$newline_file"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/newline/tmp" --root-cache "$TMP/newline/cache" --root-trash "$TMP/newline/trash" --json "$TMP/newline.json" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["count"] == 1 and "\n" in d["candidates"][0]["path"]' "$TMP/newline.json"

# HTML reports escape markup in filenames and logs append one JSON record per run.
mkdir -p "$TMP/html/tmp" "$TMP/html/cache" "$TMP/html/trash"
printf x > "$TMP/html/tmp/<script>alert(1).txt"
touch -d '10 days ago' "$TMP/html/tmp/<script>alert(1).txt"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/html/tmp" --root-cache "$TMP/html/cache" --root-trash "$TMP/html/trash" --html "$TMP/report.html" --log "$TMP/activity.jsonl" >/dev/null
! grep -Fq '<script>alert(1).txt' "$TMP/report.html"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/html/tmp" --root-cache "$TMP/html/cache" --root-trash "$TMP/html/trash" --log "$TMP/activity.jsonl" >/dev/null
python3 -c 'import json,sys; lines=open(sys.argv[1]).read().splitlines(); assert len(lines)==2; [json.loads(x) for x in lines]' "$TMP/activity.jsonl"

# Reports containing local paths are private by default (umask 077).
test "$(stat -c '%a' "$TMP/report.html")" = 600

# Zero-day retention means files older than one minute; oversized values fail closed.
mkdir -p "$TMP/zero-day/tmp" "$TMP/zero-day/cache" "$TMP/zero-day/trash"
printf z > "$TMP/zero-day/tmp/old"
touch -d '2 minutes ago' "$TMP/zero-day/tmp/old"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/zero-day/tmp" --root-cache "$TMP/zero-day/cache" --root-trash "$TMP/zero-day/trash" --days-tmp 0 --json "$TMP/zero-day.json" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["count"] == 1' "$TMP/zero-day.json"

# HTML-only apply reports include the deleted candidates and final counters.
mkdir -p "$TMP/html-apply/tmp" "$TMP/html-apply/cache" "$TMP/html-apply/trash"
printf gone > "$TMP/html-apply/tmp/old"
touch -d '10 days ago' "$TMP/html-apply/tmp/old"
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/html-apply/tmp" --root-cache "$TMP/html-apply/cache" --root-trash "$TMP/html-apply/trash" --apply --yes --html "$TMP/html-apply.html" >/dev/null
grep -Fq '1 deleted' "$TMP/html-apply.html"
grep -Fq 'old' "$TMP/html-apply.html"

# A symlink used as a cleanup root is skipped and reported as a partial scan.
mkdir -p "$TMP/root-target"
ln -s "$TMP/root-target" "$TMP/root-link"
if "$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/root-link" --root-cache "$TMP/partial/cache" --root-trash "$TMP/partial/missing" >/dev/null 2>"$TMP/root-link.err"; then exit 1; fi
grep -Fq 'symlinked directory' "$TMP/root-link.err"

# Interactive cancellation leaves the selected file untouched.
mkdir -p "$TMP/cancel/tmp" "$TMP/cancel/cache" "$TMP/cancel/trash"
printf keep > "$TMP/cancel/tmp/old"
touch -d '10 days ago' "$TMP/cancel/tmp/old"
if printf '1\nNO\n' | script -qec "CLEANUP_TEST_MODE=1 '$ROOT/scripts/cleanup.sh' --root-tmp '$TMP/cancel/tmp' --root-cache '$TMP/cancel/cache' --root-trash '$TMP/cancel/trash' --apply" /dev/null >/dev/null 2>&1; then
  echo 'interactive cancellation should return a nonzero status' >&2
  exit 1
fi
test -f "$TMP/cancel/tmp/old"

# Interactive selection deletes only the chosen candidate, not its eligible neighbor.
mkdir -p "$TMP/select/tmp" "$TMP/select/cache" "$TMP/select/trash"
printf first > "$TMP/select/tmp/first"
printf second > "$TMP/select/tmp/second"
touch -d '10 days ago' "$TMP/select/tmp/first" "$TMP/select/tmp/second"
printf '1\nDELETE\n' | script -qec "CLEANUP_TEST_MODE=1 '$ROOT/scripts/cleanup.sh' --root-tmp '$TMP/select/tmp' --root-cache '$TMP/select/cache' --root-trash '$TMP/select/trash' --apply" /dev/null >/dev/null 2>&1
test "$(find "$TMP/select/tmp" -maxdepth 1 -type f | wc -l)" -eq 1


# A candidate that becomes too new after preview is skipped at apply time.
mkdir -p "$TMP/stale/tmp" "$TMP/stale/cache" "$TMP/stale/trash"
printf retain > "$TMP/stale/tmp/old"
touch -d '10 days ago' "$TMP/stale/tmp/old"
if { printf '1\n'; sleep 1; touch "$TMP/stale/tmp/old"; printf 'DELETE\n'; } | script -qec "CLEANUP_TEST_MODE=1 '$ROOT/scripts/cleanup.sh' --root-tmp '$TMP/stale/tmp' --root-cache '$TMP/stale/cache' --root-trash '$TMP/stale/trash' --apply" /dev/null >/dev/null 2>&1; then
  echo 'stale candidate should be skipped with a nonzero partial-apply status' >&2
  exit 1
fi
test -f "$TMP/stale/tmp/old"


# Explicit command-line retention overrides the loaded profile.
mkdir -p "$TMP/precedence/tmp" "$TMP/precedence/cache" "$TMP/precedence/trash"
printf recent > "$TMP/precedence/tmp/recent"
touch -d '2 minutes ago' "$TMP/precedence/tmp/recent"
printf 'DAYS_TMP=30\nDAYS_HOME=30\n' > "$TMP/precedence/profile.conf"
"$ROOT/scripts/cleanup.sh" --days-tmp 0 --profile "$TMP/precedence/profile.conf" --root-tmp "$TMP/precedence/tmp" --root-cache "$TMP/precedence/cache" --root-trash "$TMP/precedence/trash" --json "$TMP/precedence.json" >/dev/null
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["count"] == 1' "$TMP/precedence.json"

echo 'cleanup safety tests passed'


# Arbitrary Linux filename bytes must not crash UTF-8 JSON/HTML report writers.
mkdir -p "$TMP/invalid-utf8/tmp" "$TMP/invalid-utf8/cache" "$TMP/invalid-utf8/trash"
python3 - "$TMP/invalid-utf8/tmp" <<'PYINVALID'
import os,sys
path=os.fsencode(sys.argv[1])+b'/bad-\xff-name'
fd=os.open(path,os.O_CREAT|os.O_WRONLY,0o600)
os.write(fd,b'x')
os.close(fd)
os.utime(path,(1,1))
PYINVALID
"$ROOT/scripts/cleanup.sh" --root-tmp "$TMP/invalid-utf8/tmp" --root-cache "$TMP/invalid-utf8/cache" --root-trash "$TMP/invalid-utf8/trash" --json "$TMP/invalid-utf8.json" --html "$TMP/invalid-utf8.html" --log "$TMP/invalid-utf8.jsonl" >/dev/null
python3 - "$TMP/invalid-utf8.json" "$TMP/invalid-utf8.html" "$TMP/invalid-utf8.jsonl" "$TMP/invalid-utf8/tmp" <<'PYINVALIDCHECK'
import json,os,sys
expected=os.fsdecode(os.fsencode(sys.argv[4])+b'/bad-\xff-name')
report=json.load(open(sys.argv[1],encoding='utf-8'))
assert report['candidates'][0]['path']==expected
html=open(sys.argv[2],encoding='utf-8').read()
assert r'bad-\xff-name' in html
logged=json.loads(open(sys.argv[3],encoding='utf-8').read())
assert logged['candidates'][0]['path']==expected
PYINVALIDCHECK


# Security regression: any incomplete root scan must block the entire apply.
# A candidate in a successfully scanned root must remain untouched when
# another configured root is missing or cannot be completely scanned.
mkdir -p "$TMP/partial-apply/tmp" "$TMP/partial-apply/cache"
printf 'must survive partial scan' > "$TMP/partial-apply/tmp/old"
touch -d '10 days ago' "$TMP/partial-apply/tmp/old"
if "$ROOT/scripts/cleanup.sh" \
  --root-tmp "$TMP/partial-apply/tmp" \
  --root-cache "$TMP/partial-apply/cache" \
  --root-trash "$TMP/partial-apply/missing" \
  --apply --yes --json "$TMP/partial-apply.json" \
  >"$TMP/partial-apply.out" 2>"$TMP/partial-apply.err"; then
  echo 'apply must fail when any cleanup root cannot be completely scanned' >&2
  exit 1
fi
test -f "$TMP/partial-apply/tmp/old"
grep -Fq 'Warning: unavailable' "$TMP/partial-apply.err"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["partial_scan"] is True and d["count"] == 1' "$TMP/partial-apply.json"
grep -Fq 'No files were deleted' "$TMP/partial-apply.err"
