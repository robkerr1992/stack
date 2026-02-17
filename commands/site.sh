# stack site {link|unlink|list|open}

source "${STACK_ROOT}/lib/services.sh"
source "${STACK_ROOT}/lib/php.sh"
source "${STACK_ROOT}/lib/sites.sh"
source "${STACK_ROOT}/lib/dns.sh"

usage_site() {
    cat << EOF
Usage: stack site <command> [args]

Commands:
  link [name] [path]    Link a directory as https://<name>.${STACK_TLD}
  unlink <name>         Remove a linked site
  list                  List all linked sites
  open <name>           Open site in browser

Defaults:
  name - basename of current directory
  path - current directory

Examples:
  stack site link                    # Link pwd as https://\$(basename pwd).${STACK_TLD}
  stack site link myapp              # Link pwd as https://myapp.${STACK_TLD}
  stack site link myapp /path/to/app # Link specific path
  stack site unlink myapp
  stack site list
  stack site open myapp

EOF
    exit 0
}

[[ $# -lt 1 ]] && usage_site

SUBCMD="$1"; shift

case "$SUBCMD" in
    link)
        site_name="${1:-$(basename "$(pwd)")}"
        site_path="${2:-$(pwd)}"
        site_link "$site_name" "$site_path"
        ;;
    unlink)
        [[ $# -lt 1 ]] && { log_error "Usage: stack site unlink <name>"; exit 1; }
        site_unlink "$1"
        ;;
    list)
        print_header "Linked Sites"
        site_list
        ;;
    open)
        [[ $# -lt 1 ]] && { log_error "Usage: stack site open <name>"; exit 1; }
        site_open "$1"
        ;;
    -h|--help) usage_site ;;
    *)
        log_error "Unknown site command: ${SUBCMD}"
        usage_site
        ;;
esac
