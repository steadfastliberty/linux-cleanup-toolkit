# Linux Cleanup Toolkit

A conservative Bash cleanup assistant for Linux. It previews old regular files directly inside `/tmp`, `~/.cache`, and `~/.local/share/Trash/files`. It does not recurse into subdirectories, follow symlinks, use sudo, or touch personal documents or source projects.

## Usage

```bash
chmod +x scripts/cleanup.sh
./scripts/cleanup.sh                         # preview only
./scripts/cleanup.sh --days-tmp 14 --days-home 45 --json cleanup.json --html cleanup.html
./scripts/cleanup.sh --profile config/profiles.example.conf
./scripts/cleanup.sh --apply                 # asks for DELETE on an interactive terminal
./scripts/cleanup.sh --apply --yes            # explicit non-interactive confirmation
```

Defaults are 7 days for `/tmp` and 30 days for cache/trash. `--yes` requires `--apply`. Interactive apply lets you select candidate numbers before the final confirmation. `--root-*` options are disabled unless `CLEANUP_TEST_MODE=1` is set by the isolated test harness. Do not set that variable during normal use. Reports contain file paths; store them privately.

## Test

```bash
bash -n scripts/cleanup.sh
bash tests/test_cleanup.sh
```

## Safety model and limitations

Dry-run is the default. Apply rechecks file type and age immediately before unlinking. Filesystem changes can still race between checks and deletion; use this only on a trusted local system and inspect the preview. The utility intentionally excludes nested directories and does not estimate all filesystem reclaim effects (for example, open-but-deleted files).
