# stack doctor
#
# Non-destructive health check. Validates every component.
# Uses [PASS] / [FAIL] / [WARN] with color coding.

source "${STACK_ROOT}/lib/services.sh"
source "${STACK_ROOT}/lib/php.sh"
source "${STACK_ROOT}/lib/dns.sh"
source "${STACK_ROOT}/lib/sites.sh"

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
    echo "Usage: stack doctor"
    echo ""
    echo "Run health checks on all stack components."
    exit 0
}

errors=0
warnings=0

check_pass() { echo -e "  ${GREEN}[PASS]${NC} $*"; }
check_fail() { echo -e "  ${RED}[FAIL]${NC} $*"; ((errors++)) || true; }
check_warn() { echo -e "  ${YELLOW}[WARN]${NC} $*"; ((warnings++)) || true; }

# --- Commands ---
print_header "Commands"
for cmd_name in brew caddy dnsmasq php mysql redis-server mailpit; do
    if command -v "$cmd_name" &>/dev/null; then
        check_pass "$cmd_name"
    else
        check_fail "${cmd_name} not found"
    fi
done

# --- Config ---
print_header "Configuration"
if [[ -d "$STACK_CONFIG_DIR" ]]; then
    check_pass "Config dir: ${STACK_CONFIG_DIR}"
else
    check_fail "Config dir missing: ${STACK_CONFIG_DIR}"
fi

if [[ -f "$STACK_CADDYFILE" ]]; then
    check_pass "Caddyfile exists"
    if caddy validate --config "$STACK_CADDYFILE" &>/dev/null 2>&1; then
        check_pass "Caddyfile valid"
    else
        check_fail "Caddyfile invalid — run: caddy validate --config ${STACK_CADDYFILE}"
    fi
else
    check_warn "No Caddyfile (run: stack install)"
fi

# --- DNS ---
print_header "DNS"
if dns_resolver_ok; then
    check_pass "/etc/resolver/${STACK_TLD} exists"
else
    check_fail "/etc/resolver/${STACK_TLD} missing or invalid"
fi

if dns_check; then
    check_pass "*.${STACK_TLD} resolves to 127.0.0.1"
else
    check_fail "*.${STACK_TLD} not resolving — is dnsmasq running?"
fi

# --- Services ---
print_header "Services"
for svc in "${STACK_SERVICES[@]}"; do
    formula=$(svc_formula "$svc")
    port=$(svc_port "$svc")
    required=$(svc_required "$svc")

    # Check running state: prefer brew services list, but fall back to
    # process check for root-managed services (dnsmasq) where brew can
    # report stale user-level state.
    running=false
    if _brew_services_list | grep -q "^${formula}.*started"; then
        running=true
    elif pgrep -x "${formula%%@*}" &>/dev/null; then
        running=true
    fi

    if [[ "$running" == true ]]; then
        if [[ "$port" != "0" ]] && ! port_in_use "$port"; then
            check_warn "${svc} started but port ${port} not listening"
        else
            check_pass "${svc} running"
        fi
    else
        if [[ "$required" == "true" ]]; then
            check_fail "${svc} not running"
        else
            check_warn "${svc} not running (optional)"
        fi
    fi
done

# --- PHP ---
print_header "PHP"
php_ver=$(php_current_version)
if [[ -n "$php_ver" ]]; then
    check_pass "PHP ${php_ver} active"
else
    check_fail "No PHP version detected"
fi

# Use Homebrew's PHP explicitly — Herd or other PHPs in PATH may differ
_php="${HOMEBREW_PREFIX}/bin/php"

if "$_php" -m 2>/dev/null | grep -q "pdo_mysql"; then
    check_pass "pdo_mysql extension"
else
    check_fail "pdo_mysql extension missing"
fi

if "$_php" -m 2>/dev/null | grep -q "^redis$"; then
    check_pass "redis extension"
else
    check_warn "redis extension missing (pecl install redis)"
fi

# --- FPM Socket ---
print_header "FPM Socket"
if [[ -L "$STACK_FPM_SOCKET" ]]; then
    if [[ -e "$STACK_FPM_SOCKET" ]]; then
        check_pass "Symlink valid: $(readlink "$STACK_FPM_SOCKET")"
    else
        check_fail "Symlink broken: $(readlink "$STACK_FPM_SOCKET") (target missing)"
    fi
else
    check_fail "Symlink missing: ${STACK_FPM_SOCKET}"
fi

# --- Conflicts ---
print_header "Conflicts"
if pgrep -f "Herd.app" &>/dev/null; then
    check_warn "Laravel Herd is running (may conflict)"
else
    check_pass "No Herd conflicts"
fi

# --- Summary ---
echo ""
if [[ $errors -eq 0 && $warnings -eq 0 ]]; then
    log_success "All checks passed!"
elif [[ $errors -eq 0 ]]; then
    log_warn "${warnings} warning(s), 0 errors"
else
    log_error "${errors} error(s), ${warnings} warning(s)"
    exit 1
fi
