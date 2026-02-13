#!/usr/bin/env bats
#
# common.bats - Common utility tests (8 cases)

setup() {
    load test_helper
    setup_stack
}

# --- Step counter ---

@test "steps_init sets total and resets current to 0" {
    steps_init 5
    [[ "$_TOTAL_STEPS" -eq 5 ]]
    [[ "$_CURRENT_STEP" -eq 0 ]]
}

@test "step increments counter" {
    steps_init 3
    step "First step"
    [[ "$_CURRENT_STEP" -eq 1 ]]
    step "Second step"
    [[ "$_CURRENT_STEP" -eq 2 ]]
}

# --- Command validation ---

@test "require_command succeeds for 'bash'" {
    run require_command "bash"
    [[ "$status" -eq 0 ]]
}

@test "require_command fails for nonexistent command" {
    run require_command "nonexistent_command_xyz_12345"
    [[ "$status" -ne 0 ]]
}

# --- Confirmation ---

@test "confirm returns 0 when FORCE=true" {
    FORCE=true
    run confirm "Delete everything?"
    [[ "$status" -eq 0 ]]
}

# --- Filesystem ---

@test "ensure_config_dirs creates all directories" {
    # Remove them first to prove they get created
    rm -rf "$STACK_CONFIG_DIR"

    ensure_config_dirs

    [[ -d "$STACK_CONFIG_DIR" ]]
    [[ -d "$STACK_SITES_DIR" ]]
    [[ -d "$STACK_LOGS_DIR" ]]
}

# --- Port checking ---

@test "port_in_use returns 1 when lsof returns 1 (no listener)" {
    # lsof is stubbed to return 1 in test_helper
    run port_in_use 3306
    [[ "$status" -ne 0 ]]
}

@test "port_in_use returns 0 when lsof returns 0 (port in use)" {
    # Override lsof to simulate a port in use
    lsof() { return 0; }
    export -f lsof

    run port_in_use 3306
    [[ "$status" -eq 0 ]]
}
