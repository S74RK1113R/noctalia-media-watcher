#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="${MEDIA_WATCHER_TEST_ROOT:?set MEDIA_WATCHER_TEST_ROOT to an isolated scratch directory}"
tools="$test_root/tools"
mkdir -p "$tools"
for command_name in bash dirname install cat awk stat mktemp chmod mv tr rm grep; do
    command_path="$(command -v "$command_name")"
    ln -sf "$command_path" "$tools/$command_name"
done

run_case() {
    local name="$1"
    local players="$2"
    local case_root="$test_root/$name"
    local player_path="$case_root/path"
    local config_home="$case_root/config"
    local data_home="$case_root/data"
    mkdir -p "$player_path"
    if [[ "$players" == *haruna* ]]; then
        mkdir -p "$config_home/haruna"
        printf '[UserCommand]\nCommand=set volume 20\n' > "$config_home/haruna/custom-commands.conf"
    fi
    for player in $players; do
        ln -sf "$(type -P true)" "$player_path/$player"
    done

    PATH="$player_path:$tools" \
        XDG_CONFIG_HOME="$config_home" \
        XDG_DATA_HOME="$data_home" \
        "$repo_root/install.sh" >/dev/null

    for player in vlc mpv haruna; do
        case "$players" in
            *"$player"*) expected=true ;;
            *) expected=false ;;
        esac
        case "$player" in
            vlc) integration="$data_home/vlc/lua/intf/media_watcher.lua" ;;
            mpv)
                integration="$config_home/mpv/scripts/media_watcher.lua"
                if [[ "$players" == *haruna* ]]; then
                    expected=true
                fi
                ;;
            haruna) integration="$config_home/haruna/custom-commands.conf" ;;
        esac
        if [[ "$expected" == true ]]; then
            test -f "$integration" || {
                printf '%s was detected but its integration was not installed\n' "$player" >&2
                exit 1
            }
        else
            test ! -e "$integration" || {
                printf '%s was not detected but its integration was installed\n' "$player" >&2
                exit 1
            }
        fi
    done
    if [[ "$players" == *haruna* ]]; then
        test "$(grep -c '^\[MediaWatcher\]$' "$config_home/haruna/custom-commands.conf")" -eq 1
        grep -Fqx 'Type=startup' "$config_home/haruna/custom-commands.conf"
        grep -Fqx 'SetOnStartup=true' "$config_home/haruna/custom-commands.conf"
        grep -Fqx '[UserCommand]' "$config_home/haruna/custom-commands.conf"
        grep -Fqx 'Command=set volume 20' "$config_home/haruna/custom-commands.conf"
    fi

    PATH="$player_path:$tools" \
        XDG_CONFIG_HOME="$config_home" \
        XDG_DATA_HOME="$data_home" \
        "$repo_root/install.sh" >/dev/null
    if [[ "$players" == *haruna* ]]; then
        test "$(grep -c '^\[MediaWatcher\]$' "$config_home/haruna/custom-commands.conf")" -eq 1
    fi

    PATH="$player_path:$tools" \
        XDG_CONFIG_HOME="$config_home" \
        XDG_DATA_HOME="$data_home" \
        "$repo_root/uninstall.sh" >/dev/null
    test ! -e "$data_home/vlc/lua/intf/media_watcher.lua"
    test ! -e "$config_home/mpv/scripts/media_watcher.lua"
    if [[ "$players" == *haruna* ]]; then
        ! grep -Fqx '[MediaWatcher]' "$config_home/haruna/custom-commands.conf"
        grep -Fqx '[UserCommand]' "$config_home/haruna/custom-commands.conf"
        grep -Fqx 'Command=set volume 20' "$config_home/haruna/custom-commands.conf"
    fi
}

run_case none ""
run_case vlc-only "vlc"
run_case mpv-only "mpv"
run_case haruna-only "haruna"
run_case vlc-mpv "vlc mpv"
run_case vlc-haruna "vlc haruna"
run_case mpv-haruna "mpv haruna"
run_case all "vlc mpv haruna"

printf 'player detection tests passed\n'
