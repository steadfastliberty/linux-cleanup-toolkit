# Linux Cleanup Toolkit

A conservative, terminal-first cleanup assistant for Linux. It previews old regular files directly inside three fixed locations:

- `/tmp` — 7 days by default
- `~/.cache` — 30 days by default
- `~/.local/share/Trash/files` — 30 days by default

It does not recurse into subdirectories, follow symlinks, use `sudo`, or inspect personal documents, downloads, desktop folders, or source projects.

## Requirements

- Linux with Bash 4 or newer
- GNU `find`, `stat`, and `rm`
- Python 3.8 or newer (standard library only; used for JSON and HTML reports)

No third-party Python packages are required.

## Quick start

```bash
git clone https://github.com/steadfastliberty/linux-cleanup-toolkit.git
cd linux-cleanup-toolkit
chmod +x scripts/cleanup.sh
./scripts/cleanup.sh
```

The first run is preview-only. Inspect the candidate list before choosing whether to delete anything.

## Usage

Preview with custom retention and reports:

```bash
./scripts/cleanup.sh --days-tmp 14 --days-home 45 \
  --json cleanup-report.json --html cleanup-report.html
```

Load the example profile:

```bash
./scripts/cleanup.sh --profile config/profiles.example.conf
```

Interactively choose candidates, then type `DELETE` to confirm:

```bash
./scripts/cleanup.sh --apply
```

Explicitly confirm all candidates in a non-interactive environment:

```bash
./scripts/cleanup.sh --apply --yes
```

Append activity records as JSON Lines:

```bash
./scripts/cleanup.sh --log cleanup-activity.jsonl
```

Run the isolated test suite:

```bash
bash -n scripts/cleanup.sh
bash -n tests/test_cleanup.sh
bash tests/test_cleanup.sh
```

## Retention and profiles

- `--days-tmp N` changes the `/tmp` retention threshold.
- `--days-home N` changes the cache and trash retention threshold.
- Values are whole non-negative days, capped at 36,500.
- A value of `0` means files older than one minute are eligible.
- The profile is a strict `key=value` file. Only `DAYS_TMP` and `DAYS_HOME` are accepted; it is parsed, never sourced as shell code. Explicit `--days-*` command-line values override profile values.

## Safety model

- Dry-run is the default; it never removes files.
- `--apply` requires an interactive selection and the exact word `DELETE`, unless `--yes` is explicitly supplied.
- `--yes` is rejected unless `--apply` is also present.
- Only direct regular-file children of the three fixed cleanup roots are considered.
- Symlinked roots, symlink entries, directories, and nested files are excluded.
- Test-only root overrides require `CLEANUP_TEST_MODE=1`; the test suite uses isolated temporary directories.
- A missing, unreadable, symlinked, or incompletely scanned root produces a warning and a nonzero partial-scan status. Other roots are still processed. Any apply attempt is refused before deletion if even one root cannot be completely scanned; partial-scan deletion is never allowed.
- The process sets `umask 077`; reports and logs can reveal local paths and are created privately by default.

The utility rechecks file type and age immediately before unlinking. As with ordinary path-based filesystem operations, a concurrent local process can still race between the final check and unlink. Run it only on a trusted local machine, inspect the preview, and keep backups of important data. This is a conservative cleanup helper, not a secure erasure tool or a guarantee of reclaimed disk space. Open-but-deleted files, filesystem snapshots, and filesystem-specific behavior can affect actual free-space changes.

## Reports

JSON reports include a UTC timestamp, mode, partial-scan status, candidate paths and sizes, candidate count, and estimated candidate bytes. Apply reports add deleted/skipped counts and bytes reclaimed according to file sizes at deletion time. HTML reports escape file paths before rendering. Activity logs are append-only JSON Lines records. Report files may contain sensitive local paths; keep them private.

## Limitations

- Linux/GNU userland is the supported target; BSD/macOS `find` behavior is not supported.
- The tool does not inspect nested cache directories.
- It does not estimate filesystem allocation overhead or guarantee that reported bytes become available to applications.
- It does not replace backups, package-manager cleanup, or a full system-maintenance strategy.

## Development

CI runs Bash syntax checks and the isolated safety/report tests on Ubuntu. The test suite never targets the host's real cleanup directories.

## License

MIT. See [LICENSE](LICENSE).
