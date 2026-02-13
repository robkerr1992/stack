# stack restart [service...]
#
# Restart services. Starts them if not running.
# Restarts all required services if none specified.

source "${STACK_ROOT}/lib/services.sh"

usage_restart() {
    cat << EOF
Usage: stack restart [service...]

Restart services. Starts them if not running.

Services: ${STACK_SERVICES[*]}

Examples:
  stack restart              # Restart required services
  stack restart php caddy    # Restart specific services

EOF
    exit 0
}

services=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage_restart ;;
        *)         services+=("$1"); shift ;;
    esac
done

mapfile -t targets < <(resolve_services "up" "${services[@]}")

print_header "Restarting services"

failed=()
for svc in "${targets[@]}"; do
    svc_restart "$svc" || failed+=("$svc")
done

echo ""
if [[ ${#failed[@]} -gt 0 ]]; then
    log_error "Failed to restart: ${failed[*]}"
    exit 1
else
    log_success "All services restarted"
fi
