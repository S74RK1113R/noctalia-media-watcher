#!/usr/bin/env bash
set -euo pipefail

script_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
managed_directory="$data_home/noctalia-media-watcher/plugin-integration"

if [[ "$data_home" != /* ]]; then
    printf 'Expected an absolute XDG data directory, got: %s\n' "$data_home" >&2
    exit 1
fi
if [[ -L "$data_home/noctalia-media-watcher" || -L "$managed_directory" ]]; then
    printf 'Refusing to use a symlinked Media Watcher helper directory.\n' >&2
    exit 1
fi

copy_bundle() {
    local source_root="$1"
    install -d "$managed_directory/vlc" "$managed_directory/mpv"
    install -m 0755 "$source_root/install.sh" "$managed_directory/install.sh"
    install -m 0755 "$source_root/uninstall.sh" "$managed_directory/uninstall.sh"
    install -m 0755 "$source_root/vlc-launch-config.sh" "$managed_directory/vlc-launch-config.sh"
    if [[ "$script_directory" != "$managed_directory" ]]; then
        install -m 0755 "$script_directory/plugin_lifecycle.sh" "$managed_directory/plugin_lifecycle.sh"
    fi
    if [[ "$script_directory/README.md" != "$managed_directory/README.md" ]]; then
        install -m 0644 "$script_directory/README.md" "$managed_directory/README.md"
    fi
    install -m 0644 "$source_root/LICENSE" "$managed_directory/LICENSE"
    install -m 0644 "$source_root/vlc/media_watcher.lua" "$managed_directory/vlc/media_watcher.lua"
    install -m 0644 "$source_root/vlc/media_watcher_state.lua" "$managed_directory/vlc/media_watcher_state.lua"
    install -m 0644 "$source_root/mpv/media_watcher.lua" "$managed_directory/mpv/media_watcher.lua"

    if [[ "$source_root" != "$managed_directory/integration" ]]; then
        install -d "$managed_directory/integration/vlc" "$managed_directory/integration/mpv"
        install -m 0755 "$source_root/install.sh" "$managed_directory/integration/install.sh"
        install -m 0755 "$source_root/uninstall.sh" "$managed_directory/integration/uninstall.sh"
        install -m 0755 "$source_root/vlc-launch-config.sh" "$managed_directory/integration/vlc-launch-config.sh"
        install -m 0644 "$source_root/LICENSE" "$managed_directory/integration/LICENSE"
        install -m 0644 "$source_root/vlc/media_watcher.lua" "$managed_directory/integration/vlc/media_watcher.lua"
        install -m 0644 "$source_root/vlc/media_watcher_state.lua" "$managed_directory/integration/vlc/media_watcher_state.lua"
        install -m 0644 "$source_root/mpv/media_watcher.lua" "$managed_directory/integration/mpv/media_watcher.lua"
    fi
}

remove_bundle() {
    rm -f \
        "$managed_directory/install.sh" \
        "$managed_directory/uninstall.sh" \
        "$managed_directory/vlc-launch-config.sh" \
        "$managed_directory/plugin_lifecycle.sh" \
        "$managed_directory/README.md" \
        "$managed_directory/LICENSE" \
        "$managed_directory/vlc/media_watcher.lua" \
        "$managed_directory/vlc/media_watcher_state.lua" \
        "$managed_directory/integration/install.sh" \
        "$managed_directory/integration/uninstall.sh" \
        "$managed_directory/integration/vlc-launch-config.sh" \
        "$managed_directory/integration/LICENSE" \
        "$managed_directory/integration/vlc/media_watcher.lua" \
        "$managed_directory/integration/vlc/media_watcher_state.lua" \
        "$managed_directory/mpv/media_watcher.lua" \
        "$managed_directory/integration/mpv/media_watcher.lua"
    rmdir "$managed_directory/vlc" 2>/dev/null || true
    rmdir "$managed_directory/mpv" 2>/dev/null || true
    rmdir "$managed_directory/integration/vlc" 2>/dev/null || true
    rmdir "$managed_directory/integration/mpv" 2>/dev/null || true
    rmdir "$managed_directory/integration" 2>/dev/null || true
    rmdir "$managed_directory" 2>/dev/null || true
}

case "${1:-}" in
    install)
        if [[ "$#" -ne 1 ]]; then
            printf 'Usage: %s install | uninstall [--remove-data]\n' "${0##*/}" >&2
            exit 2
        fi
        source_root="$script_directory/integration"
        if [[ ! -d "$source_root" && "$script_directory" == "$managed_directory" ]]; then
            source_root="$managed_directory/integration"
        fi
        if [[ ! -d "$source_root" ]]; then
            printf 'The plugin package is missing its VLC integration bundle.\n' >&2
            exit 1
        fi
        copy_bundle "$source_root"
        "$managed_directory/install.sh"
        ;;
    uninstall)
        if [[ "$#" -gt 2 ]] || { [[ "$#" -eq 2 ]] && [[ "$2" != "--remove-data" ]]; }; then
            printf 'Usage: %s install | uninstall [--remove-data]\n' "${0##*/}" >&2
            exit 2
        fi
        if [[ ! -x "$managed_directory/uninstall.sh" ]]; then
            printf 'The persistent plugin cleanup bundle is missing; run the root uninstall.sh script.\n' >&2
            exit 1
        fi
        if [[ "${2:-}" == "--remove-data" ]]; then
            "$managed_directory/uninstall.sh" --remove-data
        else
            "$managed_directory/uninstall.sh"
        fi
        remove_bundle
        ;;
    *)
        printf 'Usage: %s install | uninstall [--remove-data]\n' "${0##*/}" >&2
        exit 2
        ;;
esac
