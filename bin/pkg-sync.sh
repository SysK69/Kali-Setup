#!/usr/bin/env bash
# pkg-sync.sh - keeps apt and pipx tools in line with declarative manifests.
#
# SHARED manifests (versioned in the repo):    tools/apt.list   tools/pipx.list
# LOCAL manifest (per-machine, not in git):    ~/.config/kali-setup/local.pipx.list
#
# Usage:
#   pkg-sync.sh            apt + pipx
#   pkg-sync.sh --apt      install missing apt.list packages, remove gem copies of them
#   pkg-sync.sh --pipx     pipx: remove obsolete/duplicate, install missing, report undeclared
#   pkg-sync.sh --help

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LOCAL_DIR="${KALI_SETUP_LOCAL:-$HOME/.config/kali-setup}"

SHARED_APT="$REPO_DIR/tools/apt.list"
SHARED_PIPX="$REPO_DIR/tools/pipx.list"
LOCAL_PIPX="$LOCAL_DIR/local.pipx.list"
# first-run hints of freshly installed tools are appended here (setup.sh / update-all
# show them at the end of the run); unset → printed inline
NOTES_FILE="${KALI_SETUP_NOTES:-}"

GRN='\033[0;32m'; YLW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info(){ echo -e "${GRN}[+]${NC} $*"; }
warn(){ echo -e "${YLW}[!]${NC} $*"; }
err(){  echo -e "${RED}[x]${NC} $*"; }

# ─── util ──────────────────────────────────────────────────────────────────
trim(){ local s="$*"; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }

