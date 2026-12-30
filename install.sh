#!/usr/bin/env bash
# Nomancry one-command installer for Linux (x86_64/aarch64) and macOS (x86_64/arm64).
# Repository: https://github.com/nomancry-inprod/nomancry
#
# Wrapped in main() so a truncated `curl | sh` stream never executes partially.

set -eu

REPO="nomancry-inprod/nomancry"
GITHUB_BASE_URL="${NC_GITHUB_BASE_URL:-https://github.com}"
DEFAULT_VERSION="latest"
DEFAULT_PREFIX="${HOME:-/usr/local}/.local"

usage() {
    cat <<'EOF'
Usage: install.sh [OPTIONS]

Install the Nomancry compiler binary from GitHub Releases or build from source.
If no prebuilt binary is published for the current platform (HTTP 404), the
installer automatically falls back to building the requested release tag from
source with cargo.

Options:
  --version <ver>    Release version to install (e.g. 0.0.41, v0.0.41, or latest)
                     [default: latest; env: NC_VERSION]
  --prefix <dir>     Installation prefix; binary installs to <dir>/bin/nc
                     [default: $HOME/.local; env: NC_PREFIX]
  --from-source      Build and install from source using cargo
  --no-modify-path   Do not edit shell profile files to add <prefix>/bin to PATH
                     [env: NC_NO_MODIFY_PATH=1]
  --dry-run          Print detected OS/arch, URLs, and install plan without
                     downloading or modifying any files
  -q, --quiet        Suppress informational output (errors still print)
  -h, --help         Show this help message and exit

Examples:
  curl -fsSL https://raw.githubusercontent.com/nomancry-inprod/setup-nc/main/install.sh | sh
  sh install.sh --version v0.0.41 --prefix /usr/local
  sh install.sh --from-source --prefix "$HOME/.local"
  sh install.sh --dry-run
EOF
}

is_rich_term() {
    case "${NC_DISPLAY:-}" in
        rich) return 0 ;;
        plain) return 1 ;;
    esac
    [ -t 1 ] && [ "${TERM:-}" != "dumb" ]
}

use_color() {
    is_rich_term || return 1
    [ -z "${NO_COLOR:-}" ] || return 1
    return 0
}

theme_colors() {
    theme="$(printf '%s' "${NC_THEME:-ocean}" | tr '[:upper:]' '[:lower:]')"
    case "$theme" in
        black-ocean|blackocean|abyss|dark)
            C_BRAND='\033[1;38;2;103;232;249m'
            C_DEEP='\033[1;38;2;2;132;199m'
            C_OK='\033[1;38;2;16;185;129m'
            C_ERR='\033[1;38;2;239;68;68m'
            C_MUTED='\033[38;2;100;116;139m'
            ;;
        mono|monochrome)
            C_BRAND='\033[1m'
            C_DEEP='\033[1m'
            C_OK='\033[1m'
            C_ERR='\033[1m'
            C_MUTED='\033[2m'
            ;;
        *)
            C_BRAND='\033[1;36m'
            C_DEEP='\033[1;34m'
            C_OK='\033[1;32m'
            C_ERR='\033[1;31m'
            C_MUTED='\033[2m'
            ;;
    esac
    C_RST='\033[0m'
}

print_banner() {
    [ "${QUIET:-0}" -eq 0 ] || return 0
    is_rich_term || return 0
    if use_color; then
        theme_colors
    else
        C_BRAND=''; C_DEEP=''; C_OK=''; C_ERR=''; C_MUTED=''; C_RST=''
    fi
    if [ -n "${NC_ASCII:-}" ]; then
        printf '%b[NOMANCRY]%b %binstaller%b\n' "$C_BRAND" "$C_RST" "$C_MUTED" "$C_RST"
    else
        printf '%b ╔╗╔ ╔═╗ ╔╦╗ ╔═╗ ╔╗╔ ╔═╗ ╦═╗ ╦ ╦%b\n' "$C_BRAND" "$C_RST"
        printf '%b ║║║ ║ ║ ║║║ ╠═╣ ║║║ ║   ╠╦╝ ╚╦╝%b\n' "$C_DEEP" "$C_RST"
        printf '%b ╝╚╝ ╚═╝ ╩ ╩ ╩ ╩ ╝╚╝ ╚═╝ ╩╚═  ╩ %b  %binstaller%b\n' "$C_DEEP" "$C_RST" "$C_MUTED" "$C_RST"
        printf '%b ───────────────────────────────────────%b\n' "$C_MUTED" "$C_RST"
    fi
}

