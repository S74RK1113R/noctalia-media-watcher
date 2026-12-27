#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="${MEDIA_WATCHER_TEST_ROOT:?set MEDIA_WATCHER_TEST_ROOT to an isolated scratch directory}"
export XDG_CONFIG_HOME="$test_root/config"
export XDG_DATA_HOME="$test_root/data"

plugin_dir="$XDG_DATA_HOME/noctalia/plugins/media-watcher"
vlc_interface_dir="$XDG_DATA_HOME/vlc/lua/intf"
vlc_config_file="$XDG_CONFIG_HOME/vlc/vlcrc"
launch_settings_file="$XDG_CONFIG_HOME/noctalia-media-watcher/.vlc-launch-settings"
config_file="$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher.conf"
state_file="$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher-state.json"
outside_translations="$test_root/outside-translations"

mkdir -p "$plugin_dir" "$outside_translations"
printf 'Noctalia-managed plugin\n' > "$plugin_dir/plugin.toml"
ln -s "$outside_translations" "$plugin_dir/translations"
printf 'outside sentinel\n' > "$outside_translations/en.json"
mkdir -p "$(dirname "$vlc_config_file")"
printf '# User VLC settings\nquiet=1\nextraintf=rc,qt\n' > "$vlc_config_file"

"$repo_root/install.sh" >/dev/null
test "$(cat "$plugin_dir/plugin.toml")" = "Noctalia-managed plugin"
test -L "$plugin_dir/translations"
grep -qx 'outside sentinel' "$outside_translations/en.json"
test ! -e "$plugin_dir/service.luau"
test -f "$vlc_interface_dir/media_watcher.lua"
test -f "$vlc_interface_dir/modules/media_watcher_state.lua"
grep -qx 'quiet=1' "$vlc_config_file"
grep -qx 'extraintf=rc,qt,luaintf' "$vlc_config_file"
grep -qx 'lua-intf=media_watcher' "$vlc_config_file"
test -f "$launch_settings_file"
python3 - "$config_file" "$state_file" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    assert json.load(file) == {"folders": []}
with open(sys.argv[2], encoding="utf-8") as file:
    assert json.load(file) == {}
PY

"$repo_root/install.sh" >/dev/null
test "$(grep -c '^extraintf=' "$vlc_config_file")" -eq 1
grep -qx 'extraintf=rc,qt,luaintf' "$vlc_config_file"
printf '{"folders":["/home/user/Series"]}\n' > "$config_file"
printf '{"/home/user/Series":{"last_chapter":"Episode 01.mkv"}}\n' > "$state_file"
printf 'keep me too\n' > "$vlc_interface_dir/user-note.txt"

"$repo_root/uninstall.sh" >/dev/null
test -f "$plugin_dir/plugin.toml"
test -L "$plugin_dir/translations"
grep -qx 'outside sentinel' "$outside_translations/en.json"
test ! -e "$plugin_dir/service.luau"
test ! -e "$vlc_interface_dir/media_watcher.lua"
test ! -e "$vlc_interface_dir/modules/media_watcher_state.lua"
test -f "$vlc_interface_dir/user-note.txt"
grep -q 'Series' "$config_file"
grep -q 'Episode 01.mkv' "$state_file"
grep -qx 'quiet=1' "$vlc_config_file"
grep -qx 'extraintf=rc,qt' "$vlc_config_file"
if grep -q '^lua-intf=' "$vlc_config_file"; then
    printf 'uninstaller left the installer-owned Lua interface setting behind\n' >&2
    exit 1
fi
test ! -e "$launch_settings_file"

changed_config_home="$test_root/changed-config"
changed_data_home="$test_root/changed-data"
mkdir -p "$changed_config_home/vlc"
printf 'extraintf=qt,luaintf,user-module\n' > "$changed_config_home/vlc/vlcrc"
XDG_CONFIG_HOME="$changed_config_home" XDG_DATA_HOME="$changed_data_home" "$repo_root/install.sh" >/dev/null
printf 'extraintf=qt,luaintf,user-module,post-install-choice\nlua-intf=another-interface\n' > "$changed_config_home/vlc/vlcrc"
XDG_CONFIG_HOME="$changed_config_home" XDG_DATA_HOME="$changed_data_home" "$repo_root/uninstall.sh" >/dev/null
grep -qx 'extraintf=qt,luaintf,user-module,post-install-choice' "$changed_config_home/vlc/vlcrc"
grep -qx 'lua-intf=another-interface' "$changed_config_home/vlc/vlcrc"

empty_lua_config="$test_root/empty-lua-config"
empty_lua_data="$test_root/empty-lua-data"
mkdir -p "$empty_lua_config/vlc"
printf 'quiet=1\nextraintf=qt\nlua-intf=\n' > "$empty_lua_config/vlc/vlcrc"
XDG_CONFIG_HOME="$empty_lua_config" XDG_DATA_HOME="$empty_lua_data" "$repo_root/install.sh" >/dev/null
grep -qx 'extraintf=qt,luaintf' "$empty_lua_config/vlc/vlcrc"
grep -qx 'lua-intf=media_watcher' "$empty_lua_config/vlc/vlcrc"
XDG_CONFIG_HOME="$empty_lua_config" XDG_DATA_HOME="$empty_lua_data" "$repo_root/uninstall.sh" >/dev/null
grep -qx 'extraintf=qt' "$empty_lua_config/vlc/vlcrc"
grep -qx 'lua-intf=' "$empty_lua_config/vlc/vlcrc"

conflict_config_home="$test_root/conflict-config"
conflict_data_home="$test_root/conflict-data"
mkdir -p "$conflict_config_home/vlc"
printf 'lua-intf=other-lua-interface\n' > "$conflict_config_home/vlc/vlcrc"
if XDG_CONFIG_HOME="$conflict_config_home" XDG_DATA_HOME="$conflict_data_home" "$repo_root/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly replaced an existing Lua interface preference\n' >&2
    exit 1
fi
grep -qx 'lua-intf=other-lua-interface' "$conflict_config_home/vlc/vlcrc"
test ! -e "$conflict_data_home/vlc/lua/intf/media_watcher.lua"

foreign_data="$test_root/foreign-noctalia"
foreign_config="$test_root/foreign-config"
mkdir -p "$foreign_data/noctalia/plugins/media-watcher"
printf 'existing plugin\n' > "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"
"$repo_root/install.sh" >/dev/null
grep -q 'existing plugin' "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"

foreign_vlc_data="$test_root/foreign-vlc"
mkdir -p "$foreign_vlc_data/vlc/lua/intf/modules"
printf 'existing Lua module\n' > "$foreign_vlc_data/vlc/lua/intf/modules/media_watcher_state.lua"
if XDG_DATA_HOME="$foreign_vlc_data" XDG_CONFIG_HOME="$foreign_config" "$repo_root/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly overwrote an unmanaged VLC module\n' >&2
    exit 1
fi
grep -q 'existing Lua module' "$foreign_vlc_data/vlc/lua/intf/modules/media_watcher_state.lua"

"$repo_root/uninstall.sh" >/dev/null
grep -q 'existing plugin' "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"

printf 'install/uninstall tests passed\n'
