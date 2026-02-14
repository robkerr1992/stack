#!/usr/bin/env bats
#
# sites.bats - Site management tests (11 cases)

setup() {
    load test_helper
    setup_stack
    source "${STACK_ROOT}/lib/services.sh"
    source "${STACK_ROOT}/lib/sites.sh"
}

# --- Caddy config generation ---

@test "site_generate_caddy produces file with correct domain" {
    result=$(site_generate_caddy "myapp" "/tmp/project/public")
    [[ -f "$result" ]]
    grep -q "myapp.test {" "$result"
}

@test "site_generate_caddy includes php_fastcgi directive" {
    result=$(site_generate_caddy "myapp" "/tmp/project/public")
    grep -q "php_fastcgi" "$result"
}

@test "site_rebuild_caddyfile generates root Caddyfile with import" {
    site_rebuild_caddyfile
    [[ -f "$STACK_CADDYFILE" ]]
    grep -q "import.*sites/\*.caddy" "$STACK_CADDYFILE"
}

# --- Caddyfile symlink ---

@test "site_rebuild_caddyfile content includes local_certs directive" {
    site_rebuild_caddyfile
    grep -q "local_certs" "$STACK_CADDYFILE"
}

# --- site_link ---

@test "site_link with Laravel project (has public/) uses public/ as web root" {
    local project="${BATS_TEST_TMPDIR}/laravel-app"
    mkdir -p "${project}/public"

    site_link "laravelapp" "$project"

    local caddy_file="${STACK_SITES_DIR}/laravelapp.test.caddy"
    [[ -f "$caddy_file" ]]
    grep -q "${project}/public" "$caddy_file"
}

@test "site_link with non-Laravel project uses project root" {
    local project="${BATS_TEST_TMPDIR}/static-site"
    mkdir -p "$project"

    site_link "staticsite" "$project"

    local caddy_file="${STACK_SITES_DIR}/staticsite.test.caddy"
    [[ -f "$caddy_file" ]]
    # Should use the project root directly, not /public
    grep -q "root \* ${project}$" "$caddy_file"
}

@test "site_link with nonexistent path fails" {
    run site_link "badsite" "/nonexistent/path/that/does/not/exist"
    [[ "$status" -ne 0 ]]
}

@test "site_link rejects invalid site names (path traversal)" {
    run site_link "../evil" "${BATS_TEST_TMPDIR}"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"Invalid site name"* ]]
}

@test "site_link rejects site names with spaces" {
    run site_link "my site" "${BATS_TEST_TMPDIR}"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"Invalid site name"* ]]
}

# --- site_unlink ---

@test "site_unlink removes caddy file" {
    # First create a site config
    local project="${BATS_TEST_TMPDIR}/unlinkme"
    mkdir -p "$project"
    site_link "unlinkme" "$project"

    local caddy_file="${STACK_SITES_DIR}/unlinkme.test.caddy"
    [[ -f "$caddy_file" ]]

    site_unlink "unlinkme"
    [[ ! -f "$caddy_file" ]]
}

@test "site_unlink for non-linked site fails" {
    run site_unlink "nonexistent"
    [[ "$status" -ne 0 ]]
}

# --- site_list ---

@test "site_list with no sites shows 'No sites linked'" {
    QUIET=false
    run site_list
    [[ "$output" == *"No sites linked"* ]]
}

@test "site_list with sites shows domain and root" {
    local project="${BATS_TEST_TMPDIR}/listed-app"
    mkdir -p "$project"
    site_link "listedapp" "$project"

    run site_list
    [[ "$output" == *"listedapp.test"* ]]
    [[ "$output" == *"$project"* ]]
}
