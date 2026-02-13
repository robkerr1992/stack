#!/usr/bin/env bash
#
# common.sh - Shared utilities for stack CLI
#
# Provides:
#   - Step tracking (steps_init, step)
#   - Port checking (port_in_use, port_pid)
#   - Directory helpers (ensure_config_dirs)
#   - Confirmation prompt (confirm)
#   - Command existence check (require_command)

# Prevent double-sourcing
[[ -n "${_STACK_COMMON_LOADED:-}" ]] && return
_STACK_COMMON_LOADED=1

# Ensure config is loaded
if [[ -z "${_STACK_CONFIG_LOADED:-}" ]]; then
    echo "Error: config.sh must be sourced before common.sh" >&2
    exit 1
fi

# =============================================================================
# Step Counter
# =============================================================================

_TOTAL_STEPS=0
_CURRENT_STEP=0

# Initialize step counter
# Usage: steps_init 5
steps_init() {
    _TOTAL_STEPS="$1"
    _CURRENT_STEP=0
}

# Print and increment step
# Usage: step "Installing dependencies..."
# Note: || true prevents set -e exit when _CURRENT_STEP increments from 0
step() {
    ((_CURRENT_STEP++)) || true
    log_step "[${_CURRENT_STEP}/${_TOTAL_STEPS}] $*"
}

# =============================================================================
# Port Checking
# =============================================================================

# Check if a port is in use
# Usage: port_in_use 3306
port_in_use() {
    local port="$1"
    lsof -i ":${port}" -sTCP:LISTEN &>/dev/null
}

# Get PID using a port
# Usage: port_pid 3306  ->  "12345"
port_pid() {
    local port="$1"
    lsof -ti ":${port}" -sTCP:LISTEN 2>/dev/null | head -1
}

# Get process name using a port
# Usage: port_process_name 3306  ->  "mysqld"
port_process_name() {
    local port="$1"
    local pid
    pid=$(port_pid "$port")
    [[ -z "$pid" ]] && return 1
    ps -p "$pid" -o comm= 2>/dev/null
}

# =============================================================================
# Filesystem Helpers
# =============================================================================

# Ensure all stack config directories exist
ensure_config_dirs() {
    mkdir -p "$STACK_CONFIG_DIR" "$STACK_SITES_DIR" "$STACK_LOGS_DIR"
}

# =============================================================================
# Command Validation
# =============================================================================

# Check that a command exists, with install hint on failure
# Usage: require_command "caddy" "brew install caddy"
require_command() {
    local cmd="$1"
    local install_hint="${2:-}"
    if ! command -v "$cmd" &>/dev/null; then
        log_error "Required command not found: ${cmd}"
        [[ -n "$install_hint" ]] && log_error "  Install with: ${install_hint}"
        return 1
    fi
}

# =============================================================================
# User Interaction
# =============================================================================

# Confirmation prompt (skipped if FORCE=true)
# Usage: confirm "Delete all sites?" || exit 0
confirm() {
    local msg="${1:-Continue?}"
    if [[ "${FORCE:-false}" == true ]]; then return 0; fi
    echo -n -e "${YELLOW}${msg} [y/N] ${NC}"
    read -r response
    [[ "$response" =~ ^[Yy]$ ]]
}