# Reads a manifest, emits cleaned lines (skips empty/#).
read_manifest(){
  local f="$1"
  [[ -f "$f" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="$(trim "$line")"
    [[ -z "$line" || "$line" == \#* ]] && continue
    printf '%s\n' "$line"
  done < "$f"
}

apt_installed(){ dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"; }

# pipx manifest line → "name<TAB>spec" (spec defaults to name); obsolete "-name" lines skipped
pipx_entry(){
  local line="$1" name spec
  [[ "$line" == -* ]] && return 1
  name="$(trim "${line%%|*}")"
  spec="$name"; [[ "$line" == *"|"* ]] && spec="$(trim "${line#*|}")"
  printf '%s\t%s\n' "$name" "$spec"
}

note(){ if [[ -n "$NOTES_FILE" ]]; then printf '%s\n' "$*" >> "$NOTES_FILE"; else info "  → $*"; fi; }

# apt.list line "package [| first-run hint]" → package names only
apt_names(){ local line; while IFS= read -r line; do trim "${line%%|*}"; echo; done < <(read_manifest "$SHARED_APT"); }

# ─── APT ─────────────────────────────────────────────────────────────────────
sync_apt(){
  info "apt tools (tools/apt.list)"
  local -a missing=()
  local -A hint=()
  local line pkg
  while IFS= read -r line; do
    pkg="$(trim "${line%%|*}")"
    [[ "$line" == *"|"* ]] && hint[$pkg]="$(trim "${line#*|}")"
    apt_installed "$pkg" || missing+=("$pkg")
  done < <(read_manifest "$SHARED_APT")
  if [[ ${#missing[@]} -eq 0 ]]; then info "  all declared apt tools present"; return 0; fi
  info "  installing: ${missing[*]}"
  sudo DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install -y -qq "${missing[@]}" \
    || { err "  apt install failed: ${missing[*]}"; return 1; }
  # only on a fresh install: upgrades keep the tool's config and data
  for pkg in "${missing[@]}"; do
    [[ -n "${hint[$pkg]:-}" ]] && note "$pkg: ${hint[$pkg]}"
  done
  return 0
}

# ─── GEM DUPLICATES ──────────────────────────────────────────────────────────
# A tool in apt.list that is ALSO a gem in /var/lib/gems (gem install / gem update) wins
# in PATH via /usr/local/bin and shadows the Kali package: remove that gem copy.
# Debian's own gems live in /usr/share/rubygems-integration and are never touched;
# other gems are left alone (other software may need them).
dedup_gems(){
  local name spec dir rc=0
  while IFS= read -r name; do
    apt_installed "$name" || continue
    for spec in /var/lib/gems/*/specifications/"$name"-[0-9]*.gemspec; do
      [[ -f "$spec" ]] || continue
      dir="$(dirname "$(dirname "$spec")")"
      # -n: executables of /var/lib/gems gems are in /usr/local/bin (Debian's rubygems)
      if sudo gem uninstall -a -x -I --install-dir "$dir" -n /usr/local/bin "$name" >/dev/null 2>&1; then
        info "  - $name removed from gems (duplicate of apt package)"
      else
        err "  $name: gem uninstall failed"; rc=1
      fi
      break
    done
  done < <(apt_names)
  return $rc
}

# ─── PIPX ────────────────────────────────────────────────────────────────────
sync_pipx(){
  info "pipx tools (tools/pipx.list + local.pipx.list)"
  command -v pipx >/dev/null || { err "  pipx missing"; return 1; }
  local rc=0 line name spec
  local -A declared=() handled=() removed=()
  local -a installed=()
  mapfile -t installed < <(pipx list --short 2>/dev/null | awk '{print $1}')
  # "removed" tracks uninstalls done in this run (the list above is a snapshot)
  is_installed(){
    local p; [[ -n "${removed[$1]:-}" ]] && return 1
    for p in "${installed[@]}"; do [[ "$p" == "$1" ]] && return 0; done; return 1
  }

  # 1. obsolete (-name): uninstall
  while IFS= read -r line; do
    [[ "$line" == -* ]] || continue
    name="$(trim "${line#-}")"; handled[$name]=1
    if is_installed "$name"; then
      pipx uninstall "$name" >/dev/null && { removed[$name]=1; info "  - $name removed (obsolete)"; } || { err "  $name: uninstall failed"; rc=1; }
    fi
  done < <(read_manifest "$SHARED_PIPX"; read_manifest "$LOCAL_PIPX")

  # 2. duplicates of an installed apt.list package: the pipx copy goes
  #    (same name can be different software: pipx "bloodhound" = legacy collector,
  #    apt "bloodhound" = BloodHound CE - already gone as obsolete, see step 1)
  while IFS= read -r name; do
    handled[$name]=1
    if is_installed "$name" && apt_installed "$name"; then
      pipx uninstall "$name" >/dev/null && { removed[$name]=1; info "  - $name removed from pipx (duplicate of apt package)"; } || { err "  $name: uninstall failed"; rc=1; }
    fi
  done < <(apt_names)

  # 3. declared: install the missing ones
  while IFS= read -r line; do
    IFS=$'\t' read -r name spec < <(pipx_entry "$line") || continue
    declared[$name]=1
    if is_installed "$name"; then
      info "  = $name"
    else
      pipx install "$spec" >/dev/null 2>&1 && info "  + $name installed" || { err "  $name: install failed ($spec)"; rc=1; }
    fi
  done < <(read_manifest "$SHARED_PIPX"; read_manifest "$LOCAL_PIPX")

  # 4. undeclared: report only, never remove (could be something you use)
  local -a extra=()
  for name in "${installed[@]}"; do
    [[ -n "${declared[$name]:-}" || -n "${handled[$name]:-}" ]] || extra+=("$name")
  done
  if [[ ${#extra[@]} -gt 0 ]]; then
    warn "  undeclared pipx packages: ${extra[*]}"
    warn "    keep → add to $LOCAL_PIPX · drop → pipx uninstall <name>"
  fi
  return $rc
}

usage(){ awk 'NR>1{ if($0 ~ /^#/){sub(/^# ?/,"");print} else exit }' "$0"; }

# ─── MAIN ────────────────────────────────────────────────────────────────────
main(){
  case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    --apt)     local rc=0; sync_apt || rc=1; dedup_gems || rc=1; exit $rc ;;
    --pipx)    sync_pipx; exit $? ;;
    "")        local rc=0; sync_apt || rc=1; dedup_gems || rc=1; sync_pipx || rc=1; exit $rc ;;
    *) err "unknown option: $1"; usage; exit 1 ;;
  esac
}

# run only when executed directly, not when sourced (e.g. by the test suite)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
