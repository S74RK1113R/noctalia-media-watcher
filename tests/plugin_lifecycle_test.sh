#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="${MEDIA_WATCHER_TEST_ROOT:-$(mktemp -d "${TMPDIR:-/tmp/opencode}/media-watcher-plugin-lifecycle.XXXXXX")}"
if [[ -z "${MEDIA_WATCHER_TEST_ROOT:-}" ]]; then
    trap 'rm -rf "$test_root"' EXIT
fi
mkdir -p "$test_root/bin" "$test_root/config" "$test_root/data"
mkdir -p "$test_root/materialized"
for player in vlc mpv haruna; do
    ln -sf "$(type -P true)" "$test_root/bin/$player"
done
cp -R "$repo_root/media-watcher" "$test_root/materialized/media-watcher"
plugin_directory="$test_root/materialized/media-watcher"
cat > "$test_root/bin/noctalia" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\t%s\n' "${3:-}" "${4:-}" >> "$NOCTALIA_CALL_LOG"
[[ "${NOCTALIA_FAIL:-}" != 1 ]]
SH
chmod +x "$test_root/bin/noctalia"

run_lifecycle() {
    PATH="$test_root/bin:$PATH" \
        HOME="$test_root/home" \
        XDG_CONFIG_HOME="$test_root/config" \
        XDG_DATA_HOME="$test_root/data" \
        NOCTALIA_CALL_LOG="$test_root/noctalia.log" \
        bash "$plugin_directory/plugin_lifecycle.sh" "$@"
}

run_managed_lifecycle() {
    PATH="$test_root/bin:$PATH" \
        HOME="$test_root/home" \
        XDG_CONFIG_HOME="$test_root/config" \
        XDG_DATA_HOME="$test_root/data" \
        NOCTALIA_CALL_LOG="$test_root/noctalia.log" \
        bash "$managed/plugin_lifecycle.sh" "$@"
}

run_lifecycle install >/dev/null
managed="$test_root/data/noctalia-media-watcher/plugin-integration"
test -x "$managed/install.sh"
test -x "$managed/uninstall.sh"
test -x "$managed/plugin_lifecycle.sh"
test -x "$managed/integration/install.sh"
test -x "$managed/integration/uninstall.sh"
test -x "$managed/integration/vlc-launch-config.sh"
test -f "$plugin_directory/README.md"
test ! -e "$plugin_directory/integration/README.md"
test -f "$managed/README.md"
test -f "$managed/LICENSE"
test -f "$managed/integration/LICENSE"
cmp -s "$plugin_directory/README.md" "$managed/README.md"
cmp -s "$repo_root/LICENSE" "$managed/LICENSE"
test -f "$managed/integration/vlc/media_watcher.lua"
test -f "$managed/integration/vlc/media_watcher_state.lua"
test -f "$managed/integration/mpv/media_watcher.lua"
test -f "$managed/mpv/media_watcher.lua"
test -f "$test_root/data/vlc/lua/intf/media_watcher.lua"
test -f "$test_root/config/noctalia-media-watcher/media-watcher.conf"
test -f "$test_root/config/noctalia-media-watcher/media-watcher-state.json"
test -f "$test_root/config/mpv/scripts/media_watcher.lua"
test -f "$test_root/config/haruna/custom-commands.conf"
run_managed_lifecycle install >/dev/null

printf 'preserve config\n' > "$test_root/config/noctalia-media-watcher/media-watcher.conf"
printf 'preserve history\n' > "$test_root/config/noctalia-media-watcher/media-watcher-state.json"
run_lifecycle uninstall >/dev/null
test ! -e "$test_root/data/vlc/lua/intf/media_watcher.lua"
test ! -e "$test_root/config/mpv/scripts/media_watcher.lua"
! grep -Fqx '[MediaWatcher]' "$test_root/config/haruna/custom-commands.conf"
test ! -e "$managed"
grep -qx 'preserve config' "$test_root/config/noctalia-media-watcher/media-watcher.conf"
grep -qx 'preserve history' "$test_root/config/noctalia-media-watcher/media-watcher-state.json"

run_lifecycle install >/dev/null
: > "$test_root/noctalia.log"
run_lifecycle uninstall --remove-data >/dev/null
test ! -e "$test_root/config/noctalia-media-watcher/media-watcher.conf"
test ! -e "$test_root/config/noctalia-media-watcher/media-watcher-state.json"
test ! -e "$test_root/config/noctalia-media-watcher"
test ! -e "$managed"
test "$(wc -l < "$test_root/noctalia.log")" -eq 12
grep -Fqx $'plugin_settings."s74rk1113r/media-watcher".folders\t[]' "$test_root/noctalia.log"
grep -Fqx $'plugin_settings."s74rk1113r/media-watcher".folder_10\t""' "$test_root/noctalia.log"
grep -Fqx $'plugin_settings."s74rk1113r/media-watcher".remove_data_on_uninstall\tfalse' "$test_root/noctalia.log"

printf 'plugin lifecycle install/uninstall tests passed\n'
