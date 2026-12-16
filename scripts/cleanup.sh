#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
ROOT_TMP=/tmp ROOT_CACHE="${HOME}/.cache" ROOT_TRASH="${HOME}/.local/share/Trash/files"
DAYS_TMP=7 DAYS_HOME=30 CLI_DAYS_TMP='' CLI_DAYS_HOME='' CLI_DAYS_TMP_SET=0 CLI_DAYS_HOME_SET=0 APPLY=0 YES=0 JSON='' HTML='' LOG='' PROFILE='' ROOT_WARNINGS=0
usage(){ cat <<'TXT'
Usage: cleanup.sh [OPTIONS]
  --apply                 Delete selected candidates after explicit confirmation
  --yes                   Confirm all candidates (requires --apply)
  --days-tmp N            Retention for /tmp (default: 7 days; 0: older than 1 minute)
  --days-home N           Retention for cache/trash (default: 30 days; max: 36500)
  --profile FILE          Read DAYS_TMP and DAYS_HOME from a strict key=value file
  --json FILE             Write a JSON report
  --html FILE             Write a self-contained HTML report
  --log FILE              Append JSON Lines activity records
  -h, --help              Show this help
Dry-run is the default. Only direct regular files in the three fixed roots are eligible.
Root override flags are available only to isolated tests with CLEANUP_TEST_MODE=1.
TXT
}
while (($#)); do case "$1" in
 --profile) (($#>=2)) || exit 2; PROFILE=$2; shift 2;;
 --root-tmp|--root-cache|--root-trash)
  [[ ${CLEANUP_TEST_MODE:-0} == 1 ]] || { echo 'Root overrides are test-only' >&2; exit 2; }; (($#>=2)) || exit 2; case "$1" in --root-tmp) ROOT_TMP=$2;; --root-cache) ROOT_CACHE=$2;; --root-trash) ROOT_TRASH=$2;; esac; shift 2;;
 --days-tmp|--days-home|--json|--html|--log) (($#>=2)) || { echo "Missing value for $1" >&2; exit 2; }; case "$1" in --days-tmp) DAYS_TMP=$2; CLI_DAYS_TMP=$2; CLI_DAYS_TMP_SET=1;; --days-home) DAYS_HOME=$2; CLI_DAYS_HOME=$2; CLI_DAYS_HOME_SET=1;; --json) JSON=$2;; --html) HTML=$2;; --log) LOG=$2;; esac; shift 2;;
 --apply) APPLY=1; shift;; --yes) YES=1; shift;; -h|--help) usage; exit 0;; *) echo "Unknown option: $1" >&2; usage >&2; exit 2;; esac; done
if [[ -n $PROFILE ]]; then
 while IFS='=' read -r key value || [[ -n $key || -n $value ]]; do
  [[ -z $key && -z $value ]] && continue
  [[ $key == \#* ]] && continue
  case $key in DAYS_TMP) DAYS_TMP=$value;; DAYS_HOME) DAYS_HOME=$value;; *) echo "Unknown profile key: $key" >&2; exit 2;; esac
 done < "$PROFILE"
