# stack status
#
# Show a dashboard of: PHP version, services, linked sites, DNS health.

source "${STACK_ROOT}/lib/services.sh"
source "${STACK_ROOT}/lib/php.sh"
source "${STACK_ROOT}/lib/sites.sh"
source "${STACK_ROOT}/lib/dns.sh"

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
    echo "Usage: stack status"
    echo ""
    echo "Show dashboard: PHP version, services, linked sites, DNS health."
    exit 0
}

# PHP
print_header "PHP"
current_php=$(php_current_version)
print_kv "Version" "PHP ${current_php}"
print_kv "Binary" "$(command -v php)"
if [[ -L "$STACK_FPM_SOCKET" ]]; then
    print_kv "FPM Socket" "$(readlink "$STACK_FPM_SOCKET")"
fi

# Services
print_header "Services"
for svc in "${STACK_SERVICES[@]}"; do
    svc_status "$svc"
done

# Sites
print_header "Sites"
site_list

# Health
print_header "Health"
if dns_check; then
    echo -e "  ${GREEN}●${NC} DNS (*.${STACK_TLD} -> 127.0.0.1)"
else
    echo -e "  ${RED}●${NC} DNS (*.${STACK_TLD} not resolving)"
fi

if [[ -L "$STACK_FPM_SOCKET" ]] && [[ -e "$STACK_FPM_SOCKET" ]]; then
    echo -e "  ${GREEN}●${NC} FPM socket (${STACK_FPM_SOCKET})"
else
    echo -e "  ${RED}●${NC} FPM socket missing or broken"
fi

echo ""
