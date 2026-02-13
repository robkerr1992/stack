# stack log [project] [--grep pattern]

source "${STACK_ROOT}/lib/sites.sh"
source "${STACK_ROOT}/lib/logs.sh"

usage_log() {
    cat << EOF
Usage: stack log [project] [--grep <pattern>]

Tail Laravel logs for a linked project.
Lists available projects if none specified.

Options:
  --grep <pattern>   Filter log output (case-insensitive)

Examples:
  stack log                       # List projects with logs
  stack log myapp                 # Tail myapp's latest Laravel log
  stack log myapp --grep ERROR    # Tail with filter

EOF
    exit 0
}

filter=""
project=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)  usage_log ;;
        --grep)
            if [[ $# -lt 2 ]]; then
                log_error "--grep requires a pattern argument"
                exit 1
            fi
            filter="$2"; shift 2
            ;;
        *)          project="$1"; shift ;;
    esac
done

if [[ -z "$project" ]]; then
    print_header "Projects with Logs"
    found=false
    while IFS='|' read -r name dir; do
        found=true
        latest=$(log_latest_file "$dir")
        if [[ -n "$latest" ]]; then
            size=$(du -h "$latest" | cut -f1 | xargs)
            modified=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M" "$latest" 2>/dev/null || echo "?")
            printf "  %-20s %s  (%s)\n" "$name" "$size" "$modified"
        fi
    done < <(log_discover_projects)

    if [[ "$found" == false ]]; then
        log_info "  No projects with logs found"
        log_dim "  Link a site first: stack site link"
    fi
else
    log_tail "$project" "$filter"
fi
