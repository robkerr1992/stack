# stack php [version]
#
# With no args: show current version and list all installed.
# With a version: switch to it.

source "${STACK_ROOT}/lib/php.sh"

usage_php() {
    cat << EOF
Usage: stack php [version]

Show current PHP version or switch to a different one.

Examples:
  stack php           # Show current and installed versions
  stack php 8.3       # Switch to PHP 8.3
  stack php 8.4       # Switch to PHP 8.4

Install new versions with: brew install php@<version>

EOF
    exit 0
}

case "${1:-}" in
    -h|--help) usage_php ;;
    "")
        # Show current and available versions
        current=$(php_current_version)

        print_header "PHP Versions"
        for ver in "${PHP_SUPPORTED_VERSIONS[@]}"; do
            if [[ -d "${HOMEBREW_PREFIX}/opt/php@${ver}" ]]; then
                if [[ "$ver" == "$current" ]]; then
                    echo -e "  ${GREEN}* ${ver}${NC} (active)"
                else
                    echo -e "  ${DIM}  ${ver}${NC}"
                fi
            fi
        done
        echo ""
        echo "Switch: stack php <version>"
        ;;
    *)
        php_switch "$1"
        ;;
esac
