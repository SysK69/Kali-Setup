# Changelog

All notable changes to this project are documented here.
Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
versioning follows [SemVer](https://semver.org/).

## [Unreleased]

### Added
- **apt and pipx manifests** (`tools/apt.list`, `tools/pipx.list`, per-machine `local.pipx.list`) handled by the new `bin/pkg-sync.sh`, called by `setup.sh` and `update-all`. Rule: **apt first**, pipx only when Kali lacks the tool or ships it clearly older (reason written in the manifest). It installs missing tools, removes obsolete pipx tools (`-name`) and pipx copies of apt tools, and lists undeclared pipx packages without removing them.
- README "Make it yours": fork, edit `tools/*.list`, every box follows the fork.
- `update-all` apt step: detects PostgreSQL databases whose collation version no longer matches the system's after a glibc upgrade (PostgreSQL then refuses to create databases - BloodHound CE, Metasploit) and prints the fix in the summary. Only checks a running server, changes nothing.
- README Troubleshooting: BloodHound CE asking for the Neo4j password (leftovers of an older install, clean restart) and the PostgreSQL collation mismatch.
- `update-all` asks for the sudo password **once, at the start** (with a one-line explanation) and keeps the sudo timestamp alive during the run, so an unattended run never stalls on a password prompt halfway.
- First-run hints: `tools/apt.list` lines accept `package | hint`; when `setup.sh` or `update-all` installs that package, the hint is printed at the end of the run (e.g. how to start BloodHound CE and its default login). Not shown on upgrades, which keep config and data.
- **ARM support**: `{arch}` placeholder in `release.list` globs, resolved to this machine's CPU in Go naming (`amd64`, `arm64`, `armv7`, `armv6`, `386`; override with `KALI_SETUP_ARCH`). `chisel` now uses it, so Raspberry Pi and Apple Silicon VMs get a working binary instead of the amd64 one.
- **WSL support** in `update-all`: no kernel/reboot check against `/boot` (the kernel is Windows'), journal cleanup only when systemd runs, and the final notice says to restart WSL (`wsl --shutdown`) instead of rebooting.
- CI `e2e` also runs on **arm64** (`ubuntu-24.04-arm` + arm64 `kali-rolling`); bats tests for `go_arch`.
- CI `e2e` workflow + `tests/e2e.sh`: full install on a fresh `kalilinux/kali-rolling` container - `setup.sh` twice (idempotency) and `update-all`, with checks on wiring, PATH, `/opt/pentest-tools`, tool symlinks and the update summary. Runs on push, PRs and weekly (Kali is rolling).

### Changed
- **No more `gem` step** in `update-all` and no `libyaml-dev`/psych step in `setup.sh`: `sudo gem update` upgraded every system gem (and RubyGems itself) over Kali's packages. Ruby tools now come from apt (`evil-winrm`, `wpscan` in `apt.list`); a gem copy of an `apt.list` tool in `/var/lib/gems` is removed together with its `/usr/local/bin` launcher (also when gem leaves it behind), other gems are left alone. `setup.sh` steps renumbered 0-8.
- Toolset: netexec, bloodyad, BloodHound CE (GUI) and `bloodhound-ce-python` from **apt**; impacket (dev), dploot (Kali ships 3.x vs 4.x) and git-dumper (not in Kali) from **pipx**. The legacy pipx `bloodhound` collector (BloodHound 4.x data) is removed. Docs no longer promise pipx tools that `setup.sh` never installed (netexec, bloodyad, dploot, git-dumper).
- CI: `actions/checkout` v4 → v7 (v4 ran on the deprecated Node.js 20 runtime).
- Landing page (`docs/`): `update-all` and tool-manager tables describe the v1.1.0 features.

### Fixed
- `setup.sh` failed on a Kali without `pipx` (`pipx: command not found` at the impacket step): new step 0 installs missing prerequisites (`git curl python3 pipx zsh`). The psych gem update is skipped when Ruby is absent.
- `setup.sh`: `((removed++))` returned 1 on the first removed impacket script, so `set -e` aborted the run.
- Quick start: `git clone …/Kali-Setup` creates `Kali-Setup/`, so `cd kali-setup` failed - clone into `kali-setup` explicitly.
- Troubleshooting: realign command uses `$KALI_SETUP_REPO` instead of a hard-coded clone path.

## [1.1.0] - 2026-11-28

### Added
- `update-all` self step: detects a rewritten (squashed) upstream history; with a clean work tree it realigns to upstream automatically, keeping the old history in a `backup/pre-rewrite-*` tag, otherwise it prints the manual fix.
- README: Troubleshooting section (rewritten history, `/opt/pentest-tools` permissions, PATH, impacket).
- `update-all`: the reboot notice is repeated at the end of the summary, so it is not lost in the scroll.
- `update-all` apt step: `NEEDRESTART_MODE=a` - outdated services restart without the interactive needrestart dialog (dbus/lightdm/docker/logind stay deferred to the next reboot); journal capped with `journalctl --vacuum-size=200M`.
- `update-all` pip step: `pip cache purge` after upgrading.

### Changed
- `tools-sync`: **strict SHA256 by default** (`KALI_SETUP_STRICT_SHA` now defaults to `1`): a release without a published checksum is skipped. Manifest `sha_glob` value `none` accepts a tool as unverified (set for linpeas/winpeas, whose releases publish no checksum).
- `update-all` opt step: `git pull` times out after 60 s, so one slow remote cannot stall the run.

### Fixed
- `update-all` apt step: `apt clean` after `autoremove` - `/var/cache/apt/archives` was never emptied and grew to GBs.

## [1.0.0] - 2026-10-21

### Added
- Docs + `setup.sh` output: clarified this is a **per-user** install (wiring in `~/.zshrc`, config in `~/.config/kali-setup`, `/opt/pentest-tools` user-owned) - tied to the account; back up `~/.config/kali-setup/`.
- `update-all --dry-run`: preview the apt full-upgrade (`apt -s full-upgrade`) and the Kali release check without changing anything.
- `update-all` apt step: Kali release notice - flags when a newer `base-files` (release) is available and hints the `kali-linux-*` metapackage for new default tools.
- `update-all`: `--only <steps>` to run a subset (e.g. `apt,npm`), and a per-step **summary** (ok/warn/skip) at the end.
- `tools-sync --dedup`: now also matches declared **release** tools by name (not just git tools).
- `tests/`: bats unit tests for the pure helpers (`normalize_url`, `is_linux_bin`, `trim`), run in CI alongside shellcheck.
- `uninstall.sh`: reverses the setup (unwires `update-all` from `~/.zshrc`, removes symlinks; `--purge` also removes `/opt/pentest-tools` and local config). Backs up `~/.zshrc`; does not undo one-off apt/impacket changes.
- `tools-sync` release: **SHA256 integrity check** before install - verifies the downloaded asset against a checksum published in the release (manifest `sha_glob` or auto-detected `checksums.txt`/`SHA256SUMS`/`<file>.sha256`). Mismatch aborts; no checksum → warning (or skip with `KALI_SETUP_STRICT_SHA=1`).
- `tools-sync --dedup`: finds scattered copies of declared tools across `$HOME`/`/opt` (matched by git remote or name), shows each copy's version vs the canonical one, and asks (numbered menu) to keep / backup (`$KALI_SETUP_BACKUP`, default `~/.local/share/kali-setup/backup`) / trash (`gio trash`) / delete (permanent, confirmed). Never touches `/opt/pentest-tools`; default action is keep.
- `LICENSE` (MIT).
- GitHub Actions CI (`lint`): ShellCheck on `setup.sh` + `bin/tools-sync.sh`, `zsh -n` on `shell/update-all.zsh`.
- Local per-machine lists `~/.config/kali-setup/{npm,pip}.list` for personal packages (scaffolded by `setup.sh`).
- `tools-sync`: stable symlinks `~/.local/bin/<name>` → versioned release binary (`.binary` file for re-linking); `--prune` also removes the orphaned symlink.
- `update-all` recovers apt "kept back" packages via explicit install (manual holds excluded).
- `update-all` apt step: `autoremove --purge` (cleans old kernels/headers) + non-blocking reboot notice.

### Changed
- `update-all`: personal npm/pip packages no longer hardcoded → read from the local lists.
- `update-all` npm step: `--include=optional` + `--allow-scripts=<pkg>` (only on npm ≥11) to avoid leaving broken stubs (e.g. claude-code).
- `update-all` pip step: `--break-system-packages` (PEP 668).
- `update-all`: `command -v` guards on npm/pip/pipx/gem → clean skip when absent.
- Project language switched to English (code, comments, output, docs); Italian README kept as `README.it.md`.

### Fixed
- `setup.sh` sec.1: audit pipe `dpkg|grep|awk` aborted under `set -o pipefail` on no match → `|| true`.
- `setup.sh` sec.4: impacket reinstalled on every run → now idempotent (skip if pipx + `secretsdump.py` symlink).
- `update-all`: npm 11+ blocked postinstall scripts → `claude-code` broke on every update.
- `update-all`: pip `--user` failed silently on externally-managed Kali (PEP 668).

## [0.1.0] - 2026-10-10

### Added
- Repo structure: `setup.sh`, `bin/tools-sync.sh`, `tools/{git,release}.list`, `shell/update-all.zsh`, `assets/banner.svg`, `docs/index.html`, `README.md`.
- Declarative tool manager for `/opt/pentest-tools` (shared + local manifests, git + GitHub releases).
- 9-step `update-all` (self-sync → tools-sync → apt → pipx → gem → npm → pip → /opt → done).
- Multi-host strategy "B" (auto-sync via `git pull` of the repo itself).
