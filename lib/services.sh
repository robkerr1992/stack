#!/usr/bin/env bash
#
# services.sh - Data-driven service registry and brew service operations
#
# Each service is defined as: "formula|port|description|required"
#   formula:     brew formula name
#   port:        primary port (0 = no port check)
#   description: human-readable label for status display
#   required:    "true" = started by `stack up` (no args), "false" = optional

[[ -n "${_STACK_SERVICES_LOADED:-}" ]] && return
_STACK_SERVICES_LOADED=1

if [[ -z "${_STACK_COMMON_LOADED:-}" ]]; then
    echo "Error: common.sh must be sourced before services.sh" >&2
    exit 1
fi

# =============================================================================
# Service Definitions
# =============================================================================

# Service names must be valid bash identifier suffixes: [a-z0-9_]
# dnsmasq: port 0 (uses 53/privileged); install.sh handles sudo start
#
# PHP formula detection: Homebrew registers versioned PHP (php@8.4) as a
# separate service from unversioned "php". We resolve the actual formula by
# reading the symlink at ${HOMEBREW_PREFIX}/bin/php — no subprocess needed.
_detect_php_formula() {
    if [[ -L "${HOMEBREW_PREFIX}/bin/php" ]]; then
        local target
        target=$(readlink "${HOMEBREW_PREFIX}/bin/php" 2>/dev/null || true)
        local formula
        formula=$(echo "$target" | grep -oE 'php@[0-9]+\.[0-9]+' || true)
        if [[ -n "$formula" ]]; then
            echo "$formula"
            return
        fi
    fi
    echo "php"
}

SERVICE_DNSMASQ="dnsmasq|0|dnsmasq|true"
SERVICE_CADDY="caddy|${CADDY_HTTPS_PORT}|Caddy|true"
SERVICE_PHP="$(_detect_php_formula)|0|PHP-FPM|true"
SERVICE_MYSQL="mysql|3306|MySQL|true"
SERVICE_REDIS="redis|6379|Redis|true"
SERVICE_MAILPIT="mailpit|8025|Mailpit|true"
SERVICE_POSTGRESQL="postgresql@16|5432|PostgreSQL 16|false"
SERVICE_MINIO="minio|9000|MinIO|false"

# Ordered list of all service names. Start order: infra -> databases -> apps.
# Stop order is the reverse.
STACK_SERVICES=(dnsmasq caddy php mysql redis mailpit postgresql minio)

# =============================================================================
# Brew Services Cache
# =============================================================================

_brew_services_cache=""
_brew_services_cached=false

_brew_services_list() {
    if [[ "$_brew_services_cached" == false ]]; then
        _brew_services_cache=$(brew services list 2>/dev/null)
        _brew_services_cached=true
    fi
    echo "$_brew_services_cache"
}

_brew_services_invalidate() {
    _brew_services_cache=""
    _brew_services_cached=false
}

# =============================================================================
# Accessor Functions (centralized field parsing)
# =============================================================================

# Internal: get field N from a service definition
_svc_field() {
    local name="$1"
    local field="$2"
    local varname="SERVICE_${name^^}"
    local def="${!varname:-}"
    if [[ -z "$def" ]]; then
        log_error "Unknown service: ${name}"
        return 1
    fi
    local IFS='|'
    local -a parts=($def)
    echo "${parts[$((field - 1))]}"
}

svc_formula()     { _svc_field "$1" 1; }  # brew formula name
svc_port()        { _svc_field "$1" 2; }  # primary port (0 = none)
svc_description() { _svc_field "$1" 3; }  # human label
svc_required()    { _svc_field "$1" 4; }  # "true" or "false"

# =============================================================================
# Service Resolution
# =============================================================================

