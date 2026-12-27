# Media watcher implementation
Objective: implement episode tracking and folder-entry notifications for Noctalia, Luciole, and VLC.
Branch: `feat/media-watcher-implementation`; delivery: `ask-on-risk`; test runner: Lua/Luau checks and shell integration tests (confirm availability before implementation).

## Specs

### S1 — Noctalia configuration and notifications
- Preserve the user's configured series paths in `~/.config/noctalia-media-watcher/media-watcher.conf` as JSON, separate from runtime chapter state.
- Reject configured folders with duplicate final folder names, because Luciole's window title does not provide a unique full path.
- Detect Luciole windows through Hyprland `openwindow` and `windowtitlev2`; notify on each detected entry when a last chapter exists, and do not notify when there is no recorded chapter.
- The user accepted that same-title navigation within an existing window may not be detected.
- Notification text identifies the last chapter by its exact filename, including extension.
- The Noctalia compositor subscription API is plugin API 54 (Noctalia 5.6.0); use a manifest level that supports it.

### S2 — VLC playback state
- Record a chapter only when VLC playback starts.
- Load the tracking interface for normal VLC launches, including videos opened from Luciole, without requiring terminal commands to launch episodes.
- Store the exact filename, including extension, under its configured full folder path in `~/.config/noctalia-media-watcher/media-watcher-state.json`.
- Do not update a series from media outside that configured folder's path boundary.
- Keep the user-managed configuration separate from mutable state.

### S3 — Installation, removal, and guidance
- Package the Noctalia plugin so it can be added from Noctalia Settings → Plugins as a private Git source and enabled in the plugin list.
- Keep installation of the VLC Lua integration separate from Noctalia's plugin-source management.
- Provide `uninstall.sh` that removes only this project's installed VLC files, does not remove media, and preserves configuration/history by default; it does not remove a plugin managed by Noctalia's source manager.
- Have installation enable the tracking interface for normal VLC launches without overwriting unrelated VLC preferences; uninstall restores only settings this installer added, while preserving subsequent user edits.
- Document setup, compatibility assumptions, operation, and uninstall behavior for both Noctalia's source manager and VLC.

### S4 — Folder picker interface
- Preserve support for multiple configured series folders while allowing each folder path to be chosen with a graphical folder picker instead of copied manually.
- Provide ten fixed Noctalia plugin settings of type `folder`, each with the native folder-selection button.
- Keep the folder configuration in the plugin settings page; do not require a bar widget or Control Center shortcut.
- Persist the configured paths to the shared folder configuration without changing episode history.
- Keep duplicate final-folder-name validation.

### S5 — Spanish localization
- Add Spanish translations alongside English for the plugin's native folder-setting labels and descriptions.
- Translate the last-watched-episode notification title using Noctalia's active plugin locale.

### S6 — Optional complete data removal
- Keep `./uninstall.sh` non-destructive by default: preserve the shared folder configuration, episode history, and Noctalia plugin folder settings.
- Support `./uninstall.sh --remove-data` to clear only this plugin's Noctalia folder settings, `media-watcher.conf`, and `media-watcher-state.json`; remove the shared config directory when it is empty, without deleting unrelated user files or Noctalia settings.
- If clearing Noctalia settings fails, stop and preserve the shared config and history so the user can retry.
- Verify that a default uninstall followed by install preserves and reuses the existing configuration and episode history.
- Assumption: removing data does not disable the plugin or remove its Noctalia source; those remain managed separately by Noctalia.

