# Examples

Preview and create both machine-readable and browser-readable reports:

```bash
./scripts/cleanup.sh --json /tmp/cleanup.json --html /tmp/cleanup.html
```

Adjust retention without changing the fixed cleanup roots:

```bash
./scripts/cleanup.sh --days-tmp 14 --days-home 60
```
