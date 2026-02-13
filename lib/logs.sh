#!/usr/bin/env bash
#
# logs.sh - Laravel log discovery and tailing
#
# Discovers projects by parsing linked site Caddyfiles.
# For each site, extracts the root path, walks up to find storage/logs/.
# Laravel-only — non-Laravel projects are silently skipped.

[[ -n "${_STACK_LOGS_LOADED:-}" ]] && return
_STACK_LOGS_LOADED=1

if [[ -z "${_STACK_COMMON_LOADED:-}" ]]; then
    echo "Error: common.sh must be sourced before logs.sh" >&2
    exit 1
fi

# =============================================================================
# Discovery
# =============================================================================

# Discover all linked projects that have Laravel logs.
# Output: "site-name|/path/to/storage/logs" (one per line)
log_discover_projects() {
    if [[ ! -d "$STACK_SITES_DIR" ]]; then
        return 0
    fi

    for caddy_file in "${STACK_SITES_DIR}"/*.caddy; do
        [[ -f "$caddy_file" ]] || continue
        local root
        root=$(grep 'root \*' "$caddy_file" 2>/dev/null | awk '{print $3}')
        [[ -z "$root" ]] && continue

        # Walk up from public/ to find storage/logs
        local project_dir="${root%/public}"
        local log_dir="${project_dir}/storage/logs"

        if [[ -d "$log_dir" ]]; then
            local domain
            domain=$(basename "$caddy_file" .caddy)
            local site_name="${domain%.${STACK_TLD}}"
            echo "${site_name}|${log_dir}"
        fi
    done
}

# Get the most recent laravel log file for a log directory.
log_latest_file() {
    local log_dir="$1"
    ls -t "${log_dir}"/laravel*.log 2>/dev/null | head -1
}

# =============================================================================
# Tailing
# =============================================================================

# Tail logs for a project, with optional grep filter.
# Usage: log_tail "myapp" ["ERROR"]
log_tail() {
    local project_name="$1"
    local filter="${2:-}"

    # Find the project's log directory
    local log_dir=""
    while IFS='|' read -r name dir; do
        if [[ "$name" == "$project_name" ]]; then
            log_dir="$dir"
            break
        fi
    done < <(log_discover_projects)

    if [[ -z "$log_dir" ]]; then
        log_error "No logs found for project: ${project_name}"
        echo ""
        echo "Available projects:"
        log_discover_projects | cut -d'|' -f1 | sed 's/^/  /'
        return 1
    fi

    local log_file
    log_file=$(log_latest_file "$log_dir")

    if [[ -z "$log_file" ]]; then
        log_error "No log files in: ${log_dir}"
        return 1
    fi

    log_info "Tailing: ${log_file}"
    log_dim "Press Ctrl+C to stop"
    echo ""

    if [[ -n "$filter" ]]; then
        tail -f "$log_file" | grep --line-buffered -i "$filter"
    else
        tail -f "$log_file"
    fi
}
