#!/bin/bash
# Only on a private D-Bus and Xvfb server.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$PWD
tmp=$(mktemp -d)
cd "$tmp"
trap 'jobs -pr | xargs -r kill 2>/dev/null || true; rm -rf "$tmp"' EXIT
export GDK_BACKEND=x11 WAYLAND_DISPLAY=wayland-test
/usr/bin/python3 "$base/tests/shortcuts.py" &
wait_for() {
    for _ in {1..150}; do if [ -e "$1" ]; then return; fi; sleep .04; done
    echo "Missing $1" >&2
    return 1
}
wait_for ready
panel="$base/build/cueframe-panel"
"$panel" "$tmp/action" "$base/assets/cueframe.png" &
touch deny-bind action.bind
wait_for action.bound
test "$(cat action.bound)" = 'Unavailable or denied'
wait_for closed
rm deny deny-bind action.bound
touch action.bind
wait_for action.bound
test "$(cat action.bound)" = 'Desktop shortcuts enabled'
for op in record paste quick ink mark; do
    printf %s "$op" >pending; mv pending trigger
    wait_for action
    test "$(cat action)" = "$op"
    rm action
done
"$panel" portal-paste
printf '65507 1\n118 1\n118 0\n65507 0\n' >expected
diff -u expected keys
touch deny
if "$panel" portal-paste; then exit 1; fi
diff -u expected keys
echo "Portal shortcuts and paste, including denial, passed"
