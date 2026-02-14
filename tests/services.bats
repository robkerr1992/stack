#!/usr/bin/env bats
#
# services.bats - Service registry tests (10 cases)

setup() {
    load test_helper
    setup_stack
    source "${STACK_ROOT}/lib/services.sh"
}

# --- Accessor functions ---

@test "svc_formula returns correct formula for mysql" {
    result=$(svc_formula mysql)
    [[ "$result" == "mysql" ]]
}

@test "svc_port returns correct port for mysql (3306)" {
    result=$(svc_port mysql)
    [[ "$result" == "3306" ]]
}

@test "svc_description returns correct description for redis" {
    result=$(svc_description redis)
    [[ "$result" == "Redis" ]]
}

@test "svc_required returns true for required services" {
    result=$(svc_required mysql)
    [[ "$result" == "true" ]]
}

@test "svc_required returns false for optional services" {
    result=$(svc_required postgresql)
    [[ "$result" == "false" ]]
}

@test "_svc_field fails for unknown service" {
    run _svc_field "bogus_service" 1
    [[ "$status" -ne 0 ]]
}

# --- Service resolution ---

@test "resolve_services 'up' with no args returns only required services" {
    mapfile -t targets < <(resolve_services "up")
    # All returned services should be required
    for svc in "${targets[@]}"; do
        req=$(svc_required "$svc")
        [[ "$req" == "true" ]]
    done
    # postgresql and minio are optional, should not appear
    for svc in "${targets[@]}"; do
        [[ "$svc" != "postgresql" ]]
        [[ "$svc" != "minio" ]]
    done
}

@test "resolve_services 'down' with no args returns all services in reverse order" {
    mapfile -t targets < <(resolve_services "down")
    # Should include optional services
    local found_pg=false
    for svc in "${targets[@]}"; do
        [[ "$svc" == "postgresql" ]] && found_pg=true
    done
    [[ "$found_pg" == true ]]
    # First element should be the last in STACK_SERVICES (minio)
    [[ "${targets[0]}" == "minio" ]]
}

@test "resolve_services 'up' with specific services returns those services" {
    mapfile -t targets < <(resolve_services "up" mysql redis)
    [[ ${#targets[@]} -eq 2 ]]
    [[ "${targets[0]}" == "mysql" ]]
    [[ "${targets[1]}" == "redis" ]]
}

@test "resolve_services 'up' with unknown service fails" {
    run resolve_services "up" bogus
    [[ "$status" -ne 0 ]]
}

# --- PHP formula detection ---

@test "_detect_php_formula returns versioned formula when symlink exists" {
    # Simulate Homebrew's php symlink: bin/php -> ../Cellar/php@8.4/8.4.18/bin/php
    mkdir -p "${HOMEBREW_PREFIX}/bin"
    mkdir -p "${HOMEBREW_PREFIX}/Cellar/php@8.4/8.4.18/bin"
    touch "${HOMEBREW_PREFIX}/Cellar/php@8.4/8.4.18/bin/php"
    ln -sf "../Cellar/php@8.4/8.4.18/bin/php" "${HOMEBREW_PREFIX}/bin/php"

    result=$(_detect_php_formula)
    [[ "$result" == "php@8.4" ]]
}

@test "_detect_php_formula falls back to 'php' when no symlink" {
    # No bin/php in sandbox — should fall back
    result=$(_detect_php_formula)
    [[ "$result" == "php" ]]
}

# --- Registry integrity ---

@test "all STACK_SERVICES entries have valid definitions" {
    for svc in "${STACK_SERVICES[@]}"; do
        local varname="SERVICE_${svc^^}"
        [[ -n "${!varname:-}" ]]
        # Should have 4 pipe-separated fields
        local field_count
        field_count=$(echo "${!varname}" | tr -cd '|' | wc -c | tr -d ' ')
        [[ "$field_count" -eq 3 ]]
    done
}
