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
luac -p noctalia/media_watcher_logic.luau noctalia/service.luau
luac -p vlc/media_watcher_state.lua vlc/media_watcher.lua
python3 - <<'PY'
import json
import tomllib

with open("noctalia/plugin.toml", "rb") as file:
    manifest = tomllib.load(file)
assert manifest["plugin_api"] == 54
assert manifest["service"][0]["entry"] == "service.luau"
assert manifest["setting"][0]["type"] == "string_list"
with open("noctalia/translations/en.json", encoding="utf-8") as file:
    json.load(file)
print("manifest and translation checks passed")
PY

mkdir -p "$scratch/interface/config"
XDG_CONFIG_HOME="$scratch/interface/config" lua tests/vlc_interface_test.lua
MEDIA_WATCHER_TEST_ROOT="$scratch/install" bash tests/install_test.sh
MEDIA_WATCHER_TEST_ROOT="$scratch/smoke" bash tests/vlc_smoke_test.sh

printf 'all available checks passed\n'
