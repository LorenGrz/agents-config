#!/usr/bin/env bash
# test-install-windows.sh - install.sh warns on Windows (Git Bash) which hook tools are missing, with the winget
# line, counts a Store alias under WindowsApps as missing, and says nothing on Linux (ADR 0080). Fakes `uname`
# and the tools on PATH; HOME is a temp dir and the run is --dry-run: nothing real is touched.
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }
mkdir -p "$W/bin" "$W/WindowsApps" "$W/home"
printf '#!/usr/bin/env bash\necho "$FAKE_UNAME"\n' >"$W/bin/uname"
printf '#!/usr/bin/env bash\nexit 49\n' >"$W/WindowsApps/node"  # el atajo de la Store
chmod +x "$W/bin/uname" "$W/WindowsApps/node"
# Without real node on PATH: only the fake dirs plus the ones that hold bash, jq and the GNU tools install.sh needs.
base_path=""
for t in bash jq git sed awk xargs tar; do d="$(dirname "$(command -v "$t")")"; [[ ":$base_path:" == *":$d:"* ]] || base_path="$base_path:$d"; done
run() { env -u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL HOME="$W/home" FAKE_UNAME="$1" PATH="$W/bin:$2$base_path" \
  bash "$HUB/install.sh" --profile _template --dry-run 2>&1; }

out="$(run MINGW64_NT-10.0 "$W/WindowsApps")"
check "windows: the block runs" 'grep -q "== windows: herramientas de los hooks ==" <<<"$out"'
check "windows: a Store alias counts as missing, with its winget line" 'grep -q "missing: node (winget install --id OpenJS.NodeJS.LTS -e)" <<<"$out"'
check "windows: a real tool is ok" 'grep -q "^ok:      jq (" <<<"$out"'

out="$(run Linux "$W/WindowsApps")"
check "linux: no windows block" '! grep -q "windows: herramientas" <<<"$out"'

echo; echo "passed $pass, failed $failn"
[ "$failn" -eq 0 ]