fi
# Explicit CLI values take precedence over profile defaults regardless of option order.
(( CLI_DAYS_TMP_SET == 0 )) || DAYS_TMP=$CLI_DAYS_TMP
(( CLI_DAYS_HOME_SET == 0 )) || DAYS_HOME=$CLI_DAYS_HOME
[[ $DAYS_TMP =~ ^[0-9]{1,5}$ && $DAYS_HOME =~ ^[0-9]{1,5}$ ]] || { echo 'Retention days must be non-negative integers with at most five digits' >&2; exit 2; }
(( 10#$DAYS_TMP <= 36500 && 10#$DAYS_HOME <= 36500 )) || { echo 'Retention days must not exceed 36500' >&2; exit 2; }
[[ -z $JSON || $JSON != "$HTML" ]] && [[ -z $JSON || $JSON != "$LOG" ]] && [[ -z $HTML || $HTML != "$LOG" ]] || { echo 'JSON, HTML, and log outputs must use different paths' >&2; exit 2; }
(( ! YES || APPLY )) || { echo '--yes requires --apply' >&2; exit 2; }
(( ! APPLY || YES )) || [[ -t 0 ]] || { echo 'Non-interactive apply requires --yes' >&2; exit 2; }
CANDIDATES=$(mktemp); SELECTED=$(mktemp); REPORT_DATA=$(mktemp); trap 'rm -f "$CANDIDATES" "$SELECTED" "$REPORT_DATA"' EXIT
for spec in "$ROOT_TMP"$'\t'"$DAYS_TMP" "$ROOT_CACHE"$'\t'"$DAYS_HOME" "$ROOT_TRASH"$'\t'"$DAYS_HOME"; do
 IFS=$'\t' read -r dir days <<< "$spec"
 if [[ ! -d $dir || ! -r $dir || -L $dir ]]; then
  echo "Warning: unavailable, unreadable, or symlinked directory: $dir" >&2
  ROOT_WARNINGS=1
  continue
 fi
 # -mmin avoids find's awkward negative -mtime boundary when retention is zero.
 age_minutes=$(( days == 0 ? 0 : days * 1440 - 1 ))
 if ! find "$dir" -mindepth 1 -maxdepth 1 -type f -mmin "+$age_minutes" -print0 >> "$CANDIDATES" 2>/dev/null; then
  echo "Warning: could not completely scan directory: $dir" >&2
  ROOT_WARNINGS=1
 fi
done
python3 - "$CANDIDATES" "$JSON" "$HTML" "$LOG" "$APPLY" "$REPORT_DATA" "$ROOT_WARNINGS" <<'PY'
import datetime,html,json,os,stat,sys
candidate_file,json_path,html_path,log_path,apply,report_data,root_warnings=sys.argv[1:]
paths=[os.fsdecode(x) for x in open(candidate_file,'rb').read().split(b'\0') if x]
output_paths={os.path.abspath(path) for path in (json_path,html_path,log_path) if path}
paths=[path for path in paths if os.path.abspath(path) not in output_paths]
with open(candidate_file,'wb') as candidate_stream:
 candidate_stream.write(b'\\0'.join(os.fsencode(path) for path in paths))
 if paths: candidate_stream.write(b'\\0')
items=[]
for path in paths:
 try:
  st=os.lstat(path)
  if stat.S_ISREG(st.st_mode): items.append({'path':path,'bytes':st.st_size})
 except OSError: pass
report={'generated_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'mode':'apply' if apply=='1' else 'dry-run','partial_scan':root_warnings=='1','candidates':items,'count':len(items),'bytes':sum(x['bytes'] for x in items)}
with open(report_data,'w',encoding='utf-8') as f: json.dump(report,f,indent=2,ensure_ascii=True)
if json_path:
 with open(json_path,'w',encoding='utf-8') as f: json.dump(report,f,indent=2,ensure_ascii=True)
if html_path:
 rows=''.join('<tr><td>'+html.escape(os.fsencode(x['path']).decode('utf-8','backslashreplace'))+'</td><td>'+str(x['bytes'])+'</td></tr>' for x in items)
 with open(html_path,'w',encoding='utf-8') as f: f.write('<!doctype html><meta charset="utf-8"><title>Cleanup report</title><h1>Cleanup preview</h1><p>'+str(report['count'])+' candidates · '+str(report['bytes'])+' bytes</p><p>Partial scan: '+('yes' if report['partial_scan'] else 'no')+'</p><table><tr><th>Path</th><th>Bytes</th></tr>'+rows+'</table>')
if log_path:
 with open(log_path,'a',encoding='utf-8') as f: f.write(json.dumps(report,ensure_ascii=True)+'\n')
for item in items: print(f"CANDIDATE\t{item['bytes']}\t{item['path'].encode('unicode_escape').decode('ascii')}")
print(f"{'Apply' if apply=='1' else 'Dry run'}: {len(items)} files, {sum(x['bytes'] for x in items)} bytes eligible.")
PY
# Fail closed: an incomplete scan makes the candidate set incomplete, so no
# deletion is safe even when the caller explicitly selected --apply --yes.
if (( APPLY && ROOT_WARNINGS )); then
 echo 'Refusing to delete files because one or more cleanup roots could not be completely scanned.' >&2
 echo 'No files were deleted.' >&2
 exit 1
fi

if (( APPLY )); then
 if (( YES )); then cp -- "$CANDIDATES" "$SELECTED"; else
  mapfile -d '' -t candidate_array < "$CANDIDATES"
  printf 'Select files to delete (comma-separated numbers or ALL):\n'
  for i in "${!candidate_array[@]}"; do printf '  %d) %q\n' "$((i+1))" "${candidate_array[$i]}"; done
  read -r -p 'Selection: ' selection
  if [[ $selection == ALL ]]; then cp -- "$CANDIDATES" "$SELECTED"; else
   IFS=, read -r -a chosen <<< "$selection"
   for index in "${chosen[@]}"; do [[ $index =~ ^[0-9]{1,6}$ ]] && (( 10#$index>=1 && 10#$index<=${#candidate_array[@]} )) || { echo 'Invalid selection' >&2; exit 2; }; printf '%s\0' "${candidate_array[$((10#$index-1))]}" >> "$SELECTED"; done
  fi
  read -r -p 'Delete only the selected files? Type DELETE: ' answer; [[ $answer == DELETE ]] || { echo Cancelled; exit 1; }
 fi
 removed=0; failed=0; reclaimed=0
 while IFS= read -r -d '' file; do
  # Revalidate direct child, regular-file status, and age immediately before unlink.
  parent=$(dirname -- "$file")
  case "$parent" in "$ROOT_TMP") min_days=$DAYS_TMP;; "$ROOT_CACHE"|"$ROOT_TRASH") min_days=$DAYS_HOME;; *) continue;; esac
  age_minutes=$(( min_days == 0 ? 0 : min_days * 1440 - 1 ))
  if [[ -f $file && ! -L $file ]] && [[ -n $(find "$file" -maxdepth 0 -type f -mmin "+$age_minutes" -printf x 2>/dev/null) ]]; then
   size=$(stat -c %s -- "$file" 2>/dev/null || echo 0)
   if rm -- "$file"; then removed=$((removed + 1)); reclaimed=$((reclaimed + size)); else failed=$((failed + 1)); fi
  else failed=$((failed + 1)); fi
 done < "$SELECTED"
 echo "Removed $removed files; $failed skipped or failed; $reclaimed bytes reclaimed."
 if [[ -n $JSON || -n $HTML || -n $LOG ]]; then python3 - "$JSON" "$HTML" "$LOG" "$removed" "$failed" "$reclaimed" "$REPORT_DATA" <<'PYREPORT'
import datetime,html,json,os,sys
json_path,html_path,log_path,deleted,skipped,reclaimed,report_data=sys.argv[1:]
with open(report_data,encoding='utf-8') as f: report=json.load(f)
report.update(deleted_count=int(deleted),skipped_count=int(skipped),bytes_reclaimed=int(reclaimed),mode='apply')
if json_path:
 with open(json_path,'w',encoding='utf-8') as f: json.dump(report,f,indent=2,ensure_ascii=True)
if html_path:
 rows=''.join('<tr><td>'+html.escape(os.fsencode(x['path']).decode('utf-8','backslashreplace'))+'</td><td>'+str(x['bytes'])+'</td></tr>' for x in report.get('candidates',[]))
 body=f"<!doctype html><meta charset=\"utf-8\"><title>Cleanup report</title><h1>Cleanup result</h1><p>{deleted} deleted · {skipped} skipped · {reclaimed} bytes reclaimed</p><table><tr><th>Candidate</th><th>Bytes</th></tr>{rows}</table>"
 with open(html_path,'w',encoding='utf-8') as f: f.write(body)
if log_path:
 event={'generated_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'event':'apply_result','partial_scan':report.get('partial_scan',False),'deleted_count':int(deleted),'skipped_count':int(skipped),'bytes_reclaimed':int(reclaimed)}
 with open(log_path,'a',encoding='utf-8') as f: f.write(json.dumps(event,ensure_ascii=True)+'\n')
PYREPORT
 fi
 (( failed == 0 )) || exit 1
else echo 'Re-run with --apply and confirm to delete.'; fi
(( ROOT_WARNINGS == 0 )) || exit 1
