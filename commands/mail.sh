# stack mail {open|status|env}

source "${STACK_ROOT}/lib/services.sh"

usage_mail() {
    cat << EOF
Usage: stack mail [command]

Mailpit management and .env configuration helper.

Commands:
  open      Open Mailpit UI in browser (default)
  status    Show Mailpit status and URLs
  env       Print .env configuration for Laravel

Mailpit captures all outgoing mail:
  SMTP: localhost:1025
  UI:   http://localhost:8025

EOF
    exit 0
}

SUBCMD="${1:-open}"

case "$SUBCMD" in
    open)
        if ! port_in_use 8025; then
            log_error "Mailpit is not running"
            echo "  Start with: stack up mailpit"
            exit 1
        fi
        open "http://localhost:8025"
        ;;
    status)
        svc_status mailpit
        echo ""
        if port_in_use 8025; then
            print_kv "Web UI" "http://localhost:8025"
            print_kv "SMTP" "localhost:1025"
        fi
        ;;
    env)
        cat << 'ENVBLOCK'
# Mailpit — add to your Laravel .env:
MAIL_MAILER=smtp
MAIL_HOST=127.0.0.1
MAIL_PORT=1025
MAIL_USERNAME=null
MAIL_PASSWORD=null
MAIL_ENCRYPTION=null
MAIL_FROM_ADDRESS="hello@example.com"
MAIL_FROM_NAME="${APP_NAME}"
ENVBLOCK
        ;;
    -h|--help) usage_mail ;;
    *)
        log_error "Unknown mail command: ${SUBCMD}"
        usage_mail
        ;;
esac