log() {
    [ "${QUIET:-0}" -eq 0 ] || return 0
    if is_rich_term; then
        if use_color; then
            theme_colors
            printf '  %b%9s%b %s\n' "$C_BRAND" "nc" "$C_RST" "$*"
        else
            printf '  %9s %s\n' "nc" "$*"
        fi
    else
        printf 'nc-install: %s\n' "$*"
    fi
}

log_ok() {
    [ "${QUIET:-0}" -eq 0 ] || return 0
    if is_rich_term; then
        if use_color; then
            theme_colors
            printf '  %b%9s%b %s\n' "$C_OK" "done" "$C_RST" "$*"
        else
            printf '  %9s %s\n' "done" "$*"
        fi
    else
        printf 'nc-install: %s\n' "$*"
    fi
}

err() {
    if is_rich_term && use_color; then
        theme_colors
        printf '  %b%9s%b %s\n' "$C_ERR" "error" "$C_RST" "$*" >&2
    else
        printf 'nc-install: error: %s\n' "$*" >&2
    fi
    exit 1
}

normalize_version() {
    raw="$1"
    if [ -z "$raw" ]; then
        err "--version requires a non-empty value"
    fi
    case "$raw" in
        latest) printf 'latest' ;;
        v*) printf '%s' "$raw" ;;
        *) printf 'v%s' "$raw" ;;
    esac
}

detect_platform() {
    raw_os="$(uname -s 2>/dev/null || printf 'unknown')"
    raw_arch="$(uname -m 2>/dev/null || printf 'unknown')"

    case "$raw_os" in
        Linux) OS_NAME="linux" ;;
        Darwin) OS_NAME="macos" ;;
        *) err "unsupported operating system: $raw_os (use install.ps1 on Windows)" ;;
    esac

    case "$raw_arch" in
        x86_64|amd64) ARCH_NAME="x86_64" ;;
        arm64|aarch64) ARCH_NAME="arm64" ;;
        *) err "unsupported CPU architecture: $raw_arch" ;;
    esac

    ASSET="nc-${OS_NAME}-${ARCH_NAME}.tar.gz"
}

check_downloader() {
    if command -v curl >/dev/null 2>&1; then
        DOWNLOADER="curl"
    elif command -v wget >/dev/null 2>&1; then
        DOWNLOADER="wget"
    else
        err "neither curl nor wget is installed"
    fi
}

download_file() {
    dl_url="$1"
    dl_dest="$2"
    if [ "$DOWNLOADER" = "curl" ]; then
        case "$dl_url" in
            https://*) curl -fsSL --proto '=https' --tlsv1.2 "$dl_url" -o "$dl_dest" ;;
            *)         curl -fsSL "$dl_url" -o "$dl_dest" ;;
        esac
    else
        wget -qO "$dl_dest" "$dl_url"
    fi
}

