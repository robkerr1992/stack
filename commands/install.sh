# stack install [--skip-brew] [--skip-services]
#
# One-time bootstrap. IDEMPOTENT — safe to re-run.
# Each step checks state before acting, skips if already configured.

source "${STACK_ROOT}/lib/services.sh"
source "${STACK_ROOT}/lib/php.sh"
source "${STACK_ROOT}/lib/dns.sh"
source "${STACK_ROOT}/lib/sites.sh"

usage_install() {
    cat << EOF
Usage: stack install [options]

Install all dependencies and configure the system.
Safe to re-run — skips steps that are already configured.

Options:
  --skip-brew       Skip brew formula installation
  --skip-services   Install and configure but don't start services

Installs: caddy, dnsmasq, php, mysql, redis, mailpit
Configures: dnsmasq DNS, Caddy TLS, PHP-FPM socket

EOF
    exit 0
}

SKIP_BREW=false
SKIP_SERVICES=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)       usage_install ;;
        --skip-brew)     SKIP_BREW=true; shift ;;
        --skip-services) SKIP_SERVICES=true; shift ;;
        *)               log_error "Unknown option: $1"; usage_install ;;
    esac
done

print_header "Stack Install"

steps_init 8
failed=()

# 1. Homebrew
step "Checking Homebrew..."
require_command brew "Visit https://brew.sh" || exit 1
log_success "  Homebrew found"

# 2. Brew formulas
step "Installing brew formulas..."
if [[ "$SKIP_BREW" == false ]]; then
    FORMULAS=(caddy dnsmasq "php@${PHP_DEFAULT_VERSION}" mysql redis mailpit)
    for formula in "${FORMULAS[@]}"; do
        if brew list "$formula" &>/dev/null 2>&1; then
            log_dim "  ${formula} (already installed)"
        else
            log_info "  Installing ${formula}..."
            brew install "$formula" || { log_error "  Failed: ${formula}"; failed+=("brew:${formula}"); }
        fi
    done
else
    log_dim "  Skipped (--skip-brew)"
fi

# 3. Config directories
step "Creating config directories..."
ensure_config_dirs
log_success "  ${STACK_CONFIG_DIR}"

# 4. dnsmasq
step "Configuring DNS for *.${STACK_TLD}..."
dns_configure || failed+=("dns")

# 5. PHP
step "Configuring PHP..."
brew link "php@${PHP_DEFAULT_VERSION}" --force --overwrite &>/dev/null 2>&1 || true
php_configure_fpm_socket "${PHP_DEFAULT_VERSION}"
php_update_socket_symlink
log_success "  PHP $(php_current_version) linked"
log_success "  FPM socket: ${STACK_FPM_SOCKET}"

# 6. Caddy
step "Configuring Caddy..."
site_rebuild_caddyfile
log_success "  Root Caddyfile generated"

# Symlink to Homebrew's expected path so the brew-managed plist finds our Caddyfile
local brew_caddyfile="${HOMEBREW_PREFIX}/etc/Caddyfile"
if [[ "$(readlink "$brew_caddyfile" 2>/dev/null)" != "$STACK_CADDYFILE" ]]; then
    ln -sf "$STACK_CADDYFILE" "$brew_caddyfile"
    log_success "  Symlinked ${brew_caddyfile} -> ${STACK_CADDYFILE}"
else
    log_dim "  Caddyfile symlink already configured"
fi

# 7. Caddy trust (installs local CA — requires sudo)
step "Installing Caddy local CA..."
if caddy trust 2>/dev/null; then
    log_success "  CA certificate trusted"
else
    log_warn "  Failed to trust CA (sites will show certificate warnings)"
    log_warn "  Run manually: sudo caddy trust"
    failed+=("caddy-trust")
fi

# 8. Start services
step "Starting services..."
if [[ "$SKIP_SERVICES" == false ]]; then
    # dnsmasq needs sudo for port 53
    sudo brew services start dnsmasq &>/dev/null 2>&1 || failed+=("dnsmasq")
    for svc in caddy php mysql redis mailpit; do
        svc_start "$svc" || failed+=("$svc")
    done
else
    log_dim "  Skipped (--skip-services)"
fi

# Summary
echo ""
if [[ ${#failed[@]} -gt 0 ]]; then
    log_warn "Installed with ${#failed[@]} warning(s): ${failed[*]}"
    log_warn "Run 'stack doctor' to diagnose issues."
else
    log_success "Stack installed successfully!"
fi

echo ""
echo "Quick start:"
echo "  stack status              # View dashboard"
echo "  stack site link myapp     # Link a project"
echo "  stack php 8.3             # Switch PHP version"
echo "  stack mail env            # Laravel mail config"
