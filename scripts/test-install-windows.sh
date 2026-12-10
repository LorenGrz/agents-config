#!/usr/bin/env bash
# test-install-windows.sh - the Windows preflight of install.sh (ADR 0080) also checks node: a node under
# WindowsApps is a Store alias and counts as missing, with its winget line; off Windows nothing is said (ADR 0081).
# bash fixes $OSTYPE at startup and cannot fake it, so each OS checks its own branch. HOME is a temp dir and the
# run is --dry-run: nothing real is touched.
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }
mkdir -p "$W/WindowsApps" "$W/home"
printf '#!/usr/bin/env bash\nexit 49\n' >"$W/WindowsApps/node"  # el atajo de la Store
chmod +x "$W/WindowsApps/node"
run() { env -u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL HOME="$W/home" PATH="$1" \
  bash "$HUB/install.sh" --profile _template --dry-run 2>&1; }

case "${OSTYPE:-}" in
  msys* | cygwin*)
    out="$(run "$W/WindowsApps:$PATH")"
    check "windows: a Store alias counts as missing, with its winget line" \
      'grep -q "Windows: node not found; plugin hooks need it (winget install --exact --id OpenJS.NodeJS.LTS)" <<<"$out"'
    real="$(dirname "$(command -v node 2>/dev/null || echo "/c/Program Files/nodejs/node")")"
    if [ -x "$real/node" ] || [ -x "$real/node.exe" ]; then
      out="$(run "$real:$PATH")"
      check "windows: a real node is ok" 'grep -q "^ok:      node (" <<<"$out"'
    fi
    ;;
  *)
    out="$(run "$W/WindowsApps:$PATH")"
    check "off windows: no node warning" '! grep -q "node not found" <<<"$out" && ! grep -q "^ok:      node (" <<<"$out"'
    ;;
esac

echo; echo "passed $pass, failed $failn"
[ "$failn" -eq 0 ]