# Downloads a release asset and distinguishes HTTP 404 (returns 44) from other errors.
download_asset_checked() {
    dl_url="$1"
    dl_dest="$2"

    if [ "$DOWNLOADER" = "curl" ]; then
        case "$dl_url" in
            https://*) http_code="$(curl -sSL --proto '=https' --tlsv1.2 -w '%{http_code}' -o "$dl_dest" "$dl_url" || true)" ;;
            *)         http_code="$(curl -sSL -w '%{http_code}' -o "$dl_dest" "$dl_url" || true)" ;;
        esac
        case "$http_code" in
            200) return 0 ;;
            404) rm -f "$dl_dest"; return 44 ;;
            *)   rm -f "$dl_dest"; err "failed to download ${dl_url} (HTTP ${http_code:-000})" ;;
        esac
    else
        err_log="${dl_dest}.wget.err"
        if wget --server-response -qO "$dl_dest" "$dl_url" 2>"$err_log"; then
            rm -f "$err_log"
            return 0
        fi
        if grep -qE 'HTTP/[0-9.]+ 404' "$err_log"; then
            rm -f "$dl_dest" "$err_log"
            return 44
        fi
        rm -f "$dl_dest" "$err_log"
        err "failed to download ${dl_url}"
    fi
}

resolve_release_tag() {
    req_ver="$1"
    if [ "$req_ver" != "latest" ]; then
        printf '%s' "$req_ver"
        return 0
    fi

    latest_url="${GITHUB_BASE_URL}/${REPO}/releases/latest"
    if [ "$DOWNLOADER" = "curl" ]; then
        case "$latest_url" in
            https://*) effective_url="$(curl -fsSL --proto '=https' --tlsv1.2 -o /dev/null -w '%{url_effective}' "$latest_url")" ;;
            *)         effective_url="$(curl -fsSL -o /dev/null -w '%{url_effective}' "$latest_url")" ;;
        esac
        res_tag="${effective_url##*/}"
    else
        effective_url="$(wget --max-redirect=0 --server-response -O /dev/null "$latest_url" 2>&1 \
            | awk 'tolower($1) == "location:" { print $2; exit }' \
            | tr -d '\r')"
        res_tag="${effective_url##*/}"
    fi

    if [ -z "$res_tag" ] || [ "$res_tag" = "latest" ] || [ "$res_tag" = "releases" ]; then
        err "could not resolve latest release tag from ${latest_url}"
    fi
    printf '%s' "$res_tag"
}

require_cargo() {
    ctx="$1"
    if command -v cargo >/dev/null 2>&1; then
        return 0
    fi
    if [ "$OS_NAME" = "macos" ]; then
        err "cargo is required to ${ctx}. Install Rust from https://rustup.rs or install via Homebrew: brew install nomancry-inprod/tap/nc"
    else
        err "cargo is required to ${ctx}. Install Rust from https://rustup.rs"
    fi
}

# Atomically installs the binary via a temporary file in the destination directory.
atomic_install_bin() {
    src_bin="$1"
    mkdir -p "$BIN_DIR"
    staged_bin="${DEST_BIN}.tmp.$$"
    if command -v install >/dev/null 2>&1; then
        install -m 0755 "$src_bin" "$staged_bin"
    else
        cp "$src_bin" "$staged_bin"
        chmod 0755 "$staged_bin"
    fi
    mv -f "$staged_bin" "$DEST_BIN"
}

verify_installed_bin() {
    if installed_ver="$("$DEST_BIN" --version 2>&1)"; then
        log "verified: ${installed_ver}"
    else
        err "installed binary at ${DEST_BIN} failed to execute (--version check failed)"
    fi
}

