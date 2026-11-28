# Kali release notice. Kali is rolling, so a quarterly "release" is just a newer
# snapshot that full-upgrade tracks. Reliable local signal: the base-files package
# carries the release version - compare installed vs the repo candidate (needs a
# prior `apt update`). No network, no fragile scraping. Never fails the run.
_ua_kali_release() {
  local cur inst cand
  cur="$(grep -oE 'VERSION="[^"]+"' /etc/os-release 2>/dev/null | head -1 | cut -d'"' -f2)"
  inst="$(dpkg-query -W -f='${Version}' base-files 2>/dev/null)"
  cand="$(apt-cache policy base-files 2>/dev/null | awk '/Candidate:/{print $2}')"
  if [[ -n "$inst" && -n "$cand" ]] && dpkg --compare-versions "$cand" gt "$inst" 2>/dev/null; then
    echo "  ⚠ newer Kali release available (base-files $inst → $cand) - full-upgrade applies it"
    echo "    note: new default tools of a release need their metapackage, e.g."
    echo "          sudo apt install kali-linux-default   (or kali-linux-headless)"
  else
    echo "  ✓ Kali ${cur:-rolling} up to date"
  fi
}

# PostgreSQL databases whose collation version no longer matches the system's: after a
# glibc upgrade (rolling Kali) PostgreSQL refuses to create databases from template1
# (BloodHound CE, Metasploit setup fail). Only checks a RUNNING server; changes nothing.
_ua_pg_stale_collation() {
  command -v psql >/dev/null 2>&1 || return 0
  sudo -n -u postgres psql -Atqc "SELECT 1" >/dev/null 2>&1 || return 0   # not running
  sudo -n -u postgres psql -Atqc "SELECT datname FROM pg_database WHERE datallowconn
    AND datcollversion IS DISTINCT FROM pg_database_collation_actual_version(oid)" 2>/dev/null | tr '\n' ' '
}

# Kali under WSL (Windows): the kernel comes from Windows, not from /boot, and a
# "reboot" means restarting the WSL VM.
_ua_is_wsl() { [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null }

# Update the whole Kali system - usage: update-all [--help] [--only <steps>] [--dry-run]
update-all() {
  if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    echo "update-all - update every tool installed on Kali"
    echo ""
    echo "Steps (name → what it updates):"
    echo "  self   → git pull of the config repo itself (\$KALI_SETUP_REPO)"
    echo "  tools  → /opt/pentest-tools from manifests (tools-sync: git + release)"
    echo "  apt    → system packages + full-upgrade, tools from tools/apt.list, cleanup, reboot notice"
    echo "  pipx   → Python tools from tools/pipx.list + local.pipx.list (sync, then upgrade)"
    echo "  npm    → global Node.js tools (from ~/.config/kali-setup/npm.list)"
    echo "  pip    → personal Python libraries (from ~/.config/kali-setup/pip.list)"
    echo "  opt    → git pull of manual clones in /opt/pentest-tools/ (not in the manifests)"
    echo ""
    echo "Usage:"
    echo "  update-all                 run all steps, then print a summary"
    echo "  update-all --only apt      run only the apt step"
    echo "  update-all --only npm,pip  run only npm and pip (comma or space separated)"
    echo "  update-all --dry-run       preview the apt full-upgrade, change nothing"
    echo ""
    echo "Note: changes to update-all itself apply from the NEXT shell (or 'source ~/.zshrc'),"
    echo "      since the function is already loaded in memory."
    echo "Suggested frequency: weekly, or before every engagement/challenge"
    return 0
  fi

  # arg parse: --dry-run (preview) | --only <steps> (subset)
  local only="" dryrun=0
  if [[ "$1" == "--dry-run" || "$1" == "-n" ]]; then
    dryrun=1
  elif [[ "$1" == "--only" ]]; then
    if [[ -z "${2:-}" ]]; then echo "update-all: --only needs step names (see --help)"; return 1; fi
    only=" ${2//,/ } "                 # pad with spaces for word matching
    local _w
    for _w in ${=2//,/ }; do
      [[ " self tools apt pipx npm pip opt " == *" $_w "* ]] || echo "update-all: unknown step '$_w' (ignored)"
    done
  elif [[ -n "${1:-}" ]]; then
    echo "update-all: unknown option '$1' (see --help)"; return 1
  fi

  # sudo up front: the password is asked now, while you are at the keyboard, not halfway
  # through the run. A background loop keeps the sudo timestamp fresh until update-all
  # returns (also on Ctrl+C: the flag file goes with the function's EXIT trap).
  if ! sudo -n true 2>/dev/null; then
    echo "[sudo] update-all needs your password once, now (apt, /opt, cleanup) - then it runs unattended"
    sudo -v || { echo "update-all: sudo is required"; return 1; }
  fi
  local _sudo_flag; _sudo_flag="$(mktemp)"
  # path expanded NOW: a function's EXIT trap runs after its locals are gone
  trap "rm -f ${(q)_sudo_flag}" EXIT
  # capped at 2h (240 × 30s) in case the trap never fires
  ( for _i in {1..240}; do [[ -e "$_sudo_flag" ]] || break; sudo -n true 2>/dev/null; sleep 30; done ) &!

  # --dry-run: preview the apt full-upgrade only, apply nothing, then stop.
  if (( dryrun )); then
    echo "[dry-run] preview only - nothing will be changed"
    sudo apt update
    echo ""
    echo "== apt full-upgrade would do: =="
    sudo apt -s full-upgrade
    echo ""
    _ua_kali_release
    echo "[dry-run] done. No packages were installed, upgraded or removed."
    return 0
  fi

  # per-step status, printed as a summary at the end
  local -A _st
  local _reboot=""                                      # set by the apt step, shown in the summary
  local _pgdbs=""                                       # PostgreSQL dbs with a stale collation
  local _notes; _notes="$(mktemp)"                       # first-run hints of tools installed now
  local _order=(self tools apt pipx npm pip opt)
  _want(){ [[ -z "$only" || "$only" == *" $1 "* ]] }   # dynamic scope: sees $only
  _mark(){ _st[$1]="$2" }

  # ── self ──────────────────────────────────────────────────────────────────
  if _want self; then
    echo "[self] kali-setup repo (self-sync)..."
    if [[ -n "${KALI_SETUP_REPO:-}" && -d "$KALI_SETUP_REPO/.git" ]]; then
      local _up0; _up0="$(git -C "$KALI_SETUP_REPO" rev-parse -q --verify @{u} 2>/dev/null)"
      if GIT_TERMINAL_PROMPT=0 git -C "$KALI_SETUP_REPO" -c advice.diverging=false pull --ff-only; then
        echo "  ✓ kali-setup (update-all changes take effect from the next shell)"; _mark self ok
      elif ! git -C "$KALI_SETUP_REPO" merge-base HEAD @{u} &>/dev/null \
           && [[ "$(git -C "$KALI_SETUP_REPO" rev-parse -q --verify @{u} 2>/dev/null)" == "$_up0" ]]; then
        # No common ancestor but upstream did not move in this fetch: the LOCAL history was
        # rewritten and not pushed yet (e.g. amend on the authoring box) - leave it alone.
        echo "  ⚠ local history differs from upstream (unpushed rewrite?) - left untouched"
        _mark self warn
      elif ! git -C "$KALI_SETUP_REPO" merge-base HEAD @{u} &>/dev/null; then
        # No common ancestor and upstream moved: upstream history was rewritten (squashed to
        # clean the commits). Realign, keeping the old local history in a backup tag.
        echo "  ⚠ upstream history was rewritten (commits squashed to clean the history)"
        if [[ -z "$(git -C "$KALI_SETUP_REPO" status --porcelain)" ]]; then
          local _bk="backup/pre-rewrite-$(date +%Y%m%d-%H%M%S)"
          git -C "$KALI_SETUP_REPO" tag "$_bk" HEAD \
            && git -C "$KALI_SETUP_REPO" reset -q --hard @{u} \
            && { echo "  ✓ realigned to upstream - old history kept in tag $_bk"; _mark self ok; } \
            || { echo "  ⚠ realign failed"; _mark self warn; }
        else
          echo "  ⚠ local uncommitted changes - realign by hand after saving them:"
          echo "      git -C \"\$KALI_SETUP_REPO\" reset --hard @{u}"
          _mark self warn
        fi
      else
        echo "  ⚠ kali-setup: pull skipped"; _mark self warn
      fi
    else
      echo "  ⚠ \$KALI_SETUP_REPO not set or not a git repo - skip"; _mark self skip
    fi
  fi

  # ── tools ─────────────────────────────────────────────────────────────────
  if _want tools; then
    echo "[tools] tools-sync (/opt/pentest-tools from manifests)..."
    if [[ -n "${KALI_SETUP_REPO:-}" && -x "$KALI_SETUP_REPO/bin/tools-sync.sh" ]]; then
      if bash "$KALI_SETUP_REPO/bin/tools-sync.sh"; then _mark tools ok; else echo "  ⚠ tools-sync: errors (see above)"; _mark tools warn; fi
    else
      echo "  ⚠ tools-sync.sh not found in \$KALI_SETUP_REPO/bin - skip"; _mark tools skip
    fi
  fi

  # ── apt ───────────────────────────────────────────────────────────────────
  if _want apt; then
    echo "[apt] system packages..."
    _mark apt ok
    # NEEDRESTART_MODE=a: restart outdated services without the interactive dialog that
    # blocks the run. Critical ones (dbus, lightdm, docker, logind) stay deferred to the
    # next reboot via $nrconf{override_rc} in /etc/needrestart/needrestart.conf.
    local -a _apt=(sudo NEEDRESTART_MODE=a apt)
    sudo apt update
    $_apt full-upgrade -y
    # tools declared in tools/apt.list that are missing (new box, or newly added to the list)
    if [[ -x "${KALI_SETUP_REPO:-}/bin/pkg-sync.sh" ]]; then
      KALI_SETUP_NOTES="$_notes" bash "$KALI_SETUP_REPO/bin/pkg-sync.sh" --apt || _mark apt warn
    fi
    # full-upgrade (apt 3.0 solver, conservative) keeps back packages whose upgrade
    # requires installing NEW packages or removing others. Recover them with an explicit
    # install, excluding manual holds (apt-mark hold) which must be respected.
    local _kept _held _toup
    _kept="$(apt list --upgradable 2>/dev/null | awk -F/ 'NR>1 && $1!="" {print $1}' | sort -u)"
    _held="$(apt-mark showhold 2>/dev/null | sort -u)"
    _toup="$(comm -23 <(echo "$_kept") <(echo "$_held"))"
    if [[ -n "$_toup" ]]; then
      echo "  kept-back → explicit install: ${_toup//$'\n'/ }"
      $_apt install -y ${=_toup} || { echo "  ⚠ some kept-back packages unresolved (conflicts)"; _mark apt warn; }
    fi
    # --purge also removes config files of orphaned packages (old kernels/headers
    # included). apt always protects the running kernel: no risk to the running one.
    $_apt autoremove --purge -y
    # Drop downloaded .deb files from /var/cache/apt/archives (grows by GBs over time).
    sudo apt clean
    # Cap the systemd journal (otherwise it can grow to GBs on a long-lived box).
    # Only when systemd runs: not on WSL without systemd, nor in containers.
    [[ -d /run/systemd/system ]] && sudo journalctl --vacuum-size=200M -q
    # Reboot notice: if the newest installed kernel != the running one. Never reboots.
    # Skipped on WSL: the running kernel is Windows' and never matches /boot.
    local _run_k _new_k=""
    _run_k="$(uname -r)"
    _ua_is_wsl || _new_k="$(ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's#.*/vmlinuz-##' | sort -V | tail -1)"
    if [[ -n "$_new_k" && "$_run_k" != "$_new_k" ]]; then
      _reboot="new kernel $_new_k (running $_run_k)"
      echo "  ⚠ kernel: running $_run_k, installed $_new_k → REBOOT recommended"
    elif [[ -f /run/reboot-required ]]; then
      _reboot="updated system libraries/services (/run/reboot-required)"
      echo "  ⚠ reboot required (/run/reboot-required)"
    fi
    _pgdbs="$(_ua_pg_stale_collation)"
    [[ -n "$_pgdbs" ]] && echo "  ⚠ PostgreSQL collation outdated (glibc upgrade) in: $_pgdbs- fix shown in the summary"
    _ua_kali_release
  fi

  # ── pipx ──────────────────────────────────────────────────────────────────
  if _want pipx; then
    echo "[pipx]..."
    if ! command -v pipx >/dev/null 2>&1; then
      echo "  ⚠ pipx not installed - skip"; _mark pipx skip
    else
      # manifests first (obsolete/duplicates out, missing in), then upgrade everything
      _mark pipx ok
      if [[ -x "${KALI_SETUP_REPO:-}/bin/pkg-sync.sh" ]]; then
        KALI_SETUP_NOTES="$_notes" bash "$KALI_SETUP_REPO/bin/pkg-sync.sh" --pipx || _mark pipx warn
      fi
      pipx upgrade-all || _mark pipx warn
    fi
  fi

  # PERSONAL per-machine lists (scaffolded by setup.sh). Outside the shared repo.
  local _ks_cfg="$HOME/.config/kali-setup"

  # ── npm ───────────────────────────────────────────────────────────────────
  if _want npm; then
    echo "[npm] globals (from $_ks_cfg/npm.list)..."
    if ! command -v npm >/dev/null 2>&1; then
      echo "  ⚠ npm not installed - skip"; _mark npm skip
    elif [[ ! -f "$_ks_cfg/npm.list" ]]; then
      echo "  ⚠ npm.list missing - skip (create $_ks_cfg/npm.list)"; _mark npm skip
    else
      # npm 11+ BLOCKS postinstall scripts by default (allow-scripts) → packages with a
      # native binary (e.g. @anthropic-ai/claude-code) stay broken stubs. Those packages
      # need: --include=optional (native binary from optionalDependencies) and
      # --allow-scripts=<pkg> (allows ONLY that package's script, not blanket).
      local _npm_major; _npm_major="$(npm --version 2>/dev/null | cut -d. -f1)"
      grep -vE '^\s*(#|$)' "$_ks_cfg/npm.list" | while read -r pkg; do
        [[ -n "$pkg" ]] || continue
        local -a _flags=(-g --include=optional)
        [[ "${_npm_major:-0}" -ge 11 ]] 2>/dev/null && _flags+=(--allow-scripts="$pkg")
        if npm install "${_flags[@]}" "$pkg" >/dev/null 2>&1; then echo "  ✓ $pkg"; else echo "  ⚠ $pkg: install failed"; fi
      done
      _mark npm ok
    fi
  fi

  # ── pip ───────────────────────────────────────────────────────────────────
  if _want pip; then
    echo "[pip] --user (from $_ks_cfg/pip.list)..."
    if ! command -v pip >/dev/null 2>&1; then
      echo "  ⚠ pip not installed - skip"; _mark pip skip
    elif [[ ! -f "$_ks_cfg/pip.list" ]]; then
      echo "  ⚠ pip.list missing - skip (create $_ks_cfg/pip.list)"; _mark pip skip
    else
      # Kali/Debian PEP 668: externally-managed env → pip --user needs --break-system-packages
      local -a _pipf=(install --upgrade --user --break-system-packages)
      grep -vE '^\s*(#|$)' "$_ks_cfg/pip.list" | while read -r pkg; do
        [[ -n "$pkg" ]] || continue
        pip "${_pipf[@]}" "$pkg" >/dev/null 2>&1 && echo "  ✓ $pkg" || echo "  ⚠ $pkg: skip"
      done
      pip cache purge >/dev/null 2>&1
      _mark pip ok
    fi
  fi

  # ── opt ───────────────────────────────────────────────────────────────────
  if _want opt; then
    echo "[opt] manual git clones in /opt/pentest-tools/ (not in the manifests)..."
    _mark opt ok
    for repo in /opt/pentest-tools/*/; do
      [[ -d "$repo/.git" ]] || continue
      name=$(basename "$repo")
      # timeout: a slow/unreachable remote must not stall the whole run
      GIT_TERMINAL_PROMPT=0 timeout 60 git -C "$repo" pull && echo "  ✓ $name" || echo "  ⚠ $name: skip (error or timeout)"
    done
  fi

  # ── summary ─────────────────────────────────────────────────────────────────
  echo ""
  echo "=== summary ==="
  local s sym
  for s in $_order; do
    [[ -n "${_st[$s]}" ]] || continue
    case "${_st[$s]}" in
      ok)   sym="✓" ;;
      warn) sym="⚠" ;;
      *)    sym="-" ;;
    esac
    printf "  %s %-6s %s\n" "$sym" "$s" "${_st[$s]}"
  done
  if [[ -s "$_notes" ]]; then
    echo ""
    echo "  ➜ just installed - first run:"
    sed 's/^/    · /' "$_notes"
  fi
  rm -f "$_notes"
  if [[ -n "$_pgdbs" ]]; then
    echo ""
    echo "  ⚠ PostgreSQL collation outdated after a glibc upgrade in: ${_pgdbs% }"
    echo "    new databases fail until fixed (BloodHound CE, Metasploit). Fix (rebuilds indexes, deletes nothing):"
    echo '    for db in $(sudo -u postgres psql -Atc "SELECT datname FROM pg_database WHERE datallowconn"); do sudo -u postgres psql -d "$db" -c "REINDEX DATABASE \"$db\"" -c "ALTER DATABASE \"$db\" REFRESH COLLATION VERSION"; done'
  fi
  if [[ -n "$_reboot" ]]; then
    echo ""
    if _ua_is_wsl; then
      echo "  ⚠ RESTART WSL to finish the update ($_reboot): run 'wsl --shutdown' in Windows, then reopen Kali"
    else
      echo "  ⚠ REBOOT Kali to finish the update: $_reboot"
    fi
  fi
  return 0
}
