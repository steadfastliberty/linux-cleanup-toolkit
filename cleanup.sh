#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_TMP=/tmp ROOT_CACHE="${HOME}/.cache" ROOT_TRASH="${HOME}/.local/share/Trash/files"
DAYS_TMP=7 DAYS_HOME=30 APPLY=0 YES=0 JSON='' HTML='' LOG='' PROFILE=''
usage(){ cat <<'TXT'
Usage: cleanup.sh [--apply [--yes]] [--days-tmp N] [--days-home N] [--json FILE] [--html FILE] [--log FILE]
Dry-run is the default. Only direct regular files in /tmp, ~/.cache and Trash/files are eligible.
TXT
}
while (($#)); do case "$1" in
 --profile) (($#>=2)) || exit 2; PROFILE=$2; shift 2;;
 --root-tmp|--root-cache|--root-trash)
  [[ ${CLEANUP_TEST_MODE:-0} == 1 ]] || { echo 'Root overrides are test-only' >&2; exit 2; }; (($#>=2)) || exit 2; case "$1" in --root-tmp) ROOT_TMP=$2;; --root-cache) ROOT_CACHE=$2;; --root-trash) ROOT_TRASH=$2;; esac; shift 2;;
 --days-tmp|--days-home|--json|--html|--log) (($#>=2)) || { echo "Missing value for $1" >&2; exit 2; }; case "$1" in --days-tmp) DAYS_TMP=$2;; --days-home) DAYS_HOME=$2;; --json) JSON=$2;; --html) HTML=$2;; --log) LOG=$2;; esac; shift 2;;
 --apply) APPLY=1; shift;; --yes) YES=1; shift;; -h|--help) usage; exit 0;; *) echo "Unknown option: $1" >&2; usage >&2; exit 2;; esac; done
if [[ -n $PROFILE ]]; then
 while IFS='=' read -r key value; do [[ -z $key || $key == \#* ]] && continue; case $key in DAYS_TMP) DAYS_TMP=$value;; DAYS_HOME) DAYS_HOME=$value;; *) echo "Unknown profile key: $key" >&2; exit 2;; esac; done < "$PROFILE"
fi
[[ $DAYS_TMP =~ ^[0-9]+$ && $DAYS_HOME =~ ^[0-9]+$ ]] || { echo 'Retention days must be non-negative integers' >&2; exit 2; }
(( ! YES || APPLY )) || { echo '--yes requires --apply' >&2; exit 2; }
(( ! APPLY || YES )) || [[ -t 0 ]] || { echo 'Non-interactive apply requires --yes' >&2; exit 2; }
CANDIDATES=$(mktemp); SELECTED=$(mktemp); trap 'rm -f "$CANDIDATES" "$SELECTED"' EXIT
for spec in "$ROOT_TMP"$'\t'"$DAYS_TMP"$'\t'tmp "$ROOT_CACHE"$'\t'"$DAYS_HOME"$'\t'cache "$ROOT_TRASH"$'\t'"$DAYS_HOME"$'\t'trash; do
 IFS=$'\t' read -r dir days label <<< "$spec"
 if [[ ! -d $dir || ! -r $dir || -L $dir ]]; then echo "Warning: unavailable or symlinked directory: $dir" >&2; continue; fi
 while IFS= read -r -d '' file; do printf '%s\0' "$file" >> "$CANDIDATES"; done < <(find "$dir" -mindepth 1 -maxdepth 1 -type f -mtime "+$((days-1))" -print0 2>/dev/null || true)
done
python3 - "$CANDIDATES" "$JSON" "$HTML" "$LOG" "$APPLY" <<'PY'
import datetime,html,json,os,sys
candidate_file,json_path,html_path,log_path,apply=sys.argv[1:]
paths=[os.fsdecode(x) for x in open(candidate_file,'rb').read().split(b'\0') if x]
items=[]
for path in paths:
 try:
  st=os.lstat(path)
  if os.path.isfile(path) and not os.path.islink(path): items.append({'path':path,'bytes':st.st_size})
 except OSError: pass
report={'generated_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'mode':'apply' if apply=='1' else 'dry-run','candidates':items,'count':len(items),'bytes':sum(x['bytes'] for x in items)}
if json_path:
 with open(json_path,'w',encoding='utf-8') as f: json.dump(report,f,indent=2,ensure_ascii=False)
if html_path:
 rows=''.join('<tr><td>'+html.escape(x['path'])+'</td><td>'+str(x['bytes'])+'</td></tr>' for x in items)
 with open(html_path,'w',encoding='utf-8') as f: f.write('<!doctype html><meta charset="utf-8"><title>Cleanup report</title><h1>Cleanup preview</h1><p>'+str(report['count'])+' candidates · '+str(report['bytes'])+' bytes</p><table><tr><th>Path</th><th>Bytes</th></tr>'+rows+'</table>')
if log_path:
 with open(log_path,'a',encoding='utf-8') as f: f.write(json.dumps(report,ensure_ascii=False)+'\n')
for item in items: print(f"CANDIDATE\t{item['bytes']}\t{item['path']}")
print(f"{'Apply' if apply=='1' else 'Dry run'}: {len(items)} files, {sum(x['bytes'] for x in items)} bytes eligible.")
PY
if (( APPLY )); then
 if (( YES )); then cp -- "$CANDIDATES" "$SELECTED"; else
  mapfile -d '' -t candidate_array < "$CANDIDATES"
  printf 'Select files to delete (comma-separated numbers or ALL):\n'
  for i in "${!candidate_array[@]}"; do printf '  %d) %s\n' "$((i+1))" "${candidate_array[$i]}"; done
  read -r -p 'Selection: ' selection
  if [[ $selection == ALL ]]; then cp -- "$CANDIDATES" "$SELECTED"; else
   IFS=, read -r -a chosen <<< "$selection"
   for index in "${chosen[@]}"; do [[ $index =~ ^[0-9]+$ ]] && (( index>=1 && index<=${#candidate_array[@]} )) || { echo 'Invalid selection' >&2; exit 2; }; printf '%s\0' "${candidate_array[$((index-1))]}" >> "$SELECTED"; done
  fi
  read -r -p 'Delete only the selected files? Type DELETE: ' answer; [[ $answer == DELETE ]] || { echo Cancelled; exit 1; }
 fi
 removed=0; failed=0; reclaimed=0
 while IFS= read -r -d '' file; do
  # Revalidate direct child, regular-file status, and age immediately before unlink.
  parent=$(dirname -- "$file"); base=$(basename -- "$file")
  case "$parent" in "$ROOT_TMP") min_days=$DAYS_TMP;; "$ROOT_CACHE"|"$ROOT_TRASH") min_days=$DAYS_HOME;; *) continue;; esac
  if [[ -f $file && ! -L $file ]] && find "$file" -maxdepth 0 -type f -mtime "+$((min_days-1))" -print -quit | grep -Fqx -- "$file"; then size=$(stat -c %s -- "$file" 2>/dev/null || echo 0); if rm -- "$file"; then ((removed+=1)); ((reclaimed+=size)); else ((failed+=1)); fi; else ((failed+=1)); fi
 done < "$SELECTED"
 echo "Removed $removed files; $failed skipped or failed; $reclaimed bytes reclaimed."
 if [[ -n $JSON || -n $HTML ]]; then python3 - "$JSON" "$HTML" "$removed" "$failed" "$reclaimed" <<'PYREPORT'
import html,json,sys
json_path,html_path,deleted,skipped,reclaimed=sys.argv[1:]
report={}
if json_path:
 with open(json_path,encoding='utf-8') as f: report=json.load(f)
 report.update(deleted_count=int(deleted),skipped_count=int(skipped),bytes_reclaimed=int(reclaimed),mode='apply')
 with open(json_path,'w',encoding='utf-8') as f: json.dump(report,f,indent=2,ensure_ascii=False)
if html_path:
 if not report and json_path: report=json.load(open(json_path,encoding='utf-8'))
 rows=''.join('<tr><td>'+html.escape(x['path'])+'</td><td>'+str(x['bytes'])+'</td></tr>' for x in report.get('candidates',[]))
 body=f"<!doctype html><meta charset=\"utf-8\"><title>Cleanup report</title><h1>Cleanup result</h1><p>{deleted} deleted · {skipped} skipped · {reclaimed} bytes reclaimed</p><table><tr><th>Candidate</th><th>Bytes</th></tr>{rows}</table>"
 with open(html_path,'w',encoding='utf-8') as f: f.write(body)
PYREPORT
 fi
 (( failed == 0 )) || exit 1
else echo 'Re-run with --apply and confirm to delete.'; fi
