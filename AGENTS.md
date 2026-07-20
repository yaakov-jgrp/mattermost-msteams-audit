# AGENTS.md

## Cursor Cloud specific instructions

This repo is the **Mattermost MS Teams Meetings plugin** (`com.mattermost.msteamsmeetings`):
a Go plugin server (`server/`) plus a React/TS webapp (`webapp/`) that bundle into a
single `.tar.gz` and run *inside* a Mattermost Server. There is no standalone app here.

### Toolchain (already installed by the update script)
- Go per `go.mod` (`go 1.24.6`). `go` uses `GOTOOLCHAIN=auto`, so builds honor the go.mod
  version automatically; a newer toolchain may be auto-fetched only to *install* lint tools.
- Node per `.nvmrc` (`v24.13.1`), installed via `nvm`. NOTE: `/exec-daemon/node` (v22) is
  ahead on `PATH` by default; `~/.bashrc` prepends the nvm v24 bin so `node`/`npm` resolve to
  v24.13.1 in login shells. If a non-login shell picks up v22, run
  `export PATH="$HOME/.nvm/versions/node/v24.13.1/bin:$PATH"`.
- Go lint/test helpers land in `./bin` (`golangci-lint`, `gotestsum`, `mattermost-govet`) via
  `make install-go-tools`.

### Build / lint / test (standard, from repo root)
- Lint: `make check-style` (eslint + `tsc` + golangci-lint + mattermost-govet).
- Test: `make test` (Go `-race` tests + webapp Jest).
- Build bundle: `make dist` → `dist/com.mattermost.msteamsmeetings-<version>.tar.gz`.
- Version is derived from git tags. With no tag it becomes `0.0.0+<hash>`; the local lab tags
  HEAD as `v2.4.1` so the built/deployed bundle reports version `2.4.1`. This fork has **no
  upstream release tags**, so a genuine `v2.4.1` cannot be checked out — the build is current
  `master` HEAD labeled `2.4.1`.

### Local Mattermost lab (for running/auditing the plugin end-to-end)
Everything lives in `dev/lab/` and is disposable + local-only (ports bound to `127.0.0.1`,
all credentials fake). Do **not** point it at a real Microsoft tenant or public server.

- Docker (installed separately, not by the update script) runs as root here; systemd is not
  running, so start the daemon manually if it is down:
  `sudo dockerd` (the lab uses `fuse-overlayfs` + `iptables-legacy`; see `/etc/docker/daemon.json`,
  which sets `features.containerd-snapshotter: false` — required for fuse-overlayfs on Docker 29).
  Starting it in a tmux session is convenient.
- Bring up the full lab (Postgres + Mattermost 10.11 + users + plugin):
  `dev/lab/lab.sh bootstrap`
- Individual steps: `up`, `users`, `configure`, `deploy`, `status`, `logs`, `down`, `destroy`.
- Docker needs root; the script defaults to `sudo docker`. Override with `DOCKER=docker` if your
  user is in the `docker` group.
- Rebuild + redeploy the plugin after code changes: `make dist && dev/lab/lab.sh deploy`.
- URL: http://localhost:8065  (ping: `curl http://localhost:8065/api/v4/system/ping`).
- Fake test accounts (created by `lab.sh users`): `admin/Adminpass123!` (system admin),
  `user1/User1pass123!`, `user2/User2pass123!`, all on team `lab`.

### Non-obvious gotchas
- The plugin **fails to activate until OAuth2 settings are non-empty** (`IsValid()` requires
  `oauth2clientsecret`, `oauth2clientid`, `oauth2authority`). `lab.sh configure`/`deploy` set
  FAKE local values so it activates; the OAuth *connect* flow will redirect to a fake tenant
  and cannot complete (expected — no real Microsoft tenant in this lab).
- The Mattermost container image has no `sh`; use `mmctl --local` (via `dev/lab/lab.sh`) to
  administer it rather than shelling in.
- `dev/lab/docker-compose.yml` mounts `dist/` read-only into the container at `/opt/plugin-dist`
  so `mmctl --local plugin add` can install the freshly built bundle.
