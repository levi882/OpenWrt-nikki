#!/bin/sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export PATH="$work:$PATH"
sed -e "s|^core=.*|core=$work/core|" -e "s|^state=.*|state=$work/state|" \
    nikki/files/scripts/core_guard.sh > "$work/guard"
cd "$work"
printf '#!/bin/sh\ngrep -q smart "$3"\n' > yq
printf '#!/bin/sh\nexit 0\n' > logger
printf '#!/bin/sh\necho smart-ok\n' > core
chmod +x yq logger core
echo smart > profile
test "$(sh guard -f profile -t)" = smart-ok
cmp core state/backup
printf '#!/bin/sh\necho "unsupported type: smart" >&2\nexit 1\n' > core
test "$(sh guard -f profile)" = smart-ok
echo 'broken' > state/mihomo
test "$(sh guard -f profile -t)" = smart-ok
printf '#!/bin/sh\necho "other error" >&2\nexit 1\n' > core
if sh guard -f profile -t 2>log; then exit 1; fi
grep -q 'other error' log
echo plain > profile
printf '#!/bin/sh\necho stock-ok\n' > core
test "$(sh guard -f profile)" = stock-ok
echo 'PASS: Smart fallback, rescue integrity, unrelated errors and plain profiles.'
