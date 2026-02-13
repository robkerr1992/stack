#!/usr/bin/env bash
#
# dns.sh - dnsmasq configuration for *.test TLD resolution
#
# Creates:
#   /opt/homebrew/etc/dnsmasq.d/stack.conf  - dnsmasq rule for *.test -> 127.0.0.1
#   /etc/resolver/test                      - macOS resolver (REQUIRES SUDO)

[[ -n "${_STACK_DNS_LOADED:-}" ]] && return
_STACK_DNS_LOADED=1

if [[ -z "${_STACK_COMMON_LOADED:-}" ]]; then
    echo "Error: common.sh must be sourced before dns.sh" >&2
    exit 1
fi

DNSMASQ_CONF_DIR="${DNSMASQ_CONF_DIR:-${HOMEBREW_PREFIX}/etc/dnsmasq.d}"
DNSMASQ_CONF="${DNSMASQ_CONF:-${HOMEBREW_PREFIX}/etc/dnsmasq.conf}"
RESOLVER_DIR="/etc/resolver"
RESOLVER_FILE="${RESOLVER_DIR}/${STACK_TLD}"

# =============================================================================
# Configuration
# =============================================================================

# Configure dnsmasq for *.test TLD.
# Idempotent: checks before writing, skips sudo if already configured.
dns_configure() {
    # 1. Ensure dnsmasq.d include is enabled in main config
    if ! grep -q "conf-dir=${DNSMASQ_CONF_DIR}" "$DNSMASQ_CONF" 2>/dev/null; then
        echo "conf-dir=${DNSMASQ_CONF_DIR}/,*.conf" >> "$DNSMASQ_CONF"
        log_success "  Enabled dnsmasq.d includes"
    else
        log_dim "  dnsmasq.d includes already enabled"
    fi

    # 2. Create stack-specific dnsmasq config
    mkdir -p "$DNSMASQ_CONF_DIR"
    cat > "${DNSMASQ_CONF_DIR}/stack.conf" << EOF
# Stack CLI — resolve *.${STACK_TLD} to localhost
address=/.${STACK_TLD}/127.0.0.1
listen-address=127.0.0.1
EOF
    log_success "  Created ${DNSMASQ_CONF_DIR}/stack.conf"

    # 3. Create macOS resolver entry (requires sudo)
    if [[ -f "$RESOLVER_FILE" ]] && grep -q "nameserver 127.0.0.1" "$RESOLVER_FILE" 2>/dev/null; then
        log_dim "  ${RESOLVER_FILE} already configured"
    else
        log_info "  Creating ${RESOLVER_FILE} (requires sudo)..."
        sudo mkdir -p "$RESOLVER_DIR"
        echo "nameserver 127.0.0.1" | sudo tee "$RESOLVER_FILE" >/dev/null || {
            log_warn "  Failed to create ${RESOLVER_FILE} — DNS may not resolve *.${STACK_TLD}"
            log_warn "  Create it manually: echo 'nameserver 127.0.0.1' | sudo tee ${RESOLVER_FILE}"
            return 1
        }
        log_success "  Created ${RESOLVER_FILE}"
    fi
}

# =============================================================================
# Validation
# =============================================================================

# Check if DNS resolution is working for *.test
dns_check() {
    local result
    result=$(dscacheutil -q host -a name "stack-healthcheck.${STACK_TLD}" 2>/dev/null | grep "127.0.0.1" || true)
    [[ -n "$result" ]]
}

# Check if resolver file exists with correct content
dns_resolver_ok() {
    [[ -f "$RESOLVER_FILE" ]] && grep -q "nameserver 127.0.0.1" "$RESOLVER_FILE" 2>/dev/null
}
