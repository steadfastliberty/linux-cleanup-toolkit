# Examples

Preview and create machine-readable and browser-readable reports:

```bash
./scripts/cleanup.sh --json /tmp/cleanup.json --html /tmp/cleanup.html
```

Adjust retention without changing the fixed cleanup roots:

```bash
./scripts/cleanup.sh --days-tmp 14 --days-home 60
```

Use the checked-in example profile:

```bash
./scripts/cleanup.sh --profile config/profiles.example.conf
```

Interactively select files to remove:

```bash
./scripts/cleanup.sh --apply
```

For unattended use, the explicit `--yes` flag confirms every eligible candidate and should be used only after reviewing the same preview policy:

```bash
./scripts/cleanup.sh --apply --yes
```
