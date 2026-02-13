#!/usr/bin/env bats
#
# php.bats - PHP management tests (9 cases)

setup() {
    load test_helper
    setup_stack
    source "${STACK_ROOT}/lib/services.sh"
    source "${STACK_ROOT}/lib/php.sh"

    # Default PHP stub: returns version 8.4.2
    php() {
        case "$1" in
            -v) echo "PHP 8.4.2 (cli) (built: Jan 21 2025 12:00:00) (NTS)" ;;
            *)  return 0 ;;
        esac
    }
    export -f php
}

# --- Version detection ---

@test "php_current_version parses 'PHP 8.4.2 (cli)' output" {
    result=$(php_current_version)
    [[ "$result" == "8.4" ]]
}

@test "php_current_version returns empty when php not found" {
    # Override php to simulate not found
    php() { return 127; }
    export -f php
    # Also override command to make command -v php fail
    command() {
        if [[ "$1" == "-v" && "$2" == "php" ]]; then
            return 1
        fi
        builtin command "$@"
    }
    export -f command

    result=$(php_current_version)
    [[ -z "$result" ]]
}

@test "php_installed_versions lists only versions with directories" {
    # Create some version dirs
    mkdir -p "${HOMEBREW_PREFIX}/opt/php@8.3"
    mkdir -p "${HOMEBREW_PREFIX}/opt/php@8.4"
    # 8.1, 8.2, 8.5 don't exist

    # Need PHP_SUPPORTED_VERSIONS
    PHP_SUPPORTED_VERSIONS=(8.1 8.2 8.3 8.4 8.5)

    mapfile -t versions < <(php_installed_versions)
    [[ ${#versions[@]} -eq 2 ]]
    [[ "${versions[0]}" == "8.3" ]]
    [[ "${versions[1]}" == "8.4" ]]
}

# --- FPM socket ---

@test "php_fpm_socket_path returns HOMEBREW_PREFIX-based path" {
    result=$(php_fpm_socket_path "8.4")
    [[ "$result" == "${HOMEBREW_PREFIX}/var/run/php/php8.4-fpm.sock" ]]
}

@test "php_fpm_socket_path always returns versioned path (no /tmp fallback)" {
    # Even though the socket file doesn't exist, it should NOT fall back to /tmp
    result=$(php_fpm_socket_path "8.4")
    [[ "$result" != "/tmp/php-fpm.sock" ]]
    [[ "$result" == *"php8.4-fpm.sock" ]]
}

@test "php_update_socket_symlink creates symlink" {
    php_update_socket_symlink

    [[ -L "$STACK_FPM_SOCKET" ]]
    local target
    target=$(readlink "$STACK_FPM_SOCKET")
    [[ "$target" == *"php8.4-fpm.sock" ]]
}

# --- Version switching ---

@test "php_switch returns early when already on target" {
    QUIET=false
    run php_switch "8.4"
    [[ "$status" -eq 0 ]]
    [[ "$output" == *"Already on PHP 8.4"* ]]
}

@test "php_switch fails when target not installed" {
    # Make current version different from target
    php() {
        case "$1" in
            -v) echo "PHP 8.3.0 (cli) (built: Jan 21 2025 12:00:00) (NTS)" ;;
            *)  return 0 ;;
        esac
    }
    export -f php

    # 8.4 directory doesn't exist in our sandbox
    run php_switch "8.4"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"not installed"* ]]
}

@test "php_switch calls brew unlink then link for target" {
    # Make current version 8.3
    php() {
        case "$1" in
            -v) echo "PHP 8.3.0 (cli) (built: Jan 21 2025 12:00:00) (NTS)" ;;
            *)  return 0 ;;
        esac
    }
    export -f php

    # Create target version directory so validation passes
    mkdir -p "${HOMEBREW_PREFIX}/opt/php@8.4"

    # Track brew calls
    local brew_log="${BATS_TEST_TMPDIR}/brew_calls.log"
    brew() {
        echo "brew $*" >> "$brew_log"
        return 0
    }
    export -f brew

    php_switch "8.4"

    # Verify unlink and link were called
    grep -q "brew unlink php" "$brew_log"
    grep -q "brew link php@8.4" "$brew_log"
}
