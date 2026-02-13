# stack down [service...]
#
# Stop services. Stops ALL stack-managed services if none specified.
# Stops in reverse order (apps -> databases -> infrastructure).

source "${STACK_ROOT}/lib/services.sh"

usage_down() {
    cat << EOF
Usage: stack down [service...]

Stop services. Stops all running stack services if none specified.

Services: ${STACK_SERVICES[*]}

Examples:
  stack down                # Stop all services
  stack down mysql redis    # Stop specific services

EOF
    exit 0
}

services=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage_down ;;
        *)         services+=("$1"); shift ;;
    esac
done

mapfile -t targets < <(resolve_services "down" "${services[@]}")

print_header "Stopping services"

failed=()
for svc in "${targets[@]}"; do
    svc_stop "$svc" || failed+=("$svc")
done

echo ""
if [[ ${#failed[@]} -gt 0 ]]; then
    log_error "Failed to stop: ${failed[*]}"
    exit 1
else
    log_success "All services stopped"
fi
