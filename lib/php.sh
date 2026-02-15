#!/usr/bin/env bash
#
# php.sh - PHP version detection, switching, and FPM socket management
#
# Key design: a stable symlink at ~/.config/stack/php-fpm.sock points to the
# actual versioned PHP-FPM socket. All Caddyfiles reference the stable symlink,
# so PHP version switches only need to update the symlink + restart FPM.

[[ -n "${_STACK_PHP_LOADED:-}" ]] && return
_STACK_PHP_LOADED=1

if [[ -z "${_STACK_COMMON_LOADED:-}" ]]; then
    echo "Error: common.sh must be sourced before php.sh" >&2
    exit 1
fi

# =============================================================================
# Version Detection
# =============================================================================

# Get the currently brew-linked PHP version (e.g., "8.4")
php_current_version() {
    if command -v php &>/dev/null; then
        php -v 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+' | head -1
    fi
}

# List all PHP versions installed via brew
php_installed_versions() {
    for ver in "${PHP_SUPPORTED_VERSIONS[@]}"; do
        if [[ -d "${HOMEBREW_PREFIX}/opt/php@${ver}" ]]; then
            echo "$ver"
        fi
    done
}

# =============================================================================
# FPM Socket Management
# =============================================================================

# Get the actual FPM socket path for a given PHP version.
# Brew PHP-FPM listens on a socket in the homebrew var directory.
php_fpm_socket_path() {
    local version="${1:-$(php_current_version)}"
    echo "${HOMEBREW_PREFIX}/var/run/php/php${version}-fpm.sock"
}

# Configure PHP-FPM to listen on a Unix socket instead of TCP.
# Homebrew's default is 127.0.0.1:9000, but Caddy's php_fastcgi uses unix sockets.
# Idempotent: skips if already configured.
php_configure_fpm_socket() {
    local version="${1:-$(php_current_version)}"
    local sock_path
    sock_path=$(php_fpm_socket_path "$version")
    local conf="${HOMEBREW_PREFIX}/etc/php/${version}/php-fpm.d/www.conf"

    if [[ ! -f "$conf" ]]; then
        return 0
    fi

    # Already using a socket?
    if grep -q "^listen = .*\.sock" "$conf" 2>/dev/null; then
        return 0
    fi

    # Ensure the socket directory exists
    mkdir -p "$(dirname "$sock_path")"

    # Switch from TCP to Unix socket
    sed -i '' "s|^listen = 127.0.0.1:9000|listen = ${sock_path}|" "$conf"
}

# Update the stable symlink to point to the current version's FPM socket.
# All Caddyfiles reference STACK_FPM_SOCKET instead of a versioned path.
php_update_socket_symlink() {
    local actual_sock
    actual_sock=$(php_fpm_socket_path)
    ln -sf "$actual_sock" "$STACK_FPM_SOCKET"
}

# =============================================================================
# Version Switching
# =============================================================================

# Switch the active PHP version.
# Steps: stop old FPM -> unlink all -> link target -> update socket -> start FPM -> reload Caddy
php_switch() {
    local target="$1"
    local current
    current=$(php_current_version)

    # Already on this version?
    if [[ "$current" == "$target" ]]; then
        log_info "Already on PHP ${target}"
        return 0
    fi

    # Validate target is installed
    if [[ ! -d "${HOMEBREW_PREFIX}/opt/php@${target}" ]]; then
        log_error "PHP ${target} is not installed"
        log_error "  Install with: brew install php@${target}"
        return 1
    fi

    log_info "Switching PHP ${current} -> ${target}..."

    # 1. Stop current PHP-FPM
    brew services stop php &>/dev/null 2>&1 || true
    for ver in "${PHP_SUPPORTED_VERSIONS[@]}"; do
        brew services stop "php@${ver}" &>/dev/null 2>&1 || true
    done

    # 2. Unlink all PHP versions
    brew unlink php &>/dev/null 2>&1 || true
    for ver in "${PHP_SUPPORTED_VERSIONS[@]}"; do
        brew unlink "php@${ver}" &>/dev/null 2>&1 || true
    done

    # 3. Link the target version
    brew link "php@${target}" --force --overwrite &>/dev/null

    # 4. Configure FPM socket and update symlink
    ensure_config_dirs
    php_configure_fpm_socket "$target"
    php_update_socket_symlink

    # 5. Start PHP-FPM for new version
    brew services start "php@${target}" &>/dev/null 2>&1 || \
        brew services start php &>/dev/null 2>&1 || true

    # 6. Reload Caddy to pick up changes (if running)
    if _brew_services_list | grep -q "^caddy.*started"; then
        caddy reload --config "$STACK_CADDYFILE" &>/dev/null 2>&1 || true
    fi

    log_success "Switched to PHP ${target}"
    php -v | head -1
}