# Resolve service names from arguments.
# - No args for `up`:     return all required services
# - No args for `down`:   return all services (reverse order)
# - With args:            validate and return those services
#
# Usage:
#   mapfile -t targets < <(resolve_services "up" "${args[@]}")
#   mapfile -t targets < <(resolve_services "down" "${args[@]}")
resolve_services() {
    local mode="$1"  # "up", "down", or "explicit"
    shift
    local -a requested=("$@")

    if [[ ${#requested[@]} -eq 0 ]]; then
        if [[ "$mode" == "down" ]]; then
            # Reverse order for shutdown
            local i
            for (( i=${#STACK_SERVICES[@]}-1; i>=0; i-- )); do
                echo "${STACK_SERVICES[$i]}"
            done
        else
            # Start order, required only
            for svc in "${STACK_SERVICES[@]}"; do
                if [[ "$(svc_required "$svc")" == "true" ]]; then
                    echo "$svc"
                fi
            done
        fi
    else
        for svc in "${requested[@]}"; do
            local varname="SERVICE_${svc^^}"
            if [[ -z "${!varname:-}" ]]; then
                log_error "Unknown service: ${svc}"
                log_error "Available: ${STACK_SERVICES[*]}"
                return 1
            fi
            echo "$svc"
        done
    fi
}

# =============================================================================
# Brew Service Operations
# =============================================================================

# Run a brew services command, prefixing with sudo for privileged services.
# dnsmasq binds port 53 (privileged) and must be managed as root.
_brew_svc() {
    local name="$1"
    shift
    if [[ "$name" == "dnsmasq" ]]; then
        sudo brew "$@"
    else
        brew "$@"
    fi
}

# Start a service. Checks for port conflicts first.
# Returns 0 on success, 1 on failure (for partial-failure collection).
svc_start() {
    local name="$1"
    local formula port
    formula=$(svc_formula "$name")
    port=$(svc_port "$name")

    # Already running?
    if _brew_services_list | grep -q "^${formula}.*started"; then
        log_dim "  ${name} already running"
        return 0
    fi

    # Port conflict check
    if [[ "$port" != "0" ]] && port_in_use "$port"; then
        local conflict_pid conflict_name
        conflict_pid=$(port_pid "$port")
        conflict_name=$(port_process_name "$port")
        log_error "  ${name}: port ${port} in use by ${conflict_name} (PID ${conflict_pid})"
        return 1
    fi

    _brew_svc "$name" services start "$formula" &>/dev/null || {
        log_error "  Failed to start ${name}"
        return 1
    }
    _brew_services_invalidate
    log_success "  Started ${name}"
}

# Stop a service.
svc_stop() {
    local name="$1"
    local formula
    formula=$(svc_formula "$name")

    if ! _brew_services_list | grep -q "^${formula}.*started"; then
        log_dim "  ${name} not running"
        return 0
    fi

    _brew_svc "$name" services stop "$formula" &>/dev/null || {
        log_error "  Failed to stop ${name}"
        return 1
    }
    _brew_services_invalidate
    log_success "  Stopped ${name}"
}

# Restart a service (starts it if not running).
svc_restart() {
    local name="$1"
    local formula
    formula=$(svc_formula "$name")

    _brew_svc "$name" services restart "$formula" &>/dev/null || {
        log_error "  Failed to restart ${name}"
        return 1
    }
    _brew_services_invalidate
    log_success "  Restarted ${name}"
}

# Print status line for a service.
svc_status() {
    local name="$1"
    local formula port description
    formula=$(svc_formula "$name")
    port=$(svc_port "$name")
    description=$(svc_description "$name")

    local running=false
    if _brew_services_list | grep -q "^${formula}.*started"; then
        running=true
    fi

    local port_info=""
    if [[ "$port" != "0" ]]; then
        if port_in_use "$port"; then
            port_info=" :${port}"
        elif [[ "$running" == true ]]; then
            port_info=" :${port} ${RED}(not listening)${NC}"
        fi
    fi

    if [[ "$running" == true ]]; then
        printf "  ${GREEN}●${NC} %-16s ${GREEN}running${NC}%b\n" "$description" "$port_info"
    else
        printf "  ${RED}●${NC} %-16s ${DIM}stopped${NC}\n" "$description"
    fi
}
