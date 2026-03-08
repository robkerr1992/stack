# stack up [service...] [--all]
#
# Start services. Starts all required services if none specified.
# Use --all to include optional services (postgresql, minio).
#
# Behavior:
#   - Checks for port conflicts before starting each service
#   - Collects failures and reports summary (does not bail on first error)
#   - Already-running services are silently skipped

source "${STACK_ROOT}/lib/services.sh"

usage_up() {
    cat << EOF
Usage: stack up [service...] [--all]

Start services. Starts all required services if none specified.

Services: ${STACK_SERVICES[*]}

Options:
  --all    Start ALL services (including optional: postgresql, minio)

Examples:
  stack up                  # Start required services
  stack up mysql redis      # Start specific services
  stack up --all            # Start everything

EOF
    exit 0
}

# Parse flags
ALL=false
services=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage_up ;;
        --all)     ALL=true; shift ;;
        *)         services+=("$1"); shift ;;
    esac
done

if [[ "$ALL" == true ]]; then
    services=("${STACK_SERVICES[@]}")
fi

mapfile -t targets < <(resolve_services "up" "${services[@]}")

print_header "Starting services"

failed=()
warned=()
for svc in "${targets[@]}"; do
    if svc_start "$svc"; then
        continue
    fi
    # Privileged services (dnsmasq) may already be running from a previous
    # `sudo stack up` or `stack install`. Treat failure as a warning when
    # the service wasn't explicitly requested — it likely just needs sudo.
    if [[ ${#services[@]} -eq 0 && "$(svc_port "$svc")" == "0" ]]; then
        warned+=("$svc")
    else
        failed+=("$svc")
    fi
done

echo ""
if [[ ${#warned[@]} -gt 0 ]]; then
    log_warn "Could not start: ${warned[*]} (may need sudo)"
fi
if [[ ${#failed[@]} -gt 0 ]]; then
    log_error "Failed to start: ${failed[*]}"
    exit 1
else
    log_success "All services started"
fi
