#!/usr/bin/env bash
#
# config.sh - Shared configuration for stack CLI
#
# All values can be overridden via environment variables or ~/.config/stack/stack.conf.
#
# Usage:
#   source "${STACK_ROOT}/lib/config.sh"

# Prevent double-sourcing
[[ -n "${_STACK_CONFIG_LOADED:-}" ]] && return
_STACK_CONFIG_LOADED=1

# =============================================================================
# Version
# =============================================================================

STACK_VERSION="${STACK_VERSION:-0.1.0}"

# =============================================================================
# Paths
# =============================================================================

STACK_CONFIG_DIR="${STACK_CONFIG_DIR:-${HOME}/.config/stack}"
STACK_SITES_DIR="${STACK_SITES_DIR:-${STACK_CONFIG_DIR}/sites}"
STACK_LOGS_DIR="${STACK_LOGS_DIR:-${STACK_CONFIG_DIR}/logs}"
STACK_CADDYFILE="${STACK_CADDYFILE:-${STACK_CONFIG_DIR}/Caddyfile}"
STACK_FPM_SOCKET="${STACK_FPM_SOCKET:-${STACK_CONFIG_DIR}/php-fpm.sock}"

# Homebrew prefix (Apple Silicon vs Intel)
HOMEBREW_PREFIX="${HOMEBREW_PREFIX:-$(brew --prefix 2>/dev/null || echo /opt/homebrew)}"

# =============================================================================
# Defaults
# =============================================================================

STACK_TLD="${STACK_TLD:-test}"
PHP_DEFAULT_VERSION="${PHP_DEFAULT_VERSION:-8.4}"
PHP_SUPPORTED_VERSIONS=(8.1 8.2 8.3 8.4 8.5)
CADDY_HTTP_PORT="${CADDY_HTTP_PORT:-80}"
CADDY_HTTPS_PORT="${CADDY_HTTPS_PORT:-443}"

# =============================================================================
# User config overrides (loaded AFTER defaults)
# =============================================================================

# stack.conf is a bash-sourceable key=value file.
# Any variable above can be overridden:
#   STACK_TLD="dev"
#   PHP_DEFAULT_VERSION="8.3"
[[ -f "${STACK_CONFIG_DIR}/stack.conf" ]] && source "${STACK_CONFIG_DIR}/stack.conf"

# =============================================================================
# Colors (terminal-aware — disabled for non-TTY / piped output)
# =============================================================================

if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    BOLD='\033[1m'
    DIM='\033[2m'
    NC='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; DIM=''; NC=''
fi

# =============================================================================
# Output Helpers
# =============================================================================

log_info()    { [[ "${QUIET:-false}" == true ]] && return; echo -e "${BLUE}$*${NC}"; }
log_success() { echo -e "${GREEN}$*${NC}"; }
log_warn()    { echo -e "${YELLOW}$*${NC}" >&2; }
log_error()   { echo -e "${RED}$*${NC}" >&2; }
log_step()    { [[ "${QUIET:-false}" == true ]] && return; echo -e "${YELLOW}$*${NC}"; }
log_dim()     { [[ "${QUIET:-false}" == true ]] && return; echo -e "${DIM}$*${NC}"; }

print_header() {
    local title="$1"
    echo -e "\n${BOLD}${title}${NC}"
    echo "$(printf '─%.0s' $(seq 1 ${#title}))"
}

print_kv() {
    local key="$1"
    local value="$2"
    printf "  %-16s %s\n" "${key}:" "${value}"
}