install_from_source_tag() {
    src_tag="$1"
    work_tmp="$2"

    require_cargo "build Nomancry ${src_tag} from source"

    src_url="${GITHUB_BASE_URL}/${REPO}/archive/refs/tags/${src_tag}.tar.gz"
    src_archive="${work_tmp}/nomancry-${src_tag}.tar.gz"
    src_extract="${work_tmp}/src"
    mkdir -p "$src_extract"

    log "downloading source archive ${src_url}"
    download_file "$src_url" "$src_archive"

    log "extracting source archive for ${src_tag}"
    tar -xzf "$src_archive" -C "$src_extract"

    manifest="$(find "$src_extract" -maxdepth 2 -type f -name 'Cargo.toml' | head -n 1 || true)"
    if [ -z "$manifest" ]; then
        err "source archive for ${src_tag} did not contain Cargo.toml"
    fi
    src_dir="$(dirname "$manifest")"

    log "building Nomancry ${src_tag} from source with cargo build --release --locked..."
    if [ -f "${src_dir}/Cargo.lock" ]; then
        (cd "$src_dir" && cargo build --release --locked)
    else
        (cd "$src_dir" && cargo build --release)
    fi

    built_bin="${src_dir}/target/release/nc"
    if [ ! -f "$built_bin" ]; then
        err "cargo build succeeded but ${built_bin} was not found"
    fi

    atomic_install_bin "$built_bin"
    log_ok "installed ${DEST_BIN} (built from source ${src_tag})"
}

compute_sha256() {
    file="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$file" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$file" | awk '{print $1}'
    else
        err "neither sha256sum nor shasum is available to verify SHA-256 checksums"
    fi
}

verify_checksum() {
    archive_path="$1"
    asset_name="$2"
    sums_path="$3"

    expected="$(awk -v target="$asset_name" '
        {
            file = $2
            sub(/^\*/, "", file)
            if (file == target) { print $1; exit }
        }
    ' "$sums_path")"

    if [ -z "$expected" ]; then
        err "no SHA-256 entry found for ${asset_name} in SHA256SUMS"
    fi

    actual="$(compute_sha256 "$archive_path")"
    if [ "$actual" != "$expected" ]; then
        err "SHA-256 mismatch for ${asset_name}: expected ${expected}, got ${actual}"
    fi
    log "SHA-256 verified for ${asset_name}"
}

check_c_compiler() {
    if command -v cc >/dev/null 2>&1; then
        log "C compiler detected: $(command -v cc)"
    elif command -v gcc >/dev/null 2>&1; then
        log "C compiler detected: $(command -v gcc) (note: install a 'cc' symlink if needed)"
    elif command -v clang >/dev/null 2>&1; then
        log "C compiler detected: $(command -v clang) (note: install a 'cc' symlink if needed)"
    else
        log "warning: no C compiler ('cc') found on PATH. Nomancry emits ISO C99 and requires cc/gcc/clang to build native binaries."
    fi
}

detect_shell_profile() {
    shell_name="$(basename "${SHELL:-sh}")"
    home_dir="${HOME:-}"
    [ -n "$home_dir" ] || return 1

    case "$shell_name" in
        zsh)
            PROFILE_FILE="${ZDOTDIR:-$home_dir}/.zshrc"
            PROFILE_SHELL="zsh"
            ;;
        bash)
            if [ "$OS_NAME" = "macos" ] && [ ! -f "${home_dir}/.bashrc" ]; then
                PROFILE_FILE="${home_dir}/.bash_profile"
            else
                PROFILE_FILE="${home_dir}/.bashrc"
            fi
            PROFILE_SHELL="bash"
            ;;
        fish)
            PROFILE_FILE="${XDG_CONFIG_HOME:-$home_dir/.config}/fish/config.fish"
            PROFILE_SHELL="fish"
            ;;
        *)
            PROFILE_FILE="${home_dir}/.profile"
            PROFILE_SHELL="sh"
            ;;
    esac
    return 0
}

