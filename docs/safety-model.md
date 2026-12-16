# Safety model

## Scope

The normal-mode allowlist is fixed to direct children of `/tmp`, `~/.cache`, and `~/.local/share/Trash/files`. The tool does not recursively traverse those locations. A root that is missing, unreadable, symlinked, or only partially scanned is reported; scanning continues for the remaining roots and exits with a nonzero partial-scan status.

## Eligibility

A candidate must be a direct regular-file child of an allowlisted root and older than that root's configured retention threshold, measured from its last modification time. Symlink entries and directories are not candidates. The scanner uses NUL-delimited paths so whitespace, glob characters, tabs, and newlines do not split candidate names.

## Deletion controls

- Preview is the default.
- Interactive apply requires a selected candidate list followed by typing `DELETE`.
- Non-interactive apply requires both `--apply` and explicit `--yes`.
- A file is rechecked for direct-parent allowlist membership, regular-file status, and age immediately before unlinking.
- No privilege escalation is attempted.
- Arbitrary root overrides are accepted only when `CLEANUP_TEST_MODE=1` is set for isolated tests.

- If any cleanup root is unavailable or cannot be completely scanned, every apply mode is refused before file selection or deletion. No partial-scan apply override is provided.

The final check and unlink are separate filesystem operations. A concurrent local process could replace a path between them. The utility therefore makes a bounded, conservative deletion attempt, but does not claim race-free secure deletion. Do not run it in an adversarial local environment.

## Reports and privacy

Reports and logs include local paths. The process applies `umask 077` so newly created report files are private to the current user by default. Users should still store and share reports carefully.

## What this tool does not do

It does not recurse, follow symlinks, delete directories, inspect personal documents or source projects, use `sudo`, securely erase data, upload telemetry, or guarantee a specific amount of free-space recovery.
