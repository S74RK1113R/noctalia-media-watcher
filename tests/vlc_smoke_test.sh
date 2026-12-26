#!/usr/bin/env bash
set -euo pipefail

if ! command -v vlc >/dev/null 2>&1; then
    printf 'VLC smoke test skipped (vlc is not installed)\n'
    exit 0
fi

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="${MEDIA_WATCHER_TEST_ROOT:?set MEDIA_WATCHER_TEST_ROOT to an isolated scratch directory}"
export XDG_CONFIG_HOME="$test_root/config"
export XDG_DATA_HOME="$test_root/data"

"$repo_root/install.sh" >/dev/null
log_file="$test_root/vlc-smoke.log"
set +e
timeout 3s vlc -I dummy --extraintf luaintf --lua-intf media_watcher --no-one-instance -vv vlc://nop >"$log_file" 2>&1
status=$?
set -e

if [[ "$status" -ne 0 && "$status" -ne 124 ]]; then
    tail -30 "$log_file" >&2
    exit "$status"
fi
if ! grep -Fq 'Found lua interface script:' "$log_file"; then
    printf 'VLC did not discover the installed Media Watcher interface.\n' >&2
    tail -30 "$log_file" >&2
    exit 1
fi
if grep -Fq 'lua interface error:' "$log_file"; then
    printf 'VLC reported an error while loading the Media Watcher interface.\n' >&2
    grep -F 'lua interface error:' "$log_file" >&2
    exit 1
fi

printf 'VLC Lua interface smoke test passed\n'
