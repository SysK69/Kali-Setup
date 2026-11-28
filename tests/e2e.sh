#!/usr/bin/env bash
# tests/e2e.sh - end-to-end test on a FRESH Kali (kalilinux/kali-rolling container).
# Starts from the README requirements only, creates a regular sudo user like a real Kali
# install, runs setup.sh, then update-all, and checks the result.
#   usage (as root, inside the container):  bash tests/e2e.sh [path/to/repo]
# Runs in CI (.github/workflows) and locally:
#   docker run --rm -v "$PWD:/src:ro" -e GITHUB_TOKEN kalilinux/kali-rolling bash /src/tests/e2e.sh /src

set -euo pipefail

SRC="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
U=kali
H="/home/$U"
fails=0

step() { echo -e "\n=== $* ==="; }
ok()   { echo "  PASS  $*"; }
ko()   { echo "  FAIL  $*"; fails=$((fails + 1)); }
as_user() { sudo -u "$U" -H --preserve-env=GITHUB_TOKEN "$@"; }

[[ $EUID -eq 0 ]] || { echo "run as root inside a disposable Kali container"; exit 2; }

step "requirements (README: git, curl, python3, zsh) + sudo"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq sudo zsh git curl ca-certificates python3 >/dev/null
useradd -m -s /usr/bin/zsh "$U"
echo "$U ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-e2e

# The repo must be a clone with an upstream, like on a real box (the self step pulls).
# A local bare "remote" gets the current commit as main (works with CI's detached HEAD);
# the working tree is then copied over it, so uncommitted changes are tested too.
git config --global --add safe.directory '*'
git init -q --bare /srv/remote.git
git -C "$SRC" push -q /srv/remote.git HEAD:refs/heads/main
chown -R "$U:$U" /srv/remote.git
as_user git clone -q -b main /srv/remote.git "$H/kali-setup"
tar -C "$SRC" --exclude=.git -cf - . | tar -C "$H/kali-setup" -xf -
chown -R "$U:$U" "$H/kali-setup"

step "setup.sh"
if as_user bash -c "cd ~/kali-setup && USER=$U ./setup.sh" > /tmp/setup.log 2>&1; then
  ok "setup.sh exit 0"
else
  ko "setup.sh failed - last lines:"; tail -25 /tmp/setup.log
fi

grep -q 'KALI_SETUP_REPO=' "$H/.zshrc" && ok "update-all wired in ~/.zshrc" || ko "update-all not wired in ~/.zshrc"
as_user zsh -ic 'command -v secretsdump.py' >/dev/null 2>&1 && ok "impacket (secretsdump.py) on PATH" || ko "secretsdump.py not on PATH"
[[ -d /opt/pentest-tools && "$(stat -c %U /opt/pentest-tools)" == "$U" ]] && ok "/opt/pentest-tools owned by $U" || ko "/opt/pentest-tools missing or not owned by $U"
as_user zsh -ic 'chisel --version' >/dev/null 2>&1 && ok "chisel runs from ~/.local/bin" || ko "chisel does not run"

step "setup.sh again (idempotent)"
as_user bash -c "cd ~/kali-setup && USER=$U ./setup.sh" > /tmp/setup2.log 2>&1 && ok "second run exit 0" || { ko "second run failed"; tail -25 /tmp/setup2.log; }
[[ "$(grep -c 'KALI_SETUP_REPO=' "$H/.zshrc")" -eq 1 ]] && ok "no duplicate wiring in ~/.zshrc" || ko "duplicate wiring in ~/.zshrc"

step "update-all"
as_user zsh -ic 'update-all' > /tmp/update.log 2>&1 || true
sed -n '/=== summary ===/,$p' /tmp/update.log
if grep -q '=== summary ===' /tmp/update.log; then
  bad="$(sed -n '/=== summary ===/,$p' /tmp/update.log | grep -E '^  ⚠ ' || true)"
  [[ -z "$bad" ]] && ok "update-all: no step in warn" || { ko "update-all: steps in warn"; tail -40 /tmp/update.log; }
else
  ko "update-all: no summary - last lines:"; tail -40 /tmp/update.log
fi

# full logs, folded in the GitHub Actions UI
for f in /tmp/setup.log /tmp/update.log; do
  echo "::group::$(basename "$f")"; cat "$f"; echo "::endgroup::"
done

step "result"
if (( fails )); then echo "$fails check(s) FAILED"; exit 1; fi
echo "all checks passed"
