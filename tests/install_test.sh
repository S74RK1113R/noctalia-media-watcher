#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="${MEDIA_WATCHER_TEST_ROOT:?set MEDIA_WATCHER_TEST_ROOT to an isolated scratch directory}"
export XDG_CONFIG_HOME="$test_root/config"
export XDG_DATA_HOME="$test_root/data"

plugin_dir="$XDG_DATA_HOME/noctalia/plugins/media-watcher"
vlc_interface_dir="$XDG_DATA_HOME/vlc/lua/intf"
config_file="$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher.conf"
state_file="$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher-state.json"

"$repo_root/install.sh" >/dev/null
test -f "$plugin_dir/plugin.toml"
test -f "$plugin_dir/service.luau"
test -f "$vlc_interface_dir/media_watcher.lua"
test -f "$vlc_interface_dir/modules/media_watcher_state.lua"
python3 - "$config_file" "$state_file" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    assert json.load(file) == {"folders": []}
with open(sys.argv[2], encoding="utf-8") as file:
    assert json.load(file) == {}
PY

"$repo_root/install.sh" >/dev/null
printf '{"folders":["/home/user/Series"]}\n' > "$config_file"
printf '{"/home/user/Series":{"last_chapter":"Episode 01.mkv"}}\n' > "$state_file"
printf 'keep me\n' > "$plugin_dir/user-note.txt"
printf 'keep me too\n' > "$vlc_interface_dir/user-note.txt"

"$repo_root/uninstall.sh" >/dev/null
test ! -e "$plugin_dir/plugin.toml"
test ! -e "$plugin_dir/service.luau"
test ! -e "$vlc_interface_dir/media_watcher.lua"
test ! -e "$vlc_interface_dir/modules/media_watcher_state.lua"
test -f "$plugin_dir/user-note.txt"
test -f "$vlc_interface_dir/user-note.txt"
grep -q 'Series' "$config_file"
grep -q 'Episode 01.mkv' "$state_file"

foreign_data="$test_root/foreign-noctalia"
foreign_config="$test_root/foreign-config"
mkdir -p "$foreign_data/noctalia/plugins/media-watcher"
printf 'existing plugin\n' > "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"
if XDG_DATA_HOME="$foreign_data" XDG_CONFIG_HOME="$foreign_config" "$repo_root/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly overwrote an unmanaged Noctalia plugin\n' >&2
    exit 1
fi
grep -q 'existing plugin' "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"

foreign_vlc_data="$test_root/foreign-vlc"
mkdir -p "$foreign_vlc_data/vlc/lua/intf/modules"
printf 'existing Lua module\n' > "$foreign_vlc_data/vlc/lua/intf/modules/media_watcher_state.lua"
if XDG_DATA_HOME="$foreign_vlc_data" XDG_CONFIG_HOME="$foreign_config" "$repo_root/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly overwrote an unmanaged VLC module\n' >&2
    exit 1
fi
grep -q 'existing Lua module' "$foreign_vlc_data/vlc/lua/intf/modules/media_watcher_state.lua"

if XDG_DATA_HOME="$foreign_data" XDG_CONFIG_HOME="$foreign_config" "$repo_root/uninstall.sh" >/dev/null 2>&1; then
    printf 'uninstaller unexpectedly removed an unmanaged Noctalia plugin\n' >&2
    exit 1
fi
grep -q 'existing plugin' "$foreign_data/noctalia/plugins/media-watcher/plugin.toml"

symlink_data="$test_root/symlink-data"
symlink_config="$test_root/symlink-config"
outside_translations="$test_root/outside-translations"
mkdir -p "$symlink_data/noctalia/plugins/media-watcher" "$outside_translations"
printf 'media-watcher 0.1.0\n' > "$symlink_data/noctalia/plugins/media-watcher/.media-watcher-managed"
ln -s "$outside_translations" "$symlink_data/noctalia/plugins/media-watcher/translations"
printf 'outside sentinel\n' > "$outside_translations/en.json"
if XDG_DATA_HOME="$symlink_data" XDG_CONFIG_HOME="$symlink_config" "$repo_root/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly followed a translations symlink\n' >&2
    exit 1
fi
grep -qx 'outside sentinel' "$outside_translations/en.json"

if XDG_DATA_HOME="$symlink_data" XDG_CONFIG_HOME="$symlink_config" "$repo_root/uninstall.sh" >/dev/null 2>&1; then
    printf 'uninstaller unexpectedly followed a translations symlink\n' >&2
    exit 1
fi
grep -qx 'outside sentinel' "$outside_translations/en.json"

printf 'install/uninstall tests passed\n'
