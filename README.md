# stack

A CLI for managing a local PHP development environment on macOS. Wraps Homebrew services (Caddy, PHP-FPM, MySQL, Redis, dnsmasq, Mailpit) into a single interface with automatic HTTPS, wildcard DNS, and PHP version switching.

```
stack up                          # Start all services
stack site link myapp             # https://myapp.test -> ./public
stack php 8.3                     # Switch PHP version
stack status                      # Dashboard
```

## Quick Start

```bash
# 1. Install
stack install

# 2. Link a project
cd ~/code/myapp
stack site link

# 3. Open in browser
stack site open myapp        # opens https://myapp.test
```

`stack install` handles everything: Homebrew formulas, DNS configuration, TLS certificates, PHP-FPM socket setup, and starting all services. Run it again anytime -- it's idempotent.

## Prerequisites

- macOS (Apple Silicon or Intel)
- [Homebrew](https://brew.sh)
- Bash 4+ (`brew install bash` -- macOS ships 3.2, stack auto-detects and re-execs under Homebrew's bash)

## Installation

```bash
# Clone the repo
git clone https://github.com/robkerr1992/stack.git ~/.stack

# Symlink the binary into your PATH
ln -sf ~/.stack/bin/stack ~/.local/bin/stack

# Optional: Zsh completions
echo 'fpath=(~/.stack/completions $fpath)' >> ~/.zshrc
```

---

## Commands

### `stack up [service...] [--all]`

Start services. With no arguments, starts all **required** services. Use `--all` to include optional services (PostgreSQL, MinIO).

```bash
stack up                  # Start required services
stack up mysql redis      # Start specific services
stack up --all            # Start everything including optional
```

- Checks for port conflicts before starting each service
- Already-running services are silently skipped
- Collects failures and reports a summary (doesn't bail on first error)

### `stack down [service...]`

Stop services. With no arguments, stops **all** stack-managed services in reverse order (apps -> databases -> infrastructure).

```bash
stack down                # Stop all services
stack down mysql redis    # Stop specific services
```

### `stack restart [service...]`

Restart services. Starts them if not currently running.

```bash
stack restart              # Restart required services
stack restart php caddy    # Restart specific services
```

### `stack status`

Dashboard showing PHP version, service states, linked sites, and health checks.

```
PHP
───
  Version:         PHP 8.4
  Binary:          /opt/homebrew/bin/php
  FPM Socket:      /opt/homebrew/var/run/php/php8.4-fpm.sock

Services
────────
  ● Caddy            running :443
  ● PHP-FPM          running
  ● MySQL            running :3306
  ● Redis            running :6379
  ● Mailpit          running :8025

Sites
─────
  DOMAIN                         ROOT
  https://myapp.test             /Users/me/code/myapp/public

Health
──────
  ● DNS (*.test -> 127.0.0.1)
  ● FPM socket (/Users/me/.config/stack/php-fpm.sock)
```

### `stack php [version]`

Show or switch PHP versions. With no arguments, lists installed versions and highlights the active one.

```bash
stack php           # Show current and installed versions
stack php 8.3       # Switch to PHP 8.3
stack php 8.4       # Switch to PHP 8.4
```

Switching is atomic: stops all FPM instances, unlinks all PHP versions, links the target, updates the FPM socket symlink, starts FPM, and reloads Caddy. All linked sites continue working without config changes because they reference a stable socket symlink.

Install additional versions with `brew install php@<version>`.

### `stack site <command>`

Manage linked sites. Each linked directory becomes a `.test` site served over HTTPS via Caddy.

```bash
stack site link                    # Link pwd as https://$(basename $PWD).test
stack site link myapp              # Link pwd as https://myapp.test
stack site link myapp /path/to/app # Link specific directory
stack site unlink myapp            # Remove site
stack site list                    # Show all linked sites
stack site open myapp              # Open in browser
```

**Laravel detection**: If the project directory contains a `public/` subdirectory, the web root is set to `public/`. Otherwise the project root is served directly.

**Site names** must contain only letters, numbers, hyphens, and underscores (`^[a-zA-Z0-9_-]+$`).

### `stack log [project] [--grep pattern]`

Tail Laravel logs for linked projects. Discovers log directories by walking up from each site's web root to find `storage/logs/`.

```bash
stack log                       # List projects with logs (size, last modified)
stack log myapp                 # Tail latest laravel*.log
stack log myapp --grep ERROR    # Filter output (case-insensitive)
```

### `stack mail [open|status|env]`

Mailpit management. Mailpit captures all outgoing mail from your local apps.

```bash
stack mail                # Open Mailpit UI in browser (default)
stack mail open           # Same as above
stack mail status         # Show Mailpit status and URLs
stack mail env            # Print Laravel .env configuration snippet
```

**Endpoints**: SMTP on `localhost:1025`, Web UI on `http://localhost:8025`.

### `stack install [--skip-brew] [--skip-services]`

One-time bootstrap. Safe to re-run -- each step checks state before acting.

**What it does** (8 steps):

1. Verifies Homebrew is installed
2. Installs brew formulas (caddy, dnsmasq, php, mysql, redis, mailpit)
3. Creates config directories (`~/.config/stack/`)
4. Configures dnsmasq DNS for `*.test` resolution
5. Links PHP, configures FPM to use Unix socket, creates stable socket symlink
6. Generates root Caddyfile, symlinks it to Homebrew's expected path
7. Installs Caddy's local CA certificate (requires sudo)
8. Starts all services

**Options**:
- `--skip-brew` -- Skip formula installation (useful for re-configuring)
- `--skip-services` -- Install and configure but don't start services

### `stack doctor`

Non-destructive health check across all components. Reports `[PASS]`, `[FAIL]`, and `[WARN]` with color coding.

**Checks**: commands exist, config directory, Caddyfile syntax, DNS resolver, DNS resolution, service running state, port listening, PHP version, PHP extensions (pdo_mysql, redis), FPM socket symlink, Laravel Herd conflicts.

```bash
stack doctor
```

Every command supports `-h` / `--help` for detailed usage.

---

## Services

| Service | Port | Required | Notes |
|---------|------|----------|-------|
| dnsmasq | 53 | Yes | Resolves `*.test` to `127.0.0.1`. Privileged port, managed with sudo. |
| Caddy | 443 | Yes | Reverse proxy with automatic local TLS via internal CA |
| PHP-FPM | -- | Yes | Connected via stable socket symlink (no port) |
| MySQL | 3306 | Yes | Root user, no password by default |
| Redis | 6379 | Yes | |
| Mailpit | 8025 | Yes | SMTP on `:1025`, Web UI on `:8025` |
| PostgreSQL 16 | 5432 | No | Start with `stack up postgresql` |
| MinIO | 9000 | No | Start with `stack up minio` |

**Start order**: infrastructure (dnsmasq, caddy) -> databases (mysql, redis) -> apps (mailpit). Stop order is reversed.

`stack up` starts required services only. `stack up --all` includes optional ones.

---

## Configuration

All configuration lives in `lib/config.sh` with sensible defaults. Override in two ways:

1. **Environment variables** -- set before invoking `stack`
2. **Config file** -- `~/.config/stack/stack.conf` (sourced after defaults)

### Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `STACK_TLD` | `test` | TLD for linked sites (`myapp.test`) |
| `PHP_DEFAULT_VERSION` | `8.4` | Default PHP version for `stack install` |
| `CADDY_HTTP_PORT` | `80` | Caddy HTTP port |
| `CADDY_HTTPS_PORT` | `443` | Caddy HTTPS port |
| `STACK_CONFIG_DIR` | `~/.config/stack` | Config root |
| `STACK_SITES_DIR` | `$STACK_CONFIG_DIR/sites` | Per-site Caddyfile snippets |
| `STACK_LOGS_DIR` | `$STACK_CONFIG_DIR/logs` | Caddy access logs (JSON) |
| `STACK_CADDYFILE` | `$STACK_CONFIG_DIR/Caddyfile` | Root Caddyfile (auto-generated) |
| `STACK_FPM_SOCKET` | `$STACK_CONFIG_DIR/php-fpm.sock` | Stable symlink to active PHP-FPM socket |
| `HOMEBREW_PREFIX` | Auto-detected | `/opt/homebrew` (ARM) or `/usr/local` (Intel) |

### Example `stack.conf`

```bash
# Use .dev TLD instead of .test
STACK_TLD="dev"

# Default to PHP 8.3 on fresh install
PHP_DEFAULT_VERSION="8.3"

# Move Caddy off port 443 (e.g., Tailscale conflict)
CADDY_HTTPS_PORT=4443
```

### Filesystem Layout

```
~/.config/stack/
  stack.conf                    # User config overrides
  Caddyfile                     # Root Caddyfile (auto-generated, imports sites/*.caddy)
  php-fpm.sock                  # Symlink -> /opt/homebrew/var/run/php/php8.4-fpm.sock
  sites/
    myapp.test.caddy            # Per-site Caddyfile snippet
    another.test.caddy
  logs/
    myapp.test.log              # Per-site Caddy access log (JSON)
    another.test.log
```

---

## How It Works

### Site Linking

When you run `stack site link myapp /path/to/project`:

1. Validates the site name (alphanumeric, hyphens, underscores only)
2. Detects Laravel projects (has `public/` dir) and sets web root to `public/`, otherwise serves the project root
3. Generates a per-site Caddyfile at `~/.config/stack/sites/myapp.test.caddy` with:
   - gzip encoding
   - PHP-FPM via the stable socket symlink
   - File server with Laravel-style `try_files` rewrites
   - Internal TLS (Caddy's local CA)
   - JSON access logging
4. Rebuilds the root Caddyfile (imports all `sites/*.caddy`)
5. Validates and reloads Caddy (zero-downtime)

### PHP Version Switching

`stack php 8.3` performs an atomic switch:

1. Stops all PHP-FPM instances (current + all versioned)
2. `brew unlink` all PHP versions
3. `brew link php@8.3 --force --overwrite`
4. Patches `www.conf` to use Unix socket (if still on TCP default)
5. Updates the stable socket symlink: `~/.config/stack/php-fpm.sock` -> `/opt/homebrew/var/run/php/php8.3-fpm.sock`
6. Starts PHP-FPM for the new version
7. Reloads Caddy (if running)

All Caddyfiles reference the stable symlink, so no site configs need updating when switching PHP versions.

### DNS Resolution

dnsmasq resolves all `*.test` domains to `127.0.0.1`:

1. **dnsmasq config** (`/opt/homebrew/etc/dnsmasq.d/stack.conf`): `address=/.test/127.0.0.1`
2. **macOS resolver** (`/etc/resolver/test`): `nameserver 127.0.0.1` -- tells macOS to send `.test` queries to dnsmasq
3. **Caddy** serves the matching site over HTTPS with an internally-signed certificate

### Service Management

Services are managed through Homebrew's `brew services` interface. Stack adds:

- **Port conflict detection** before starting (identifies the conflicting process by PID and name)
- **Cached `brew services list`** output per invocation (avoids repeated subprocess calls)
- **Automatic sudo** for dnsmasq (port 53 is privileged)
- **Ordered start/stop** sequence: infrastructure first, apps last (reversed for stop)
- **Error collection** instead of fail-fast: reports all failures at the end

---

## Architecture

```
stack/
  bin/stack              # Entry point: bash 4+ re-exec, PATH setup, command dispatch
  lib/
    config.sh            # Paths, defaults, colors, output helpers, user config loading
    common.sh            # Step counter, port checks, filesystem helpers, confirm prompt
    services.sh          # Service registry, brew service cache, start/stop/restart/status
    sites.sh             # Caddy config generation, site link/unlink/list/open, caddy reload
    php.sh               # PHP version detection, switching, FPM socket management
    dns.sh               # dnsmasq + macOS resolver configuration and validation
    logs.sh              # Laravel log discovery (from linked sites) and tailing
  commands/
    up.sh                # stack up — start services
    down.sh              # stack down — stop services
    restart.sh           # stack restart — restart services
    status.sh            # stack status — dashboard
    php.sh               # stack php — show/switch PHP
    site.sh              # stack site — link/unlink/list/open
    log.sh               # stack log — tail Laravel logs
    mail.sh              # stack mail — Mailpit management
    install.sh           # stack install — one-time bootstrap
    doctor.sh            # stack doctor — health checks
  completions/
    _stack               # Zsh completions (dynamic: PHP versions, site names, projects)
  tests/
    test_helper.bash     # Shared setup, stubs, sandbox config
    common.bats          # Common utility tests (8 cases)
    services.bats        # Service registry tests (10 cases)
    sites.bats           # Site management tests (11 cases)
    php.bats             # PHP management tests (9 cases)
```

### Source Order and Guards

`bin/stack` sources `config.sh` then `common.sh`. Each command sources only the libraries it needs. Every library has a double-source guard (`[[ -n "${_STACK_*_LOADED:-}" ]] && return`) and validates its dependencies are loaded first.

```
bin/stack
  ├── lib/config.sh        (always loaded first — paths, defaults, colors)
  │   └── ~/.config/stack/stack.conf   (user overrides, sourced after defaults)
  └── lib/common.sh        (always loaded second — utilities)
      └── commands/<cmd>.sh (loaded on demand)
          └── lib/services.sh, lib/php.sh, lib/sites.sh, etc. (as needed)
```

### Service Registry

Services are defined as pipe-delimited strings in `lib/services.sh`:

```bash
SERVICE_MYSQL="mysql|3306|MySQL|true"
#              formula|port|description|required
```

Accessor functions (`svc_formula`, `svc_port`, `svc_description`, `svc_required`) parse fields by splitting on `|` using bash arrays. The ordered `STACK_SERVICES` array controls start/stop sequence.

PHP gets special handling: `_detect_php_formula()` reads the Homebrew symlink at `${HOMEBREW_PREFIX}/bin/php` to resolve the actual versioned formula (e.g., `php@8.4`) since Homebrew registers versioned PHP as a separate service.

### Caddy Integration

Stack generates and manages Caddyfiles automatically:

- **Root Caddyfile** (`~/.config/stack/Caddyfile`): Global settings + `import sites/*.caddy`
- **Per-site snippets** (`~/.config/stack/sites/<name>.test.caddy`): Individual site configs
- **Homebrew symlink** (`/opt/homebrew/etc/Caddyfile` -> `~/.config/stack/Caddyfile`): Caddy's brew-managed plist reads from this path

Config is validated before every reload. If validation fails, the reload is aborted and the user is told how to debug.

---

## Testing

Tests use [bats-core](https://github.com/bats-core/bats-core) (Bash Automated Testing System).

### Running Tests

```bash
# Requires bash 4+ in PATH (macOS system bash is 3.2)
PATH="/opt/homebrew/bin:$PATH" bats tests/

# Run a specific test file
PATH="/opt/homebrew/bin:$PATH" bats tests/services.bats
```

### Test Design

Tests run in a complete sandbox:

- **Isolated config paths**: All `STACK_*` paths redirect to `$BATS_TEST_TMPDIR` (cleaned up automatically)
- **Stubbed external commands**: `brew`, `lsof`, `php`, `caddy`, `sudo`, `open` are replaced with no-op functions
- **Source guard reset**: `_STACK_*_LOADED` variables are unset between tests so libraries can be re-sourced cleanly
- **No real services**: Tests never touch Homebrew, start/stop services, or modify system state

### Test Helper

`tests/test_helper.bash` provides the `setup_stack()` function that every test calls in its `setup()`:

```bash
setup() {
    load test_helper
    setup_stack
    source "${STACK_ROOT}/lib/services.sh"    # Source libraries needed for this test file
}
```

Override stubbed commands in individual tests:

```bash
@test "port_in_use returns 0 when port is listening" {
    lsof() { return 0; }                      # Override: pretend port is in use
    export -f lsof
    run port_in_use 3306
    [[ "$status" -eq 0 ]]
}
```

### Adding Tests

1. Create `tests/<topic>.bats` or add to an existing file
2. Source needed libraries in `setup()`
3. Use `run` for assertions on exit status and output:

```bash
@test "descriptive behavior name" {
    run some_function "arg"
    [[ "$status" -eq 0 ]]
    [[ "$output" == *"expected text"* ]]
}
```

### Coverage

| File | Cases | Covers |
|------|-------|--------|
| `common.bats` | 8 | Step counter, port checking, config dirs, command validation, confirm |
| `services.bats` | 10 | Accessors, service resolution, registry integrity, PHP formula detection |
| `sites.bats` | 11 | Caddy config generation, link/unlink, input validation, listing |
| `php.bats` | 9 | Version detection, socket paths, symlinks, version switching |
| **Total** | **38** | |

---

## Zsh Completions

The `completions/_stack` file provides tab completion for all commands with dynamic values:

- **Commands**: up, down, restart, status, php, site, log, mail, install, doctor
- **Services**: Dynamic list for up/down/restart
- **PHP versions**: Dynamically discovered from `$HOMEBREW_PREFIX/opt/php@*`
- **Site names**: Dynamically discovered from linked Caddyfiles (for unlink, open)
- **Project names**: Dynamically discovered from linked sites (for log)
- **Subcommands**: site (link/unlink/list/open), mail (open/status/env)

### Installation

Add to your `.zshrc`:

```bash
fpath=(~/.stack/completions $fpath)
autoload -Uz compinit && compinit
```

---

## Troubleshooting

### Port conflict on startup

```
stack up
  mysql: port 3306 in use by mysqld (PID 12345)
```

Another process is using the port. Find it with `lsof -i :3306` and stop it, or stop the conflicting service.

### Caddy port 443 conflict (Tailscale, etc.)

If another application uses port 443, move Caddy to a different port:

```bash
echo 'CADDY_HTTPS_PORT=4443' >> ~/.config/stack/stack.conf
stack restart caddy
```

Sites will then be served at `https://myapp.test:4443`.

### DNS not resolving

```bash
stack doctor    # Check DNS section
```

Common fixes:

```bash
# Verify resolver file exists
cat /etc/resolver/test          # Should contain: nameserver 127.0.0.1

# Restart dnsmasq
stack restart dnsmasq

# Flush macOS DNS cache
sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder
```

### PHP-FPM not connecting

If Caddy returns 502 Bad Gateway:

```bash
# Check socket symlink
ls -la ~/.config/stack/php-fpm.sock

# Check FPM is listening on a socket (not TCP)
grep '^listen' /opt/homebrew/etc/php/8.4/php-fpm.d/www.conf

# Reconfigure and restart
stack restart php
```

If FPM is listening on `127.0.0.1:9000` instead of a socket, `stack install` or `stack php <version>` will fix it automatically.

### Laravel Herd conflicts

Herd and Stack both manage PHP and web serving. If both are running, they may fight over ports and PATH priority. `stack doctor` checks for this:

```
[WARN] Laravel Herd is running (may conflict)
```

Either quit Herd or stop stack services while using Herd.

### Bash version errors

If you see `mapfile: command not found` or `bad substitution`, system bash (3.2) is being used instead of Homebrew's bash (4+). Stack auto-detects and re-execs, but ensure Homebrew bash is installed:

```bash
brew install bash
```

---

## Library Reference

### lib/config.sh

Loaded first by every command. Sets all paths, defaults, and colors. Sources `~/.config/stack/stack.conf` for user overrides.

| Function | Description |
|----------|-------------|
| `log_info(msg)` | Blue text (suppressed when `QUIET=true`) |
| `log_success(msg)` | Green text |
| `log_warn(msg)` | Yellow text to stderr |
| `log_error(msg)` | Red text to stderr |
| `log_step(msg)` | Yellow text (suppressed when `QUIET=true`) |
| `log_dim(msg)` | Dim text (suppressed when `QUIET=true`) |
| `print_header(title)` | Bold title with underline |
| `print_kv(key, value)` | Formatted key-value line |

Colors are terminal-aware and automatically disabled for non-TTY (piped) output.

### lib/common.sh

Shared utilities. Requires `config.sh`.

| Function | Description |
|----------|-------------|
| `steps_init(total)` | Initialize step counter |
| `step(msg)` | Print `[n/total] msg` and increment |
| `port_in_use(port)` | Check if port has a TCP listener (via `lsof`) |
| `port_pid(port)` | Get PID using a port |
| `port_process_name(port)` | Get process name using a port |
| `ensure_config_dirs()` | Create `STACK_CONFIG_DIR`, `STACK_SITES_DIR`, `STACK_LOGS_DIR` |
| `require_command(cmd, hint)` | Verify command exists, print install hint on failure |
| `confirm(msg)` | Y/N prompt. Returns 0 if `FORCE=true` without prompting. |

### lib/services.sh

Service registry and Homebrew service operations. Requires `common.sh`.

| Function | Description |
|----------|-------------|
| `svc_formula(name)` | Get brew formula name for a service |
| `svc_port(name)` | Get primary port (0 = no port check) |
| `svc_description(name)` | Get human-readable label |
| `svc_required(name)` | Get "true" or "false" |
| `resolve_services(mode, [...svcs])` | Resolve service list for up/down/explicit mode |
| `svc_start(name)` | Start a service (with port conflict check) |
| `svc_stop(name)` | Stop a service |
| `svc_restart(name)` | Restart a service (starts if not running) |
| `svc_status(name)` | Print status line (running/stopped, port info) |
| `_detect_php_formula()` | Resolve versioned PHP formula from Homebrew symlink |
| `_brew_services_list()` | Cached `brew services list` output |
| `_brew_services_invalidate()` | Clear the cache (after start/stop/restart) |
| `_brew_svc(name, ...)` | Run brew command, with sudo for dnsmasq |

### lib/sites.sh

Site management and Caddy config generation. Requires `common.sh`.

| Function | Description |
|----------|-------------|
| `site_rebuild_caddyfile()` | Generate root Caddyfile with global settings and import |
| `site_generate_caddy(name, root)` | Generate per-site Caddyfile snippet |
| `caddy_reload()` | Validate and reload Caddy (zero-downtime). Starts Caddy if not running. |
| `site_link(name, [path])` | Link a directory as a `.test` site |
| `site_unlink(name)` | Remove a linked site |
| `site_list()` | Print table of all linked sites |
| `site_open(name)` | Open site URL in default browser |

### lib/php.sh

PHP version detection, switching, and FPM socket management. Requires `common.sh`.

| Function | Description |
|----------|-------------|
| `php_current_version()` | Get active PHP major.minor (e.g., "8.4") |
| `php_installed_versions()` | List all brew-installed PHP versions |
| `php_fpm_socket_path([version])` | Get versioned socket path |
| `php_configure_fpm_socket([version])` | Patch `www.conf` to use Unix socket (idempotent) |
| `php_update_socket_symlink()` | Update stable symlink to current version's socket |
| `php_switch(target)` | Atomic version switch (stop -> unlink -> link -> symlink -> start -> reload) |

### lib/dns.sh

dnsmasq configuration for wildcard TLD resolution. Requires `common.sh`.

| Function | Description |
|----------|-------------|
| `dns_configure()` | Idempotent setup: dnsmasq config + macOS resolver (requires sudo) |
| `dns_check()` | Test DNS resolution via `dscacheutil` |
| `dns_resolver_ok()` | Check if resolver file exists with correct content |

### lib/logs.sh

Laravel log discovery and tailing. Requires `common.sh`.

| Function | Description |
|----------|-------------|
| `log_discover_projects()` | Scan linked sites for Laravel `storage/logs/` directories |
| `log_latest_file(log_dir)` | Get most recent `laravel*.log` in a directory |
| `log_tail(project, [filter])` | Tail logs with optional case-insensitive grep filter |
