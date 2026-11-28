<div align="center">

<img src="assets/banner.svg" alt="KALI SETUP" width="780">

**`// weaponize a clean Kali in one shot - keep every box in sync`**

[![Bash](https://img.shields.io/badge/shell-bash%20%7C%20zsh-121011?style=for-the-badge&logo=gnubash&logoColor=00ff41)](#)
[![Kali](https://img.shields.io/badge/Kali-rolling-367BF0?style=for-the-badge&logo=kalilinux&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/platform-linux-00ff41?style=for-the-badge&logo=linux&logoColor=black)](#)
[![lint](https://github.com/SysK69/Kali-Setup/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/SysK69/Kali-Setup/actions/workflows/shellcheck.yml)
[![e2e: fresh Kali](https://github.com/SysK69/Kali-Setup/actions/workflows/e2e.yml/badge.svg)](https://github.com/SysK69/Kali-Setup/actions/workflows/e2e.yml)

**🇬🇧 English** · [🇮🇹 Italiano](README.it.md)

🌐 **[Live site](https://sysk69.github.io/Kali-Setup/)**

</div>

---

## `> WHAT IT IS`

**kali-setup** automates the setup and upkeep of a Kali pentest box. Instead of configuring every machine by hand - and remembering what you installed, where, and with which package manager - **you declare it once** in this repo (tool lists + scripts).

Then on any Kali: clone, run one command, and get the **exact same environment** - clean, with every tool up to date. Add or change something and a single `git pull` brings **all your boxes** in line.

No more venv-polluted PATH, impacket installed three different ways, or `/opt` binaries you downloaded months ago and never updated.

```console
root@kali:~# git clone https://github.com/SysK69/Kali-Setup kali-setup
root@kali:~# cd kali-setup && ./setup.sh
root@kali:~# source ~/.zshrc
root@kali:~# update-all        # keep it fresh, forever
```

---

## `> HOW IT WORKS`

| | component | does what | when |
|---|-----------|-----------|------|
| 🧹 | **`setup.sh`** | cleans up + configures a Kali (PATH, duplicates, impacket, tools) | once, on a new box |
| 🔄 | **`update-all`** | updates *everything* (system + tools + the repo itself) in one command | weekly / pre-engagement |
| 📦 | **`tools-sync`** | manages `/opt/pentest-tools` from declarative manifests | inside update-all, or by hand |

**Principles**

- **Declarative** - you describe *what* you want (lists), not the steps to install it
- **Idempotent** - safe to re-run; each step only does what's missing
- **Single source of truth** - one place per thing, no copies that drift apart
- **Multi-host** - the repo is the shared truth; every box aligns via `git pull`
- **Removes only what's declared** - obsolete tools and duplicates listed in the manifests go automatically; anything undeclared is only reported, and `/opt/pentest-tools` cleanup always asks

<details>
<summary><code>setup.sh</code> steps</summary>

```diff
+ [0] PREREQS    installs missing git · curl · python3 · pipx · zsh
+ [1] AUDIT      PATH, pipx, apt pentest tools
+ [2] FIX PATH   removes venvs · ~/.local/bin before /usr/bin
- [3] PURGE      crackmapexec · dirbuster · zenmap · wfuzz
- [4] IMPACKET   cleans real (non-pipx) impacket scripts from ~/.local/bin
+ [5] TOOLS      apt.list + pipx.list · obsolete/duplicate pipx tools out
+ [6] /opt       creates /opt/pentest-tools · git + release tools · scaffolds local lists
+ [7] ARM        wires update-all into ~/.zshrc
+ [8] CHECK      final state: python3, impacket, pipx tools, PATH
```
Every step is guarded and skips what's already fine. Safe to re-run.
</details>

---

## `> update-all()`

One command, updates everything - and updates itself (step 1 is `git pull` of this repo).

| # | target | what |
|---|--------|------|
| `1` | **kali-setup** | `git pull` of the repo → multi-host auto-sync · auto-realign if history was rewritten |
| `2` | **tools-sync** | `/opt/pentest-tools` from the manifests |
| `3` | **apt** | full-upgrade · recovers "kept-back" · `autoremove --purge` old kernels · `apt clean` · journal capped at 200 MB · services restarted without prompts · reboot notice |
| `4` | **pipx** | Python tools from `tools/pipx.list` (impacket dev, dploot, git-dumper): obsolete/duplicates out, missing in, then upgrade |
| `5` | **npm** | global Node.js tools (from local `npm.list`) |
| `6` | **pip --user** | Python libraries (from local `pip.list`) |
| `7` | **/opt** | manual git clones in `/opt/pentest-tools/` |

**Good to know**

- **Source of truth:** the function lives in [`shell/update-all.zsh`](shell/update-all.zsh), sourced from `~/.zshrc`. Edits to it take effect in the **next shell** (or after `source ~/.zshrc`).
- **Password once:** `update-all` asks for sudo right at the start and keeps it alive during the run, so it never stops halfway waiting for a password.
- **Summary:** a per-step result (ok / warn / skip) is printed at the end of every run.
- **Run a subset:** `update-all --only apt,npm` runs just those steps.
- **Preview:** `update-all --dry-run` shows what the system upgrade *would* do, changing nothing.
- **Release check:** the apt step flags a newer Kali release when one is out.
- **PostgreSQL check:** after a glibc upgrade, databases with an outdated collation are listed in the summary with the fix (nothing is changed automatically).
- **Reboot:** when a new kernel or updated libraries need it, the summary ends with `⚠ REBOOT Kali to finish the update`. `update-all` never reboots by itself.
- Full help: `update-all --help`.

**Uninstall** - `./uninstall.sh` unwires `update-all` from `~/.zshrc` and removes the tool symlinks (add `--purge` to also delete `/opt/pentest-tools` and the local config). Your `~/.zshrc` is backed up first. It does **not** undo one-off system changes (apt purges, impacket).

---

## `> TOOL MANAGER` - `/opt/pentest-tools/`

External tools (not in apt) live in `/opt/pentest-tools/`. You list them in a **manifest** - a plain text file, one tool per line - and `tools-sync.sh` installs and updates them, identically on every Kali.

```bash
bin/tools-sync.sh                 # full sync (git + release · shared + local)
bin/tools-sync.sh --git-only      # git repos only
bin/tools-sync.sh --release-only  # GitHub Releases binaries only
bin/tools-sync.sh --import        # suggests found tools (moves nothing)
bin/tools-sync.sh --dedup         # scattered copies → keep/backup/trash/delete (asks)
bin/tools-sync.sh --prune         # removes undeclared tools (opt-in, asks)
```

| manifest | format | update |
|----------|--------|--------|
| `tools/git.list` | `name \| git_url` | `git clone` → then `git pull` |
| `tools/release.list` | `name \| owner/repo \| glob [\| sha_glob]` - `{arch}` in the glob = this CPU | latest GitHub release (only if the tag changes) |

- **Shared** tools go in `tools/*.list` (committed) → propagate to all boxes on `update-all`.
- **Local / per-machine** entries go in `~/.config/kali-setup/local.*.list` → stay off git.
- Linux release binaries get a stable symlink `~/.local/bin/<name>` → run `chisel`, not `chisel_1.12.0_linux_amd64`.
- `--dedup` finds old scattered copies of a tool (by git remote or name), shows each version vs the canonical one, and asks (numbered menu) to **keep / backup / trash / delete** - never touching `/opt/pentest-tools` itself.
- **Integrity:** every release binary is checked against the **SHA256** checksum published in the release (mismatch → not installed). Strict by default: a tool without a published checksum is **skipped**, unless its manifest line ends with `| none` (e.g. linpeas/winpeas) → installed with an `UNVERIFIED` warning. `KALI_SETUP_STRICT_SHA=0` relaxes this for all tools. SHA256 proves the file matches what the release publishes - it is **not** a GPG signature.

---

## `> MULTI-HOST SYNC` - *strategy B*

```
   KALI #1 ──git push──▶ github.com/SysK69/Kali-Setup
                                  │
                   update-all → git pull
          ┌──────────────┬───────┴───────┐
          ▼              ▼                ▼
       KALI #2        KALI #3    ...   KALI #n
```

Edit config/manifests on one box → push → every other Kali receives them on the next `update-all`. Shared config lives in the repo; local exceptions stay in `~/.config/kali-setup/`.

### Make it yours

The manifests in `tools/` are **my** toolset - a working example, not a fixed list. To use your own:

1. **Fork** this repo and clone your fork on each Kali.
2. Edit the shared manifests:

   | file | what | rule |
   |------|------|------|
   | `tools/apt.list` | tools from the Kali repos | **default choice** - Kali packages, tests and upgrades them |
   | `tools/pipx.list` | Python tools via pipx | only if Kali lacks the tool or ships a clearly older one - write why; `-name` marks an obsolete one to remove |
   | `tools/git.list` · `tools/release.list` | `/opt/pentest-tools` (git clones, release binaries) | not packaged anywhere |

3. Commit + push → every box running `update-all` follows your fork.

**One tool, one source:** a pipx or gem copy of a package in `apt.list` is removed (no `gem` step: Kali's Ruby tools come from apt), obsolete pipx tools are removed, and pipx packages declared nowhere are **listed, never deleted** - keep them in `local.pipx.list` or uninstall them. One deliberate exception: Kali's `python3-impacket` stays as a library for other Kali tools, while pipx provides the latest impacket scripts.

---

## `> REQUIREMENTS`

- **Shell: `zsh` only** (Kali default). `setup.sh` writes only to `~/.zshrc`; `update-all.zsh` uses zsh/bash syntax, not POSIX `sh`.
- Also needed: `git`, `curl`, `python3`, `pipx` - `setup.sh` installs any that are missing (minimal Kali, containers, cloud images). Optional `gh` (higher GitHub rate-limit / private repos).
- **Tested on a fresh Kali:** CI installs everything on a clean `kalilinux/kali-rolling` container (`setup.sh` twice + `update-all`) on every push and **weekly**, since Kali is rolling. Same steps on a VM, dual boot or bare metal.
- **Platforms:** amd64 and **arm64** (Raspberry Pi, Kali VMs on Apple Silicon) are tested in CI. Release binaries pick the right CPU via `{arch}` in `release.list`. **WSL** is supported but not CI-tested: `update-all` skips the kernel check and the journal cleanup when systemd is off, and asks to restart WSL (`wsl --shutdown`) instead of rebooting.

> ⚠️ **Per-user install** - this configures *your* user, not the whole system:
> - `update-all` is wired into **your** `~/.zshrc`
> - local manifests + `npm.list` / `pip.list` live in `~/.config/kali-setup/`
> - `/opt/pentest-tools` is owned by the user that ran `setup.sh`
>
> It's tied to your account: **recreate or switch the user and you lose it** - so back up `~/.config/kali-setup/` if the box matters. A shared, system-wide install isn't supported out of the box (it would wire into `/etc/zsh/zshrc` with a group-owned `/opt`).

---

## `> TROUBLESHOOTING`

**`⚠ kali-setup: pull skipped` / `upstream history was rewritten`** - the repo history on GitHub was squashed, so the local clone has no commit in common with it.
- `update-all` fixes this by itself: if the clone has no local changes, it realigns to GitHub and keeps the old history in a `backup/pre-rewrite-*` tag.
- If it can't realign (local changes, or a clone whose `update-all` lacks this check): realign by hand (save your local changes first):
  ```zsh
  git -C "$KALI_SETUP_REPO" fetch && git -C "$KALI_SETUP_REPO" reset --hard origin/main
  ```
  `~/.config/kali-setup/` and `/opt/pentest-tools` live outside the repo and are not touched.

**`Permission denied` on `/opt/pentest-tools`** - it belongs to the user that ran `setup.sh`. Running as another user, or a tool written there with `sudo`: take it back with
```zsh
sudo chown -R "$USER": /opt/pentest-tools
```

**Command not found right after `setup.sh`** - the current shell still has the old PATH. Open a new shell or `source ~/.zshrc`; then check `echo $PATH | tr ':' '\n' | grep .local/bin`.

**BloodHound CE** (installed from `tools/apt.list`): `sudo bloodhound-start`, wait a few minutes, then open http://localhost:8080 - login `admin` / `admin` and set a new password on first login. The Neo4j/PostgreSQL setup is automatic (random Neo4j password in `/etc/bhapi/bhapi.json`); upgrades keep config and data. `sudo bloodhound-stop` when done. `setup.sh` / `update-all` print this reminder at the end of the run that installs it.

**BloodHound CE asks `Neo4j user [neo4j]:`** - Neo4j data and `/etc/bhapi/bhapi.json` left over from an older BloodHound install hold a different password (`apt remove` keeps both). Clean restart - **deletes all BloodHound/Neo4j data**:
```zsh
sudo bloodhound-stop; sudo neo4j stop
sudo rm -rf /etc/neo4j/data/databases /etc/neo4j/data/transactions
sudo -u postgres dropdb --if-exists bloodhound
sudo apt purge -y bloodhound
update-all          # reinstalls it from tools/apt.list
sudo bloodhound-start
```

**PostgreSQL: `collation version mismatch` / `template database "template1" has a collation version mismatch`** - glibc was upgraded and PostgreSQL refuses to create databases until its indexes are rebuilt (BloodHound CE, Metasploit). `update-all` detects it and prints this fix, which deletes nothing:
```zsh
for db in $(sudo -u postgres psql -Atc "SELECT datname FROM pg_database WHERE datallowconn"); do
  sudo -u postgres psql -d "$db" -c "REINDEX DATABASE \"$db\"" -c "ALTER DATABASE \"$db\" REFRESH COLLATION VERSION"
done
```

**A declared tool is missing (`secretsdump.py`, `nxc`…)** - run `update-all --only apt,pipx`: it installs whatever `tools/apt.list` / `tools/pipx.list` declare. Then open a new shell; `~/.local/bin` must be in PATH (see above).

---

## `> TREE`

```
kali-setup/
├── setup.sh              # orchestrator: audit → fix → tools → arm
├── uninstall.sh          # unwire update-all + remove symlinks (--purge to remove tools too)
├── bin/tools-sync.sh     # /opt/pentest-tools manager (git + release, dedup, prune, import)
├── bin/pkg-sync.sh       # apt + pipx tools from the manifests (dedup, obsolete, undeclared)
├── tools/{apt,pipx,git,release}.list   # SHARED manifests
├── shell/update-all.zsh  # update-all() · single source of truth
├── tests/tools-sync.bats # bats unit tests (pure helpers)
├── tests/e2e.sh          # end-to-end test on a fresh Kali container
├── docs/index.html       # hacker landing page (GitHub Pages, optional)
├── .github/workflows/shellcheck.yml   # CI lint + bats
├── .github/workflows/e2e.yml          # CI fresh-Kali install (push + weekly)
├── README.md · README.it.md · CHANGELOG.md · CONTRIBUTING.md · LICENSE
└── assets/banner.svg
```

Local, per-machine (outside the repo): `~/.config/kali-setup/{local.pipx.list,local.git.list,local.release.list,npm.list,pip.list}`

---

## `> CONTRIBUTING` · `> LICENSE`

See [CONTRIBUTING.md](CONTRIBUTING.md) - CI runs `shellcheck` + `zsh -n` on every push/PR.
Licensed under [MIT](LICENSE) © SysK69.

---

<div align="center">

`[ crafted for the terminal · no GUI required ]`

<sub>Built with the help of Claude (Anthropic).</sub>

</div>
