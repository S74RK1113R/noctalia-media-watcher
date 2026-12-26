#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch_parent="${TMPDIR:-/tmp/opencode}"
mkdir -p "$scratch_parent"
scratch="$(mktemp -d "$scratch_parent/media-watcher-tests.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

cd "$repo_root"
lua tests/media_watcher_logic_test.lua
lua tests/vlc_state_test.lua
lua tests/noctalia_service_test.lua
lua tests/folder_panel_test.lua
lua tests/folder_widget_test.lua
luac -p media-watcher/media_watcher_logic.luau media-watcher/service.luau
luac -p media-watcher/folder_panel.luau media-watcher/folder_widget.luau
luac -p vlc/media_watcher_state.lua vlc/media_watcher.lua
python3 - <<'PY'
import json
import tomllib

with open("media-watcher/plugin.toml", "rb") as file:
    manifest = tomllib.load(file)
with open("catalog.toml", "rb") as file:
    catalog = tomllib.load(file)
plugin = catalog["plugin"][0]
assert manifest["id"] == "s74rk1113r/media-watcher"
assert manifest["author"] == "s74rk1113r"
assert plugin["id"] == manifest["id"]
assert plugin["version"] == manifest["version"]
assert plugin["plugin_api"] == manifest["plugin_api"]
assert manifest["plugin_api"] == 54
assert manifest["service"][0]["entry"] == "service.luau"
assert manifest["setting"][0]["type"] == "string_list"
assert manifest["setting"][0]["advanced"] is True
assert "shortcut" not in manifest
assert manifest["widget"][0]["entry"] == "folder_widget.luau"
assert manifest["panel"][0]["entry"] == "folder_panel.luau"
entry_ids = [
    entry["id"]
    for kind in ("service", "panel", "widget", "shortcut")
    for entry in manifest.get(kind, [])
]
assert len(entry_ids) == len(set(entry_ids)), f"plugin entry IDs must be unique: {entry_ids}"
assert __import__("os").path.isdir("media-watcher")
with open("media-watcher/translations/en.json", encoding="utf-8") as file:
    json.load(file)
print("Noctalia source catalog and manifest checks passed")
PY

mkdir -p "$scratch/interface/config"
XDG_CONFIG_HOME="$scratch/interface/config" lua tests/vlc_interface_test.lua
MEDIA_WATCHER_TEST_ROOT="$scratch/install" bash tests/install_test.sh
MEDIA_WATCHER_TEST_ROOT="$scratch/smoke" bash tests/vlc_smoke_test.sh

printf 'all available checks passed\n'
