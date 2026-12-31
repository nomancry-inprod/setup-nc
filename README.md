<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/y2k-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/brand/y2k-light.png">
    <img src="assets/brand/y2k-light.png" width="280" alt="setup-nc logo">
  </picture>
</p>

# setup-nc

Official GitHub Action and one-line installers for **[NC](https://github.com/nomancry-inprod/nomancry)** across Linux (`x86_64`, `arm64`), macOS (`arm64`, `x86_64`), and Windows (`x86_64`, `arm64`) with SHA-256 verification and runner tool caching.

## GitHub Action Usage

```yaml
- uses: nomancry-inprod/setup-nc@v1
  with:
    version: latest # or v0.0.44
- run: nc check --manifest nc.toml
- run: nc audit --sarif src/main.nc > nc.sarif
```

### Inputs

| Input | Default | Description |
| --- | --- | --- |
| `version` | `latest` | NC version to install (e.g. `v0.0.44`, `0.0.44`, or `latest`) |
| `github-token` | `${{ github.token }}` | GitHub token used to resolve the latest release without rate limits |
| `verify-sha256` | `"true"` | Verify the downloaded release archive against `SHA256SUMS` |
| `audit-pr` | `"false"` | Run `nc audit --diff --autonomy-gate` against `audit-base-ref` and append a capability summary to `GITHUB_STEP_SUMMARY` (Linux/macOS) |
| `audit-base-ref` | `"origin/main"` | Git base ref used when `audit-pr` is `"true"` |

### Outputs

| Output | Description |
| --- | --- |
| `version` | Resolved bare NC version (e.g. `0.0.44`) |
| `bin-path` | Absolute path to the installed `nc` binary |

### Capability Escalation Gate (`--autonomy-gate`)

```yaml
- run: nc audit --diff --autonomy-gate old/main.nc new/main.nc
```

Exits `0` when safe (no unexpected capability escalation) and `2` when human review is required.

To run this gate automatically on added/modified `.nc` files in a pull request and publish a summary table to `$GITHUB_STEP_SUMMARY` (Linux/macOS runners):

```yaml
- uses: actions/checkout@v4
  with:
    fetch-depth: 0
- uses: nomancry-inprod/setup-nc@v1
  with:
    audit-pr: "true"
    audit-base-ref: "origin/main"
```

## One-Line Installers

**macOS / Linux:**
```sh
curl -fsSL https://raw.githubusercontent.com/nomancry-inprod/setup-nc/main/install.sh | bash
```

**Windows (PowerShell):**
```powershell
irm https://raw.githubusercontent.com/nomancry-inprod/setup-nc/main/install.ps1 | iex
```

Both installers support pinning a version (e.g. `v0.0.44`), custom install prefixes, and dry-run inspection (`--dry-run` / `-DryRun`).