configure_path() {
    target_bin_dir="$1"

    case ":${PATH:-}:" in
        *":${target_bin_dir}:"*)
            log "${target_bin_dir} is already on PATH."
            return 0
            ;;
    esac

    # Skip modifying shell profiles when opted out or running in CI.
    if [ "${NO_MODIFY_PATH:-0}" -eq 1 ] || [ -n "${CI:-}" ] || [ -n "${GITHUB_ACTIONS:-}" ]; then
        log "add ${target_bin_dir} to your PATH:"
        log "  export PATH=\"${target_bin_dir}:\$PATH\""
        return 0
    fi

    if ! detect_shell_profile; then
        log "add ${target_bin_dir} to your PATH:"
        log "  export PATH=\"${target_bin_dir}:\$PATH\""
        return 0
    fi

    case "$target_bin_dir" in
        "${HOME}"/*)
            path_expr="\$HOME/${target_bin_dir#"${HOME}"/}"
            ;;
        *)
            path_expr="${target_bin_dir}"
            ;;
    esac

    if [ -f "$PROFILE_FILE" ] && (grep -Fq "$target_bin_dir" "$PROFILE_FILE" || grep -Fq "$path_expr" "$PROFILE_FILE"); then
        log "PATH entry already present in ${PROFILE_FILE}; restart your shell or run:"
        log "  export PATH=\"${target_bin_dir}:\$PATH\""
        return 0
    fi

    mkdir -p "$(dirname "$PROFILE_FILE")"
    if [ "$PROFILE_SHELL" = "fish" ]; then
        {
            printf '\n# Added by Nomancry installer\n'
            printf 'fish_add_path "%s"\n' "$path_expr"
        } >> "$PROFILE_FILE"
    else
        {
            printf '\n# Added by Nomancry installer\n'
            printf 'export PATH="%s:$PATH"\n' "$path_expr"
        } >> "$PROFILE_FILE"
    fi

    log "added ${target_bin_dir} to ${PROFILE_FILE}"
    log "to use nc in this shell now, run:"
    if [ "$PROFILE_SHELL" = "fish" ]; then
        log "  source ${PROFILE_FILE}"
    else
        log "  export PATH=\"${target_bin_dir}:\$PATH\""
    fi
}

main() {
    VERSION="${NC_VERSION:-$DEFAULT_VERSION}"
    VERSION_EXPLICIT=0
    if [ -n "${NC_VERSION:-}" ]; then
        VERSION_EXPLICIT=1
    fi
    PREFIX="${NC_PREFIX:-$DEFAULT_PREFIX}"
    FROM_SOURCE=0
    DRY_RUN=0
    QUIET=0
    NO_MODIFY_PATH=0
    if [ "${NC_NO_MODIFY_PATH:-0}" = "1" ]; then
        NO_MODIFY_PATH=1
    fi

    # Parse CLI flags
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --version)
                [ "$#" -ge 2 ] || err "--version requires an argument"
                VERSION="$2"
                VERSION_EXPLICIT=1
                shift 2
                ;;
            --version=*)
                VERSION="${1#*=}"
                VERSION_EXPLICIT=1
                shift
                ;;
            --prefix)
                [ "$#" -ge 2 ] || err "--prefix requires an argument"
                PREFIX="$2"
                shift 2
                ;;
            --prefix=*)
                PREFIX="${1#*=}"
                shift
                ;;
            --from-source)
                FROM_SOURCE=1
                shift
                ;;
            --no-modify-path)
                NO_MODIFY_PATH=1
                shift
                ;;
            --dry-run)
                DRY_RUN=1
                shift
                ;;
            -q|--quiet)
                QUIET=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                err "unknown option: $1 (run with --help for usage)"
                ;;
        esac
    done

    print_banner
    detect_platform
    VERSION="$(normalize_version "$VERSION")"
    BIN_DIR="${PREFIX%/}/bin"
    DEST_BIN="${BIN_DIR}/nc"

    if [ "$VERSION" = "latest" ]; then
        BASE_URL="${GITHUB_BASE_URL}/${REPO}/releases/latest/download"
    else
        BASE_URL="${GITHUB_BASE_URL}/${REPO}/releases/download/${VERSION}"
    fi
    ASSET_URL="${BASE_URL}/${ASSET}"
    SUMS_URL="${BASE_URL}/SHA256SUMS"

    if [ "$DRY_RUN" -eq 1 ]; then
        log "mode: $([ "$FROM_SOURCE" -eq 1 ] && printf 'from-source' || printf 'binary-release')"
        log "detected os: ${OS_NAME}"
        log "detected arch: ${ARCH_NAME}"
        log "version: ${VERSION}"
        log "prefix: ${PREFIX}"
        log "destination: ${DEST_BIN}"
        if [ "$FROM_SOURCE" -eq 1 ]; then
            if [ -f "Cargo.toml" ] && [ "$VERSION_EXPLICIT" -eq 0 ]; then
                log "command: cargo build --release && install -m 0755 target/release/nc ${DEST_BIN}"
            else
                log "source archive: ${GITHUB_BASE_URL}/${REPO}/archive/refs/tags/${VERSION}.tar.gz"
                log "command: cargo build --release --locked && install -m 0755 target/release/nc ${DEST_BIN}"
            fi
        else
            log "asset: ${ASSET}"
            log "asset url: ${ASSET_URL}"
            log "checksum url: ${SUMS_URL}"
            log "source fallback: enabled (builds release tag from source with cargo if prebuilt asset returns HTTP 404)"
        fi
        check_c_compiler
        if [ "$NO_MODIFY_PATH" -eq 1 ]; then
            log "path update: skipped (--no-modify-path)"
        else
            log "path update: automatic if ${BIN_DIR} is not on PATH"
        fi
        exit 0
    fi

    if [ "$FROM_SOURCE" -eq 1 ]; then
        if [ -f "Cargo.toml" ] && [ "$VERSION_EXPLICIT" -eq 0 ]; then
            require_cargo "--from-source installation"
            log "building Nomancry from local checkout with cargo build --release..."
            if [ -f "Cargo.lock" ]; then
                cargo build --release --locked
            else
                cargo build --release
            fi
            [ -f "target/release/nc" ] || err "cargo build succeeded but target/release/nc was not found"
            atomic_install_bin "target/release/nc"
            log_ok "installed ${DEST_BIN}"
        else
            check_downloader
            TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/nc-install.XXXXXX")"
            trap 'rm -rf "$TMP_DIR"' EXIT INT TERM
            RESOLVED_TAG="$(resolve_release_tag "$VERSION")"
            install_from_source_tag "$RESOLVED_TAG" "$TMP_DIR"
        fi
        verify_installed_bin
        check_c_compiler
        configure_path "$BIN_DIR"
        exit 0
    fi

    check_downloader
    TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/nc-install.XXXXXX")"
    trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

    ARCHIVE_PATH="${TMP_DIR}/${ASSET}"
    SUMS_PATH="${TMP_DIR}/SHA256SUMS"

    log "downloading ${ASSET_URL}"
    DL_RC=0
    download_asset_checked "$ASSET_URL" "$ARCHIVE_PATH" || DL_RC=$?

    if [ "$DL_RC" -eq 44 ]; then
        RESOLVED_TAG="$(resolve_release_tag "$VERSION")"
        log "no prebuilt binary (${ASSET}) published for ${RESOLVED_TAG}; falling back to building from source"
        install_from_source_tag "$RESOLVED_TAG" "$TMP_DIR"
        verify_installed_bin
        check_c_compiler
        configure_path "$BIN_DIR"
        exit 0
    fi

    log "downloading ${SUMS_URL}"
    download_file "$SUMS_URL" "$SUMS_PATH"

    verify_checksum "$ARCHIVE_PATH" "$ASSET" "$SUMS_PATH"

    log "extracting ${ASSET}"
    tar -xzf "$ARCHIVE_PATH" -C "$TMP_DIR"

    SRC_BIN="$(find "$TMP_DIR" -maxdepth 3 -type f -name "nc" | head -n 1 || true)"
    if [ -z "$SRC_BIN" ]; then
        err "extracted archive did not contain an 'nc' binary"
    fi

    atomic_install_bin "$SRC_BIN"
    log_ok "installed ${DEST_BIN}"

    verify_installed_bin
    check_c_compiler
    configure_path "$BIN_DIR"
}

main "$@"
