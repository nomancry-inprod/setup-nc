# AGENTS.md: `nomancry-inprod/setup-nc`

Instructions for AI coding agents and automated contributors working in this repository.

## 1. Repository Purpose & Invariants

`nomancry-inprod/setup-nc` provides the official composite GitHub Action and one-line installer scripts for **[NC](https://github.com/nomancry-inprod/nomancry)** across Linux (`x86_64`, `arm64`), macOS (`arm64`, `x86_64`), and Windows (`x86_64`, `arm64`).

**Non-negotiable invariants:**
- **SHA-256 verification:** Release archives downloaded by `action.yml`, `install.sh`, and `install.ps1` MUST be verified against `SHA256SUMS` from `https://github.com/nomancry-inprod/nomancry/releases/` before extraction or installation (only bypassable via explicit `verify-sha256: "false"` input in `action.yml`).
- **Release source:** All release downloads and API queries MUST target `nomancry-inprod/nomancry`.
- **Tool caching (GitHub Action):** `action.yml` caches installed binaries under `${RUNNER_TOOL_CACHE}/nc/<version>/<arch>`, appends the install directory to `GITHUB_PATH`, and exports `version` and `bin-path` outputs.
- **Cross-platform support:** Keep Unix (`action.yml` bash step, `install.sh`) and Windows (`action.yml` pwsh step, `install.ps1`) behavior aligned.
- **Temporary cleanup:** Downloaded archives and `SHA256SUMS` are written to temporary directories and removed on exit.

## 2. Repository Map

| Path | Purpose |
| --- | --- |
| `action.yml` | Composite GitHub Action (`nomancry-inprod/setup-nc@v1`) supporting Linux, macOS, and Windows with SHA-256 verification and `RUNNER_TOOL_CACHE` |
| `install.sh` | POSIX/bash one-line installer for Linux (`x86_64`, `arm64`) and macOS (`x86_64`, `arm64`), supports `--version`, `--prefix`, `--from-source`, `--dry-run` |
| `install.ps1` | PowerShell one-line installer for Windows (`x86_64`, `arm64`), supports `-Version`, `-Prefix`, `-DryRun` |
| `assets/brand/` | Brand banner (`banner.jpg`) and logo (`logo.png`) |
| `README.md` | Public usage documentation for the GitHub Action and one-line installers |

## 3. Local Verification Commands

Run before opening any pull request:

```sh
# 1. Bash syntax check for install.sh
bash -n install.sh

# 2. Dry-run check for install.sh (no downloads or filesystem writes)
bash install.sh --dry-run

# 3. Validate action.yml YAML structure
python3 -c "import yaml; data = yaml.safe_load(open('action.yml')); assert 'runs' in data and 'inputs' in data; print('action.yml OK')"

# 4. PowerShell syntax check (when pwsh is installed)
pwsh -NoProfile -Command "\$e=\$null; [void][System.Management.Automation.Language.Parser]::ParseFile('install.ps1', [ref]\$null, [ref]\$e); if (\$e) { \$e; exit 1 }; Write-Host 'install.ps1 OK'"
```

## 4. Versioning Rule (`MAJOR.FEATURE.HOTFIX`)

- Releases follow **`MAJOR.FEATURE.HOTFIX` (`X.Y.Z`)**:
  - `MAJOR` (`X`): breaking Action input/output changes or installer flag removals.
  - `FEATURE` (`Y`): backward-compatible new inputs, outputs, platforms, or installer options.
  - `HOTFIX` (`Z`): backward-compatible bug fixes, security patches, or checksum/URL fixes.
- **No autonomous releases:** Agents MUST NOT autonomously bump versions, move major tags (e.g. `v1`), create Git tags, or publish releases without explicit human approval.

## 5. Branding Rules

- Use **strict `nc` / `nomancry-inprod` / `.nc`-only branding** in all new documentation, Action metadata, installer scripts, examples, and commit messages.
- Do not introduce legacy compiler/org names or `.isr` extensions.
- **Known cleanup debt (track in a separate code PR, not docs-only PRs):**
  - `action.yml` still contains legacy display strings (`"Setup Isurus"`, `"Install Isurus"`).
  - `install.sh` and `install.ps1` still contain legacy binary/asset/env identifiers (`isurus`, `ISURUS_VERSION`, `ISURUS_PREFIX`).

## 6. Pull Request & Merge Workflow

1. Branch from `main` using a descriptive branch name (e.g., `docs/agents-and-readme-sync`, `fix/installer-nc-naming`).
2. Make minimal, focused changes; self-review `git diff` before committing.
3. For **docs-only** commits, include `[skip ci]` in the commit message.
4. Open a pull request against `main` and merge via squash-merge with branch deletion:
   ```sh
   gh pr merge --squash --delete-branch
   ```
5. Remove any temporary local clones or scratch artifacts after merging.
