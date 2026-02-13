# stack

A CLI for managing a local PHP development environment on macOS. Wraps Homebrew services (Caddy, PHP-FPM, MySQL, Redis, dnsmasq, Mailpit) into a single interface with automatic HTTPS, DNS, and PHP version switching.

```
stack up                          # Start all services
stack site link myapp             # https://myapp.test -> ./public
stack php 8.3                     # Switch PHP version
stack status                      # Dashboard
```

## Quick Start

```bash
stack install         # Installs dependencies, configures DNS, starts services
stack site link       # Link current directory as a .test site
open https://$(basename "$PWD").test
```

## Commands

| Command | Description |
|---------|-------------|
| `stack up [service...]` | Start services (required only, or specify names) |
| `stack down [service...]` | Stop services (all, or specify names) |
| `stack restart [service...]` | Restart services |
| `stack status` | Dashboard: PHP, services, sites, DNS health |
| `stack php [version]` | Show or switch PHP version |
| `stack site <link\|unlink\|list\|open>` | Manage linked sites |
| `stack log [project] [--grep pattern]` | Tail Laravel logs |
| `stack mail [open\|status\|env]` | Mailpit UI, status, or .env snippet |
| `stack install` | One-time bootstrap (idempotent) |
| `stack doctor` | Health check across all components |

Every command supports `-h` / `--help` for detailed usage.

## Services

| Service | Port | Required | Notes |
|---------|------|----------|-------|
| dnsmasq | 53 | Yes | Resolves `*.test` to `127.0.0.1` (privileged port, uses sudo) |
| Caddy | 443 | Yes | Reverse proxy with automatic local TLS |
| PHP-FPM | -- | Yes | Connected via stable socket symlink |
| MySQL | 3306 | Yes | |
| Redis | 6379 | Yes | |
| Mailpit | 8025 | Yes | SMTP on `:1025`, UI on `:8025` |
| PostgreSQL 16 | 5432 | No | `stack up postgresql` to start |
| MinIO | 9000 | No | `stack up minio` to start |

`stack up` starts required services. `stack up --all` includes optional ones.

## Prerequisites

