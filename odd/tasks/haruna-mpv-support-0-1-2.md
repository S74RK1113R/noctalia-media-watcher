# Haruna and MPV integration for 0.1.2
Objective: add detected-player integrations for VLC, Haruna, and MPV; branch `feat/0.1.2-haruna-mpv-integration`; delivery strategy `ask-on-risk`; test runner `tests/run.sh`.
Forecast: approximately 400 authored changed lines across integration, lifecycle, tests, and docs; all work remains local unless the user separately requests publishing.

## Specs

### S1 — Detect and install available player integrations
User request: “Vamos a hacer que el script de instalación detecte automaticamente si tienes VLC, Haruna o MPV a instale la integración necesaria solamente para ese caso.”
Clarification: “Todos los detectados”
Acceptance: detect VLC, Haruna, and MPV independently; install each matching integration available on the host and do not install integrations for absent players. Multiple detected players receive their integrations.
Checks: isolated installer tests for no detected players, each player, and multiple players; full `tests/run.sh`.

### S2 — Record Haruna and MPV playback in shared state
User request: “vamos a investigar como podemos hacer un plugin propio que se pueda usar para identificar el capítulo.”
Accepted implementation direction: “un script Lua compatible con mpv y Haruna puede actualizar directamente el estado compartido que ya consume el plugin.”
Acceptance: a player-compatible Lua script records the local media filename for a configured series folder after playback starts, using the existing shared `media-watcher-state.json` format and preserving the Noctalia notification flow. Haruna startup loads the script through its custom-command configuration; standalone MPV loads it from its script directory.
Checks: deterministic script/state tests for valid local media, outside-folder media, remote media, and repeated playback; focused integration tests plus full `tests/run.sh`.

### S3 — Release metadata and user documentation
User request: “Vamos a crear el feature para la version 0.1.2”
Acceptance: plugin and catalog metadata agree on version `0.1.2`; both user-facing READMEs describe supported player detection, Haruna/MPV integration, and any restart or platform limits.
Checks: metadata consistency assertions in `tests/run.sh`, documentation structural readback, and full `tests/run.sh`.

## Tasks
- T1 — S2 — inline — complete — commits `b645b1f` and `09a2387`, playback recorder and single-file script-directory regression coverage.
- T2 — S1-S2 — inline — complete — commit `5208ee1`, detected-player install/uninstall and lifecycle staging. Risk: item 5 (installer and environment changes).
- T3 — S3 — inline — complete — commit `432c26b`, metadata and documentation updated; release consistency checks pass.

## Log
### L1 — Original request
“Vamos a crear el feature para la version 0.1.2 vamos a añadir compatibilidad con Haruna un reproductor derivado de mpv. Vamos a hacer que el script de instalación detecte automaticamente si tienes VLC, Haruna o MPV a instale la integración necesaria solamente para ese caso. Planifiquemos todo y luego implementamos”

### L2 — User clarifications
“Si el equipo tiene más de uno de estos reproductores instalado, ¿qué comportamiento quieres para la instalación?” — “Todos los detectados”.
“Na, hay muchas variables en esa ecuación vamos a investigar como podemos hacer un plugin propio que se pueda usar para identificar el capítulo.”
“Dale implementa”

### L3 — Investigation evidence
Haruna exposes an mpv custom command with startup execution to load Lua scripts; mpv supports automatic script-directory loading and a `file-loaded` event. The existing VLC integration already writes the shared per-folder state consumed by the Noctalia service. The chosen approach avoids reading Haruna's internal recent-files database.

### L4 — Progress
Created this feature log before source edits. Branch: `feat/0.1.2-haruna-mpv-integration`.

### L5 — T1 complete
Added deterministic coverage for local, remote, and outside-folder playback. RED observed: `lua tests/mpv_integration_test.lua` failed because `mpv/media_watcher.lua` did not exist yet. GREEN: the focused MPV test and `tests/vlc_state_test.lua` pass; `./tests/run.sh` passes. Synced the mirrored VLC state helper in `media-watcher/integration/vlc/media_watcher_state.lua`.

### L6 — T2 complete
The installer independently detects `vlc`, `mpv`, and `haruna` executables and installs every detected integration. Haruna's official documentation confirms startup custom commands can run `load-script`; upstream source confirms `~/.config/haruna/custom-commands.conf` and startup keys. Integrations have ownership-aware install/uninstall behavior, preserve unrelated Haruna custom commands and shared playback data by default, and stage in the persistent plugin bundle. RED: `tests/player_detection_test.sh` first failed because the installer still unconditionally installed VLC. GREEN: the detection matrix for none, each player, pairs, and all passes; `./tests/run.sh` passes. Flatpak-specific detection/config paths remain unsupported pending explicit verification.

### L7 — T3 complete
Updated both plugin metadata versions to `0.1.2` and aligned both READMEs with player detection, player setup, cleanup, and Flatpak limits. Added a version assertion to the release consistency check. Structural readback completed; `./tests/run.sh` and `git diff --check` pass.

### L8 — Independent verification
The independent verifier's targeted Haruna install/uninstall preservation probe and metadata/documentation checks passed. Its MPV harness initially used the wrong `XDG_CONFIG_HOME`; after correcting that fixture path, the parent ran the isolated file-backed probe successfully: sequential local playback updated only the matching series, while remote/outside paths and an injected state-read failure left state bytes unchanged. No source defect was reproduced.

### L9 — Feature close
Work-unit commits: T1 `b645b1f`, T2 `5208ee1`, T3 `432c26b`. RDD was explicitly globally disabled, so no native review was started. Full `./tests/run.sh` passed after final source and metadata changes; `git diff --check` passed.

### L10 — Haruna playback issue reproduced
The underlying failure reproduced locally: MPV logged `attempt to concatenate local 'scriptDirectory' (a nil value)`. `mp.get_script_directory()` returns nil for a single-file script, which is exactly how the installer places `media_watcher.lua`. Added a fallback to the managed `$XDG_CONFIG_HOME/mpv/scripts` directory in commit `09a2387` on the feature branch. The focused regression was RED before the fallback and GREEN after. Real MPV and Haruna 1.9.1 each recorded `Episode 01.mkv` in isolated XDG state after playback; Haruna's custom startup command and `file-loaded` event were confirmed. The user's live config was not modified.

### L11 — Branch recovery
The fix was cherry-picked onto `feat/0.1.2-haruna-mpv-integration`; the complete suite passed there. The local `main` branch still contains the original accidental local commit `13cdc9c`; resetting it to `origin/main` was explicitly authorized but the shell runtime rejected that command. No bypass was attempted and no push occurred.
