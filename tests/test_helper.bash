#!/usr/bin/env bash
#
# test_helper.bash - Shared setup for stack CLI bats tests
#
# Provides:
#   - Sandboxed config dirs (BATS_TEST_TMPDIR)
#   - Reset of source guards between tests
#   - Stubs for external commands (brew, lsof, php, caddy, sudo, open)

setup_stack() {
    export STACK_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    export STACK_CONFIG_DIR="${BATS_TEST_TMPDIR}/config"
    export STACK_SITES_DIR="${STACK_CONFIG_DIR}/sites"
    export STACK_LOGS_DIR="${STACK_CONFIG_DIR}/logs"
    export STACK_CADDYFILE="${STACK_CONFIG_DIR}/Caddyfile"
    export STACK_FPM_SOCKET="${STACK_CONFIG_DIR}/php-fpm.sock"
    export HOMEBREW_PREFIX="${BATS_TEST_TMPDIR}/homebrew"
    export STACK_TLD="test"
    export QUIET=true

    # Reset source guards so libraries can be re-loaded per test
    unset _STACK_CONFIG_LOADED _STACK_COMMON_LOADED _STACK_SERVICES_LOADED
    unset _STACK_PHP_LOADED _STACK_DNS_LOADED _STACK_SITES_LOADED _STACK_LOGS_LOADED

    # Reset brew cache
    unset _brew_services_cache
    _brew_services_cached=false

    # Config defaults that config.sh would normally set
    export STACK_VERSION="0.1.0-test"
    export PHP_DEFAULT_VERSION="8.4"
    export CADDY_HTTP_PORT=80
    export CADDY_HTTPS_PORT=443

    mkdir -p "$STACK_CONFIG_DIR" "$STACK_SITES_DIR" "$STACK_LOGS_DIR" "$HOMEBREW_PREFIX"

    # Stub brew (no-op by default)
    brew() { echo ""; return 0; }
    export -f brew

    # Stub lsof (no ports in use by default)
    lsof() { return 1; }
    export -f lsof

    # Stub caddy (no-op)
    caddy() { return 0; }
    export -f caddy

    # Stub sudo (no-op)
    sudo() { return 0; }
    export -f sudo

    # Stub open (no-op)
    open() { return 0; }
    export -f open

    # Source libraries
    source "${STACK_ROOT}/lib/config.sh"
    source "${STACK_ROOT}/lib/common.sh"
}