- macOS (Apple Silicon or Intel)
- [Homebrew](https://brew.sh)
- Bash 4+ (`brew install bash` -- macOS ships 3.2)

`stack install` handles everything else.

---

<details>
<summary><strong>Configuration</strong></summary>

### Defaults

All configuration lives in `lib/config.sh` and can be overridden two ways:

1. **Environment variables** -- set before invoking `stack`
2. **Config file** -- `~/.config/stack/stack.conf` (sourced after defaults)

| Variable | Default | Description |
|----------|---------|-------------|
| `STACK_TLD` | `test` | TLD for linked sites (`myapp.test`) |
| `PHP_DEFAULT_VERSION` | `8.4` | Default PHP version for `stack install` |
| `CADDY_HTTP_PORT` | `80` | |
| `CADDY_HTTPS_PORT` | `443` | |
| `STACK_CONFIG_DIR` | `~/.config/stack` | Config root |
| `STACK_SITES_DIR` | `$STACK_CONFIG_DIR/sites` | Per-site Caddyfile snippets |
| `STACK_LOGS_DIR` | `$STACK_CONFIG_DIR/logs` | Caddy access logs |
| `STACK_CADDYFILE` | `$STACK_CONFIG_DIR/Caddyfile` | Root Caddyfile (auto-generated) |
| `STACK_FPM_SOCKET` | `$STACK_CONFIG_DIR/php-fpm.sock` | Stable symlink to active PHP-FPM socket |
| `HOMEBREW_PREFIX` | Auto-detected | `/opt/homebrew` (ARM) or `/usr/local` (Intel) |

### Example `stack.conf`

```bash
STACK_TLD="dev"
PHP_DEFAULT_VERSION="8.3"
```

</details>

<details>
<summary><strong>How It Works</strong></summary>

### Site Linking

When you run `stack site link myapp /path/to/project`:

1. Detects Laravel projects (has `public/` dir) and serves `public/`, otherwise serves root
2. Generates a per-site Caddyfile at `~/.config/stack/sites/myapp.test.caddy`
3. Rebuilds the root Caddyfile (imports all `sites/*.caddy`)
4. Reloads Caddy (zero-downtime)

### PHP Version Switching

`stack php 8.3` does the following atomically:

1. Stops all PHP-FPM instances
2. `brew unlink` all PHP versions
3. `brew link php@8.3 --force --overwrite`
4. Updates the socket symlink (`~/.config/stack/php-fpm.sock` -> versioned socket)
5. Starts PHP-FPM for the new version
6. Reloads Caddy

All Caddyfiles reference the stable symlink, so no site configs need updating.

### DNS Resolution

dnsmasq resolves `*.test` to `127.0.0.1`. The macOS resolver file at `/etc/resolver/test` directs `.test` queries to dnsmasq on `127.0.0.1`.

</details>

<details>
<summary><strong>Architecture</strong></summary>

```
stack/
  bin/stack              # Entry point: arg parsing, command dispatch
  commands/
    up.sh                # stack up — start services
    down.sh              # stack down — stop services
    restart.sh           # stack restart
    status.sh            # stack status — dashboard
    php.sh               # stack php — show/switch PHP
    site.sh              # stack site — link/unlink/list/open
    log.sh               # stack log — tail Laravel logs
    mail.sh              # stack mail — Mailpit management
    install.sh           # stack install — one-time bootstrap
    doctor.sh            # stack doctor — health checks
  lib/
    config.sh            # Paths, defaults, colors, output helpers
    common.sh            # Step counter, port checks, filesystem, confirm
    services.sh          # Service registry, brew service cache, start/stop/restart
    sites.sh             # Caddy config generation, site link/unlink
    php.sh               # PHP version detection, switching, FPM socket
    dns.sh               # dnsmasq + macOS resolver configuration
    logs.sh              # Laravel log discovery and tailing
  completions/
    _stack               # Zsh completions (dynamic: versions, sites)
  tests/
    test_helper.bash     # Shared setup, stubs, sandbox config
    common.bats          # Common utility tests (8 cases)
    services.bats        # Service registry tests (10 cases)
    sites.bats           # Site management tests (11 cases)
    php.bats             # PHP management tests (9 cases)
```

### Source Order

`bin/stack` sources `config.sh` then `common.sh`. Each command sources the libraries it needs. Source guards (`_STACK_*_LOADED`) prevent double-sourcing. Every library validates its dependencies are loaded.

### Service Registry

Services are defined as pipe-delimited strings (`"formula|port|description|required"`) with accessor functions (`svc_formula`, `svc_port`, etc.). The ordered `STACK_SERVICES` array controls start/stop sequence: infrastructure first, apps last. `brew services list` output is cached per invocation for performance.

</details>

<details>
<summary><strong>Testing</strong></summary>

### Running Tests

```bash
# Requires bash 4+ in PATH (macOS ships bash 3.2)
PATH="/opt/homebrew/bin:$PATH" bats tests/
```

### Test Design

Tests run in a sandbox: all config paths redirect to `$BATS_TEST_TMPDIR`, external commands (`brew`, `lsof`, `php`, `caddy`, `sudo`, `open`) are stubbed, and source guards are reset between tests so libraries can be re-loaded cleanly.

### Adding Tests

1. Create `tests/<topic>.bats` (or add to an existing file)
2. Load the helper and source needed libraries in `setup()`:
   ```bash
   setup() {
       load test_helper
       setup_stack
       source "${STACK_ROOT}/lib/services.sh"
   }
   ```
3. Stub any command behavior specific to your test
4. Use `run` for assertions on exit status and output:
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
| `common.bats` | 8 | Step counter, port checking, config dirs, commands, confirm |
| `services.bats` | 10 | Accessors, service resolution, registry integrity |
| `sites.bats` | 11 | Caddy config, link/unlink, validation, listing |
| `php.bats` | 9 | Version detection, socket paths, symlinks, switching |

</details>

<details>
<summary><strong>Zsh Completions</strong></summary>

The `completions/_stack` file provides tab completion for all commands, services, PHP versions (dynamically from `$HOMEBREW_PREFIX/opt/`), site names (from linked sites), and project names (for `stack log`).

### Installation

Add to your `.zshrc`:

```bash
fpath=(~/dotfiles/stack/completions $fpath)
autoload -Uz compinit && compinit
```

</details>
