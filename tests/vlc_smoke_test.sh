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

if command -v ffmpeg >/dev/null 2>&1; then
    series_directory="$test_root/media/Series"
    audio_file="$series_directory/Episode 01.wav"
    state_file="$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher-state.json"
    mkdir -p "$series_directory"
    ffmpeg -hide_banner -loglevel error \
        -f lavfi -i 'sine=frequency=880:duration=5' \
        -c:a pcm_s16le -y "$audio_file"
    python3 - "$XDG_CONFIG_HOME/noctalia-media-watcher/media-watcher.conf" "$series_directory" <<'PY'
import json
import sys

with open(sys.argv[1], "w", encoding="utf-8") as file:
    json.dump({"folders": [sys.argv[2]]}, file)
PY
    printf '{}\n' > "$state_file"

    set +e
    timeout 8s vlc -I dummy --no-one-instance --no-video --aout=dummy --play-and-exit -vv "$audio_file" >"$log_file" 2>&1
    status=$?
    set -e
    if [[ "$status" -ne 0 && "$status" -ne 124 ]]; then
        tail -30 "$log_file" >&2
        exit "$status"
    fi
    if ! grep -Fq 'Media Watcher: recorded Episode 01.wav' "$log_file"; then
        printf 'VLC did not record media through its persisted normal-launch interface settings.\n' >&2
        tail -30 "$log_file" >&2
        exit 1
    fi
    python3 - "$state_file" "$series_directory" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    state = json.load(file)
assert state == {sys.argv[2]: {"last_chapter": "Episode 01.wav"}}, state
PY
else
    printf 'VLC playback smoke test skipped (ffmpeg is not installed).\n'
fi

printf 'VLC Lua interface smoke test passed\n'
