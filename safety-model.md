# Safety model

- Preview-only unless `--apply` is supplied.
- `--apply` requires an interactive `DELETE` confirmation or explicit `--yes`.
- Only direct regular-file children of three fixed cleanup roots are candidates.
- No recursive traversal, symlink following, privilege escalation, or arbitrary roots in normal mode.
- Reports and logs may disclose local paths; protect their permissions.