## Tasks
- T1 — S1: Implement Noctalia plugin configuration, Luciole/Hyprland detection, and notifications; route inline; status: partial (live desktop behavior not exercised); Risk: none; commit: `c1e50ac`.
- T2 — S2: Implement VLC Lua playback tracking and shared JSON state; route inline; status: partial (normal-launch config and actual VLC synthetic playback verified; user's live Luciole-to-VLC playback remains untested); Risk: item 5 (installer changes VLC user configuration); commits: `5071029`, `4129e94`, `ea7666c`, `2335ca3`.
- T3 — S3: Add Noctalia source-catalog packaging, separate VLC install/uninstall, documentation, and regression tests; route inline; status: complete locally (reversible normal-launch config verified in isolation; live desktop behavior remains untested); Risk: item 3 (plugin ID/configuration contract changes) and item 5 (installer/uninstaller modify local application files); commits: `61b6964`, `4129e94`.
- T4 — S4: Provide ten native folder settings in the plugin settings page and sync them to the shared config; route inline; status: partial (ten fields, migration, duplicate validation, and history preservation verified; live Noctalia settings behavior remains unverified); Risk: item 3 (plugin settings/configuration contract changes) and item 5 (configuration file writes); commits: `2a12127`, `f50ea15`, `1a8dcd0`, `0a221d8`.
- T5 — S5: Add Spanish plugin settings and notification translations; route inline; status: partial (translation keys and notification locale behavior verified; live Noctalia locale rendering remains unverified); Risk: none; commit: `4a2aeb1`.
- T6 — S6: Add opt-in uninstall data cleanup and verify preserve/reinstall behavior; route inline; status: complete locally (Noctalia reset tested through isolated IPC stub; live IPC not exercised); Risk: item 1 (deletes non-rebuildable episode history when explicitly requested); commit: `2eb2072`.

## Log
### L1 — Original request
“dale si”

### L2 — User-approved repository setup
“Si dale lo vamos a guardar en mi repositorio”

### L3 — Implementation basis
The preceding conversation defined the behavior in S1–S3 and accepted the limitation that title-preserving navigation in an existing Luciole window may not emit a detectable Hyprland title event. This implementation is local only; publishing remains out of scope.

### L4 — Verified integration details
Noctalia's v5.8.0 docs confirm the plugin settings, file, JSON, and compositor APIs; `noctalia.compositor.subscribe` was introduced at plugin API 54 in Noctalia 5.6.0. Its Hyprland stream has no initial snapshot, so the service must query existing clients separately if it needs to classify later title events for windows already open. VLC 3.0.24 provides Lua 5.1, `dkjson`, user interface scripts under `~/.local/share/vlc/lua/intf`, and the player URI/status APIs.

### L5 — T1 implementation and event contract
Implemented the Noctalia service, plugin settings, unique-folder validation, config export, Hyprland event handling, and notifications. Hyprland's documented `openwindow` payload is `address,workspace,class,title`; tests first exposed a parser mismatch and now pin that order. Focused Lua tests and syntax/manifest checks pass. Live notification behavior has not been exercised in the running desktop because installation/enabling the plugin in the user's live Noctalia session is outside this local implementation.

### L6 — T2 implementation and verification
Implemented VLC Lua playback polling, local file URI decoding, strict configured-folder containment, exact filename recording, and atomic JSON state replacement. `lua tests/vlc_state_test.lua`, the mocked playback-interface test, Lua syntax checks, and an isolated VLC 3.0.24 interface-load smoke test pass. Real media playback was not started, so end-to-end recording remains unverified.

### L7 — T1 work-unit commit
Committed the Noctalia plugin and its regression tests as `c1e50ac` (`feat(noctalia): notify on Luciole series folders`).

### L8 — T2 work-unit commit
Committed VLC playback tracking and state regression tests as `5071029` (`feat(vlc): track last played series episode`).

### L9 — T3 implementation and verification
Added guarded install/uninstall scripts, setup/compatibility/state documentation, and one isolated test runner covering Noctalia logic/service behavior, VLC state/interface behavior, install preservation and refusal of unmanaged targets, manifest parsing, shell syntax, and VLC interface discovery/load. `tests/run.sh` passes. Live Noctalia notifications and recording an actual episode remain unverified and require a user-session smoke test.

### L10 — T3 security correction and independent recheck
Independent verification found that a symlink at the plugin `translations` child path let install/uninstall mutate an outside target. Added install/uninstall checks rejecting symlinked plugin translations and VLC modules directories, plus a regression test proving the outside sentinel is preserved. The full suite and focused install test pass; independent recheck confirmed both commands exit nonzero and the sentinel hash remains unchanged.

### L11 — User-approved Noctalia source-manager integration
“Vale ajústalo”

### L12 — Source packaging implementation
Moved the plugin into the source-repository `media-watcher/` folder, added root `catalog.toml`, and changed the plugin ID to `s74rk1113r/media-watcher` to match the owner namespace from the repository's local GitHub origin. `install.sh` now owns only VLC and shared config initialization; `uninstall.sh` leaves Noctalia-managed plugin files alone. Updated docs and isolated tests. `tests/run.sh` passes.

### L13 — Independent source-packaging verification
Independent verification found no local packaging or ownership blocker: catalog/manifest identity and API agree, and isolated install/uninstall probes preserve Noctalia-owned files, user VLC files, config, and history. S1/S2 local tests passed. Fetching the private Git source and enabling it in the live Noctalia session were not tested; a local Path source is documented for exercising this checkout.

### L14 — User-approved folder picker interface
“Vamos a agregarle al plugin de configuración un botón para que me deje escoger las carpetas se me hace dificil andar copiando rutas manualmente, un botoncito que abra el selector de carpeta”

“Un botón que sea para añadir ruta  el botón de selector que ajuste la ruta en ese campo serian 2 botónes, uno para agregar una más y el que permite seleccionarla”

“Interfaz propia + helper”

### L15 — Folder manager implementation and local checks
Added a Noctalia panel and Control Center shortcut for a multi-row Zenity folder manager, persisted selected folders in the existing shared JSON config, and changed the service to reload that shared config so settings survive and VLC history remains separate. `tests/run.sh` passes, including tests for selection, duplicate names, cancel, missing helper, row removal, legacy settings import, service reload, picker timeout/error, and config write/rename failure. Zenity is installed locally. RDD is explicitly off globally.

### L16 — Independent verification
Verifier found no reproduced blockers and confirmed the full test suite passes on both candidate and baseline. S1-S3 have local proof; S4 picker behavior is only mocked, and actual Noctalia/Zenity interaction remains unverified. The installed verifier skill directory was unavailable, so the verifier used the supplied protocol. Added the suggested failure-path regression tests. No live Noctalia panel interaction was performed.

### L17 — T4 work-unit commit
Committed the folder manager, shared-config service changes, documentation, and regression tests as `2a12127` (`feat(noctalia): add multi-folder picker panel`). `tests/run.sh` and `git diff --check` passed before commit. T4 remains partial until a live Noctalia session exercises the picker.

### L18 — User-requested bar entry and foreground picker
“Me gustaría que se pudiera configurar como una barra y cuando abre el selector abre por detrás de la interfaz un entry no me gusta mucho porque tengo que sutituir los que tengo y  solo hay espacio para 6”

### L19 — Bar widget and picker foreground implementation
Replaced the Control Center shortcut entry with a bar widget that opens the folder-manager panel. The panel now requests modal Zenity presentation, closes while the picker is active, and reopens after the picker exits. README and regression tests cover widget activation, modal arguments, close/reopen behavior, and existing picker outcomes.

### L20 — Independent verification and parent spot check
Independent verifier found no local blockers and confirmed `tests/run.sh` passes on candidate and baseline. Parent reran `tests/run.sh` successfully; `git diff --check` passed. Real Noctalia widget dispatch and actual Zenity stacking remain unverified without a live desktop smoke test.

### L21 — T4 bar widget work-unit commit
Committed the bar widget, removal of the Control Center shortcut entry, and modal picker close/reopen behavior as `f50ea15` (`feat(noctalia): add folder manager bar widget`). Full tests passed before commit; actual Noctalia/Zenity behavior remains a live-session check.

### L22 — User-reported duplicate plugin entry ID
“Me está devolviendo un error duplicate entry id folder-manager.”

Reproduced from the manifest: the panel and widget both declare entry ID `folder-manager`.

### L23 — Unique entry ID correction and verification
Renamed the widget entry to `folder-manager-widget` and added a manifest test requiring unique IDs across service, panel, widget, and shortcut entries. The new assertion failed before the fix and passed afterward. Independent verifier confirmed the widget still targets `s74rk1113r/media-watcher:folder-manager`; independent and parent `tests/run.sh` runs passed. Only live Noctalia GUI behavior remains unverified.

### L24 — Duplicate ID fix commit
Committed the unique widget entry ID and regression assertion as `1a8dcd0` (`fix(noctalia): use a unique folder widget id`).

### L25 — User-approved native plugin settings
“Noctalia’s plugin settings cannot embed a custom dynamic folder list. Its native `folder` setting gives a picker for one path; `string_list` allows multiple paths but not a picker per row. Which tradeoff do you prefer?”

“Fixed native fields”

### L26 — Fixed folder-field count
“10”

### L27 — Native settings implementation and verification
Added ten native `folder` plugin settings and retained the old list as an advanced migration field. The service merges old and new paths without duplicate exact paths, validates unique final names, and atomically writes the shared config; playback history remains unchanged. Removed the unused panel/widget entries and their helper-dependent code. Independent verifier and parent `tests/run.sh` passed. Manifest tests assert the exact ten setting keys, translations, and absence of panel/widget/shortcut entries. Live Noctalia settings behavior remains unverified.

### L28 — Native settings work-unit commit
Committed the ten native folder settings, service synchronization and migration behavior, documentation, and regression tests as `0a221d8` (`feat(noctalia): add native folder picker settings`).

### L29 — User-approved normal VLC launch support
“Y no quiero usar la terminal para abrir los capítulos.”

“A poder ser si, que tienes pensado hacer antes de que hagas código ??”

“Vale adelante hazlo”

Enable the VLC tracking interface for ordinary VLC launches and episodes opened from Luciole. Preserve unrelated VLC preferences, and make uninstall reverse only installer-owned settings without erasing later user edits.

### L30 — Normal VLC launch implementation and verification
`install.sh` now enables VLC's Lua extra interface and selects `media_watcher` in the XDG VLC config, preserving other extra interfaces and unrelated lines. A managed marker records original and installed values so `uninstall.sh` restores only settings still matching the installer-owned values; edits made later by the user are preserved. Installation refuses a different active Lua interface and duplicate active options. An independent verifier found and we fixed handling for an existing empty `lua-intf=` setting; the focused regression test now proves install and uninstall restore that case. Independent blocker recheck passed, parent `tests/run.sh` and `git diff --check` passed. Receipt-driven development is globally off. Actual opening of a Luciole episode in the live desktop remains unverified; after installing this update, VLC must be restarted once.

### L31 — Normal VLC launch work-unit commit
Committed the reversible VLC launch configuration, installer/uninstaller tests, and README update as `4129e94` (`fix(vlc): enable tracking on normal launches`). No push was performed.

### L32 — User-reported empty history and live diagnosis
“Si, justo lo tengo abierto ahora revisa.”

While the user had an episode open, the live VLC process used the expected XDG config and had the media file open under a configured folder; the history JSON remained empty. Context7's VLC 3.0.24 Lua docs specify `vlc.input.item()`; the source called `vlc.player.item()`, so the API and mock were corrected test-first. Later live checks showed the installed script had that correction, but actual VLC remained without a recorded entry. An isolated real VLC run exposed the additional root cause recorded in L34.

### L33 — VLC current-input API correction commit
Committed the documented `vlc.input.item()` API correction and regression test as `ea7666c` (`fix(vlc): query current input through Lua API`). The full suite passed before commit. The installed user copy still needs this update installed before a live playback retest.

### L34 — User-reported continued empty history and real playback diagnosis
“nada”

“A ver ya pulse reproducir lo deje correr 10 segundos y nada”

VLC's 3.0.24 interface loader executes the Lua file's top-level code; defining `main()` alone does not start it. The source defined `main()` but never called it, so VLC discovered the script without polling playback. Changed the interface test to load the file the way VLC does; it failed before the fix because the playback loop never started. Added the top-level `main()` call and handled VLC's `Interrupted` sleep exception cleanly during shutdown. Extended the VLC smoke test to play a generated audio fixture with persisted startup settings and assert the JSON record; the isolated real VLC 3.0.24 probe wrote `Episode 01.wav` to the configured folder. Parent `tests/run.sh` and `git diff --check` pass. The user's currently installed copy still needs reinstalling from this updated checkout and a live retest.

### L35 — VLC playback loop work-unit commit
Committed the top-level loop start, clean VLC shutdown handling, real playback smoke test, and docs as `2335ca3` (`fix(vlc): start the playback tracking loop`). No push was performed.

### L36 — User-requested Spanish localization and source-management controls
“Perfecto ya funciona ahora vamos a ajustar los idiomas, solamente tenemos ingles agrega español tambien. porque me está saliendo en inglés tanto la notificación como los ajustes en noctalia. Ahora acá [Image 1] falta agregar la opción para que se desinstale y pueda refrescar.”

### L37 — Spanish localization implementation and verification
Added `translations/es.json` for all native folder-setting labels/descriptions and the notification title; the service now resolves the title with Noctalia's `noctalia.tr` active-locale helper. The service test failed before the implementation and verifies both English and Spanish notification titles afterward. The test runner checks required setting and notification translations in both locale files. `tests/run.sh` and `git diff --check` pass. Live Noctalia locale rendering is unverified.

### L38 — Spanish localization work-unit commit
Committed Spanish settings/notification translations and locale tests as `4a2aeb1` (`feat(noctalia): add Spanish translations`). No push was performed.

### L39 — Spanish localization task-document commit
Recorded S5 and its implementation commit in `2d554b1` (`docs(odd): record Spanish translation work`).

### L40 — User-reported uninstall and reinstall behavior
“Mira quedan cosas que quiero corregir. Desinstale el plugin con uninstall.sh, y quite la fuente en noctalia del plugin. Quedaron los archivos de configuración, Volvi a instalar y me aprece todo configurado, tanto la configuración de noctalia como el archivo que registra los capitulos, abro la carpeta y no funciona. Entonces al desinstalar que se desinstalen lo archivos de configuración también (puede ser opcional que se desinstale) se se eligio desinstalar sin eliminar los archivos de configuración, como tecnicamente está todo configurado porque quedaron los archivos pos debería funcionar otra vez.”

“Me parece bien tu propuesta, si tiene la flag remove-data que limpie todo me parece perfecto, incluso las carpetas donde guardamos la configuración para que no quede ni la carpeta vacia siquiera.”

### L41 — Uninstall/reinstall diagnosis
The uninstaller currently preserves `media-watcher.conf` and `media-watcher-state.json`; install only creates them when absent. The live state currently has five configured folders and three history entries, and the installed Lua interface includes playback-loop startup, but no VLC process was running during this check. Restarting VLC is necessary after reinstalling its interface files. No live playback failure was reproduced.

### L42 — S6 verification and durable regression probes
The independent verifier confirmed on isolated candidate/baseline copies that default uninstall preserves config/history byte-for-byte and reinstall reuses them; baseline and candidate default-uninstall output matched. With `--remove-data`, the candidate reset `folders` and `folder_1` through `folder_10` to their defaults, deleted only the two shared files and removed the now-empty directory, while preserving an unrelated sibling file. A failed reset kept both shared-file hashes unchanged; an unknown flag exited 2 without changing them. Parent added these probes to `tests/install_test.sh`; `tests/run.sh` and `git diff --check` pass. Live Noctalia IPC was not invoked because it would mutate the user's running settings. S1-S5 live Noctalia/VLC behavior remains unverified as already recorded.

### L43 — S6 work-unit commit
Committed the opt-in data purge, failure-safe regression probes, and uninstall documentation as `2eb2072` (`feat(uninstall): add optional data cleanup`). No push was performed.
