#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch_parent="${TMPDIR:-/tmp/opencode}"
mkdir -p "$scratch_parent"
scratch="$(mktemp -d "$scratch_parent/media-watcher-tests.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

cd "$repo_root"
bash -n install.sh uninstall.sh vlc-launch-config.sh media-watcher/plugin_lifecycle.sh tests/install_test.sh tests/player_detection_test.sh tests/plugin_lifecycle_test.sh
for bundle_file in install.sh uninstall.sh vlc-launch-config.sh vlc/media_watcher.lua vlc/media_watcher_state.lua mpv/media_watcher.lua; do
    if ! cmp -s "$bundle_file" "media-watcher/integration/$bundle_file"; then
        printf 'Plugin integration bundle is out of sync: %s\n' "$bundle_file" >&2
        exit 1
    fi
done
if [[ ! -f media-watcher/README.md || -e media-watcher/integration/README.md ]]; then
    printf 'Plugin README must be in the plugin root, outside integration/.\n' >&2
    exit 1
fi
if ! cmp -s LICENSE media-watcher/integration/LICENSE; then
    printf 'Plugin integration license bundle is out of sync.\n' >&2
    exit 1
fi
lua tests/media_watcher_logic_test.lua
lua tests/vlc_state_test.lua
mkdir -p "$scratch/mpv/config/noctalia-media-watcher" "$scratch/mpv/scripts"
printf CONFIG > "$scratch/mpv/config/noctalia-media-watcher/media-watcher.conf"
printf STATE > "$scratch/mpv/config/noctalia-media-watcher/media-watcher-state.json"
cp vlc/media_watcher_state.lua "$scratch/mpv/scripts/media_watcher_state.lua"
MEDIA_WATCHER_TEST_ROOT="$scratch/mpv" \
    MPV_SCRIPT_TEST_DIRECTORY="$scratch/mpv/scripts" \
    MEDIA_WATCHER_REPO_ROOT="$repo_root" \
    XDG_CONFIG_HOME="$scratch/mpv/config" \
    lua tests/mpv_integration_test.lua
lua tests/noctalia_service_test.lua
luac -p media-watcher/media_watcher_logic.luau media-watcher/service.luau
luac -p vlc/media_watcher_state.lua vlc/media_watcher.lua mpv/media_watcher.lua
python3 - <<'PY'
import json
import tomllib

with open("media-watcher/plugin.toml", "rb") as file:
    manifest = tomllib.load(file)
with open("media-watcher/translations/en.json", encoding="utf-8") as file:
    translations_by_locale = {"en": json.load(file)}
with open("media-watcher/translations/es.json", encoding="utf-8") as file:
    translations_by_locale["es"] = json.load(file)
with open("catalog.toml", "rb") as file:
    catalog = tomllib.load(file)
plugin = catalog["plugin"][0]
assert manifest["id"] == "s74rk1113r/media-watcher"
assert manifest["author"] == "s74rk1113r"
assert plugin["id"] == manifest["id"]
assert plugin["version"] == manifest["version"]
assert manifest["version"] == "0.1.2"
assert plugin["plugin_api"] == manifest["plugin_api"]
assert manifest["plugin_api"] == 54
assert manifest["service"][0]["entry"] == "service.luau"
assert all(setting["key"] != "folders" for setting in manifest["setting"])
assert all("folders" not in translations["settings"] for translations in translations_by_locale.values())
remove_data_setting = next(setting for setting in manifest["setting"] if setting["key"] == "remove_data_on_uninstall")
assert remove_data_setting["type"] == "bool"
assert remove_data_setting["default"] is False
folder_settings = [setting for setting in manifest["setting"] if setting["key"].startswith("folder_")]
expected_folder_keys = {f"folder_{index}" for index in range(1, 11)}
assert {setting["key"] for setting in folder_settings} == expected_folder_keys
assert all(setting["type"] == "folder" for setting in folder_settings)
for setting in folder_settings:
    for translation_key in (setting["label_key"], setting["description_key"]):
        for locale, translations in translations_by_locale.items():
            translation = translations
            for part in translation_key.split("."):
                translation = translation.get(part) if isinstance(translation, dict) else None
            assert isinstance(translation, str), f"missing {locale} translation: {translation_key}"
            assert translation, f"empty {locale} translation: {translation_key}"
for locale, translations in translations_by_locale.items():
    assert translations["notifications"]["lastWatchedEpisode"], f"missing {locale} notification title"
    assert translations["settings"]["remove_data_on_uninstall"]["label"], f"missing {locale} uninstall setting label"
    assert translations["settings"]["remove_data_on_uninstall"]["description"], f"missing {locale} uninstall setting description"
assert not any(kind in manifest for kind in ("panel", "widget", "shortcut"))
assert __import__("os").path.isdir("media-watcher")
print("Noctalia source catalog and manifest checks passed")
PY

mkdir -p "$scratch/interface/config"
XDG_CONFIG_HOME="$scratch/interface/config" lua tests/vlc_interface_test.lua
MEDIA_WATCHER_TEST_ROOT="$scratch/install" bash tests/install_test.sh
MEDIA_WATCHER_TEST_ROOT="$scratch/player-detection" bash tests/player_detection_test.sh
MEDIA_WATCHER_TEST_ROOT="$scratch/plugin-lifecycle" bash tests/plugin_lifecycle_test.sh
MEDIA_WATCHER_TEST_ROOT="$scratch/smoke" bash tests/vlc_smoke_test.sh

printf 'all available checks passed\n'
