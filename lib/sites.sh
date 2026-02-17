#!/usr/bin/env bash
#
# sites.sh - Site link/unlink and Caddy config generation
#
# Each linked site gets a per-site Caddyfile snippet at:
#   ~/.config/stack/sites/<name>.test.caddy
#
# The root Caddyfile imports all snippets: import sites/*.caddy
# All Caddyfiles reference the stable FPM socket symlink at STACK_FPM_SOCKET.

[[ -n "${_STACK_SITES_LOADED:-}" ]] && return
_STACK_SITES_LOADED=1

if [[ -z "${_STACK_COMMON_LOADED:-}" ]]; then
    echo "Error: common.sh must be sourced before sites.sh" >&2
    exit 1
fi

# =============================================================================
# Caddy Configuration
# =============================================================================

# Generate the root Caddyfile that imports all site configs.
# Called on every link/unlink to keep it in sync.
site_rebuild_caddyfile() {
    ensure_config_dirs

    local port_directive=""
    if [[ "${CADDY_HTTPS_PORT}" != "443" ]]; then
        port_directive=$'\n'"    https_port ${CADDY_HTTPS_PORT}"
    fi

    cat > "$STACK_CADDYFILE" << EOF
# Stack CLI — auto-generated Caddyfile
# Do not edit manually. Managed by 'stack site' commands.

{
    local_certs
    auto_https disable_redirects${port_directive}
}

import ${STACK_SITES_DIR}/*.caddy
EOF
}

# Generate a per-site Caddyfile snippet.
# Usage: site_generate_caddy "myapp" "/path/to/project/public"
site_generate_caddy() {
    local site_name="$1"
    local root_path="$2"
    local domain="${site_name}.${STACK_TLD}"
    local caddy_file="${STACK_SITES_DIR}/${domain}.caddy"
    local address="${domain}"
    [[ "${CADDY_HTTPS_PORT}" != "443" ]] && address="${domain}:${CADDY_HTTPS_PORT}"

    cat > "$caddy_file" << EOF
${address} {
    root * ${root_path}

    encode gzip

    php_fastcgi unix/${STACK_FPM_SOCKET} {
        index index.php
    }

    file_server

    # Laravel-style rewrites: try file, then directory, then index.php
    try_files {path} {path}/ /index.php?{query}

    tls internal

    log {
        output file ${STACK_LOGS_DIR}/${domain}.log
        format json
    }
}
EOF
    echo "$caddy_file"
}

# =============================================================================
# Caddy Reload
# =============================================================================

# Gracefully reload Caddy config (zero-downtime).
# Falls back to start if Caddy is not running.
# Validates config before applying.
caddy_reload() {
    if ! _brew_services_list | grep -q "^caddy.*started"; then
        # Caddy not running — start it instead
        brew services start caddy &>/dev/null || {
            log_warn "Failed to start Caddy"
            return 1
        }
        return 0
    fi

    # Validate before reloading
    if ! caddy validate --config "$STACK_CADDYFILE" &>/dev/null 2>&1; then
        log_error "Caddyfile validation failed — not reloading"
        log_error "  Check config: caddy validate --config ${STACK_CADDYFILE}"
        return 1
    fi

    caddy reload --config "$STACK_CADDYFILE" &>/dev/null 2>&1 || {
        log_warn "Failed to reload Caddy — try: stack restart caddy"
        return 1
    }
}

# =============================================================================
# Site Operations
# =============================================================================

# Link a directory as a .test site.
# Usage: site_link "myapp" ["/path/to/project"]
#
# Defaults:
#   name — basename of current directory
#   path — current directory
#
# Behavior:
#   - Detects Laravel projects (has public/ dir) -> serves public/
#   - Non-Laravel -> serves the root directly
#   - If site already linked, overwrites with warning
site_link() {
    local site_name="$1"
    if [[ ! "$site_name" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        log_error "Invalid site name: '${site_name}' (use letters, numbers, hyphens, underscores)"
        return 1
    fi
    local project_root="${2:-$(pwd)}"
    local domain="${site_name}.${STACK_TLD}"

    # Resolve the web root (Laravel public/ or project root)
    local web_root
    if [[ -d "${project_root}/public" ]]; then
        web_root="${project_root}/public"
    else
        web_root="$project_root"
    fi

    # Validate path exists
    if [[ ! -d "$web_root" ]]; then
        log_error "Path does not exist: ${web_root}"
        return 1
    fi

    # Warn if overwriting
    local caddy_file="${STACK_SITES_DIR}/${domain}.caddy"
    if [[ -f "$caddy_file" ]]; then
        log_warn "  Overwriting existing site: ${domain}"
    fi

    ensure_config_dirs

    # Generate site config
    site_generate_caddy "$site_name" "$web_root" >/dev/null

    # Rebuild root Caddyfile and reload
    site_rebuild_caddyfile
    caddy_reload

    local url="https://${domain}"
    [[ "${CADDY_HTTPS_PORT}" != "443" ]] && url="https://${domain}:${CADDY_HTTPS_PORT}"
    log_success "Linked: ${url} -> ${web_root}"
}

# Unlink a site.
site_unlink() {
    local site_name="$1"
    if [[ ! "$site_name" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        log_error "Invalid site name: '${site_name}' (use letters, numbers, hyphens, underscores)"
        return 1
    fi
    local domain="${site_name}.${STACK_TLD}"
    local caddy_file="${STACK_SITES_DIR}/${domain}.caddy"

    if [[ ! -f "$caddy_file" ]]; then
        log_error "Site not linked: ${site_name}"
        return 1
    fi

    rm -f "$caddy_file"
    site_rebuild_caddyfile
    caddy_reload

    log_success "Unlinked: ${domain}"
}

# List all linked sites.
site_list() {
    if [[ ! -d "$STACK_SITES_DIR" ]] || ! ls "${STACK_SITES_DIR}"/*.caddy &>/dev/null 2>&1; then
        log_info "  No sites linked"
        return 0
    fi

    printf "  %-30s %s\n" "DOMAIN" "ROOT"
    printf "  %-30s %s\n" "------" "----"

    for caddy_file in "${STACK_SITES_DIR}"/*.caddy; do
        [[ -f "$caddy_file" ]] || continue
        local domain
        domain=$(basename "$caddy_file" .caddy)
        local root
        root=$(grep 'root \*' "$caddy_file" | awk '{print $3}')
        local url="https://${domain}"
        [[ "${CADDY_HTTPS_PORT}" != "443" ]] && url="https://${domain}:${CADDY_HTTPS_PORT}"
        printf "  %-30s %s\n" "${url}" "${root}"
    done
}

# Open a linked site in the default browser.
site_open() {
    local site_name="$1"
    if [[ ! "$site_name" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        log_error "Invalid site name: '${site_name}' (use letters, numbers, hyphens, underscores)"
        return 1
    fi
    local domain="${site_name}.${STACK_TLD}"
    local caddy_file="${STACK_SITES_DIR}/${domain}.caddy"

    if [[ ! -f "$caddy_file" ]]; then
        log_error "Site not linked: ${site_name}"
        return 1
    fi

    local url="https://${domain}"
    [[ "${CADDY_HTTPS_PORT}" != "443" ]] && url="https://${domain}:${CADDY_HTTPS_PORT}"
    open "$url"
}
