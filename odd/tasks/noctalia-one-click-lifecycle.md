# Noctalia one-click lifecycle integration
Objective: make enabling Media Watcher install its VLC integration and make Noctalia plugin removal clean up owned integration files, with optional data removal.
Branch: `feat/media-watcher-implementation`; delivery: `ask-on-risk`; test runner: `tests/run.sh`.

## Specs

### S1 — Plugin-managed VLC activation and removal
- User request: “Ahora como preparo el repositorio para que la experiencia sea one click ir a los ajustes de noctalia entrar a los plugins añadir la fuente desde git y que cuando se active se active todo por completo desde el plugin en noctalia como la integración de VLC para la deteción, y cuando presione en eliminar se elimine todo también dejando algo para marcar la opción remove data?”
- Implement the agreed local flow: after adding the repository as a Git source and enabling Media Watcher, Noctalia installs/enables the VLC tracking interface for ordinary VLC launches, while preserving unrelated VLC preferences and refusing unsafe conflicts.
- The materialized plugin directory and staged helper bundle must each be self-contained for installation and cleanup; lifecycle helpers must not assume files outside their package.
- Put the plugin README at the plugin directory root, outside `integration/`, so the add-on store can read it; the staged persistent helper must retain a README copy for repeat installation and cleanup.
- When focus returns to Luciole from another application, show the configured folder's last watched chapter; repeated active-window events while Luciole remains focused must not duplicate the notification.
- Remove the legacy `folders` Noctalia setting and its migration compatibility; numbered folder settings are the only plugin UI source for configured folders.
- When an enabled plugin is removed, clean up only Media Watcher-owned VLC integration artifacts and the external cleanup helper.
- Add a Noctalia setting, off by default, to opt into removing Media Watcher folder settings, shared configuration, and episode history on plugin removal. Without it, preserve data.
- Plugin lifecycle cleanup must be idempotent and offer a documented/manual retry path. Lifecycle callbacks cannot clean up an already-disabled plugin; preserve the previously agreed limitation and document that `./uninstall.sh` remains the fallback.
- Do not publish the Git source or change user data in the live environment.

## Tasks
- T1 — S1: Integrate activation/removal lifecycle, optional data-removal setting, helper packaging, docs, and isolated regression tests; route: inline; status: partial (README moved and committed; focus-return notification and legacy-setting removal pass project tests; plugin trash cleanup remains unverified; independent legacy-setting probe confirmed stale value exclusion and persisted config shape but its custom notification assertion was inconclusive); Risk: item 1 (optional deletion of non-rebuildable episode history), item 3 (plugin settings/lifecycle contract), item 5 (application files and environment integration); commits: `5ff4259`, `50ee2f0`, `8af71bb`, `ea0d5f9`; pending local changes.

## Log
### L1 — Original request
“Ahora como preparo el repositorio para que la experiencia sea one click ir a los ajustes de noctalia entrar a los plugins añadir la fuente desde git y que cuando se active se active todo por completo desde el plugin en noctalia como la integración de VLC para la deteción, y cuando presione en eliminar se elimine todo también dejando algo para marcar la opción remove data?”

### L2 — Accepted implementation boundary
“Si implementalo.”

Prior proposal accepted: enable installs VLC integration; plugin removal runs an external helper that removes owned integration and optionally clears settings/config/history through a disabled-by-default setting. If plugin removal happens while it is already disabled, lifecycle cleanup cannot run; the manual `./uninstall.sh --remove-data` path remains available.

### L3 — Implementation and focused verification
The service now launches a shell-safe argv helper on startup. The helper stages a version-matched copy of the existing install/uninstall scripts and VLC interface outside the plugin source, so Noctalia can remove the source without racing cleanup. The uninstall lifecycle launches that staged helper; an optional boolean setting selects `--remove-data`, and that mode now resets all plugin settings including the opt-in boolean. Focused tests cover lifecycle command routing, helper staging, default preservation, and opt-in cleanup using isolated XDG homes. `tests/run.sh` and `git diff --check` pass. Receipt-driven development remains globally disabled; no live source, plugin, VLC, Noctalia settings, or user data were changed.

### L4 — Independent lifecycle verification
The verifier's isolated probes passed: activation staged the helper and enabled normal VLC launch configuration; default removal preserved config/history byte-for-byte and retained a sibling sentinel; opt-in removal reset all 12 plugin fields and removed only owned data; failed Noctalia reset kept shared data and the helper available; invalid arguments exited 2 without state changes. Baseline/candidate default uninstaller output matched. Parent spot-checked `bash tests/plugin_lifecycle_test.sh` and `git diff --check`. The verifier initially invoked the new helper and test directly without `bash` and received exit 126 because the source scripts are not executable; both supported runtime/test paths invoke them with `bash`, and the corrected probes passed. Live Noctalia/VLC behavior remains unverified.

### L5 — S1 work-unit commit
Committed the lifecycle integration, optional data setting, helper bundle, docs, and isolated tests as `5ff4259` (`feat(noctalia): manage VLC through plugin lifecycle`). No push was performed.

### L6 — Live local-source removal probe
With the user's authorization, re-added local source `media-watcher-dev`, enabled `s74rk1113r/media-watcher`, and removed the source using Noctalia's source-removal command. Noctalia then listed neither the source nor plugin, but the persistent helper, all three VLC integration artifacts, shared configuration, and episode history remained. No user data was changed by the investigation after the failed cleanup. This shows that source removal did not complete lifecycle cleanup; whether Noctalia skipped `onExit("uninstall")` or the detached helper failed is not observable from the command result. This was source removal, not the per-plugin trash action; the trash action remains unverified. User has ruled out modifying Noctalia Shell. A live Noctalia log query returned no matching entries.

### L7 — User-reported Git-source activation failure and root cause
“Acabo de agregar el repositorio desde git y no me instaló la integración con vlc que sucede ??”

The Git source now appears in Noctalia and `s74rk1113r/media-watcher` is enabled. Its materialized `media-watcher/service.luau` contains the startup installer call, but running its materialized `plugin_lifecycle.sh install` reproduced `install: cannot stat .../materialized/Noctalia-media-watcher/install.sh`: Noctalia exports only the plugin directory, while the helper incorrectly looked for root-repository scripts outside that directory. Added a package-contained integration bundle and changed the lifecycle regression test to copy only `media-watcher/` before invoking it; the focused test passes. Parent disabled/re-enabled the plugin during diagnosis; VLC files/helper remain absent and user config/history were not deleted.

### L8 — Independent blocker and bounded correction
Independent verification found that the staged persistent helper itself lacked an `integration/` payload, so re-running its install mode failed. Added the exact installer/uninstaller/launch-config/VLC payload to the staged bundle and a regression probe that invokes the staged helper's install mode. The test first failed with “The plugin package is missing its VLC integration bundle.” A first implementation attempt then exposed self-copy (`install` source and destination were identical); guarded that copy, after which `bash tests/plugin_lifecycle_test.sh` passed. The single correction batch is complete; targeted independent recheck remains pending.

### L9 — Bounded recheck and parent spot check
Independent recheck confirmed materialized activation and staged-helper reinstall both exit 0; all five staged integration files match their payload; repeated install preserves config/history hashes; default staged uninstall removes only the helper/integration and preserves config/history. Parent reran `bash tests/plugin_lifecycle_test.sh` successfully and removed verifier scratch. No live activation was repeated. The earlier source-removal route remains unverified for plugin-row trash behavior, so S1 stays partial.

### L10 — User-requested README in the package
“Agrega el readme también al empaquetado.”

Added the repository README and MIT license to the plugin package and to the staged persistent helper. The docs matched, survived helper reinstall, and were removed with the helper without changing config/history. Parent spot-check `bash tests/plugin_lifecycle_test.sh` passed. Broader plugin-row trash/source-removal behavior remains unverified, so overall S1 stays partial.

### L11 — Move plugin README outside integration
“Ahora el readme sacalo de la carpeta integration y ponlo afuera que la tienda de complementos no lo puede leer desde la carpeta integration”

Moved the add-on README to `media-watcher/README.md`, the plugin directory root, and changed helper staging to take its README from the plugin root (or the staged helper on repeat install). Removed the README from `media-watcher/integration/` and its staged integration copy. Added regression assertions for the location and staged content. The location test failed before the move; the first full run caught a same-file copy during staged-helper reinstall, fixed by skipping the copy when source and destination are identical. `tests/run.sh` and `git diff --check` then passed.

### L12 — Return-to-Luciole notification
“Ahora está sucediendo que yo instalo el plugin abro luciole abro un capítulo cierro vlc dentro de luciole le doy atras y vuelvo a entrar y no me notifica, pero cierro todo vuelvo a abrir luciole la carpeta y entonces si me notifica, eso lo podemos corregir, antes de responderme haz el commit de lo ultimo que configuramos”

Committed the previously configured plugin-root README change as `ea0d5f9` before investigating this behavior, as requested. The notification service observed Luciole window creation and title changes but did not handle Hyprland `activewindow` events, so returning focus from VLC to an unchanged Luciole title could not trigger a notification. Added a focus-transition handler and tests: returning from another app notifies using the current configured folder; repeated active-window events while Luciole stays focused do not duplicate it. The regression assertion failed before implementation; `lua tests/noctalia_service_test.lua`, `tests/run.sh`, and `git diff --check` passed after the fix. This bug fix is local and uncommitted; the broader plugin-removal behavior remains unverified.

### L13 — Remove unused legacy folder setting
“Si hazlo porfa”

Removed the old `folders` setting from the manifest and its English/Spanish translation strings, and stopped reading `noctalia.getConfig("folders")` in the service. Numbered `folder_1` through `folder_10` remain the only UI sources. Added a stale-value regression fixture plus manifest/translation assertions. RED was observed for both the service behavior and manifest check. `lua tests/noctalia_service_test.lua`, `tests/run.sh`, and `git diff --check` pass. Independent verification confirmed no setting or translation remains, stale paths are excluded, shared config contains only the numbered paths, and history bytes remain unchanged. Its custom configured-folder notification assertion failed in the harness and could not be established independently; the project service test, including configured-folder notifications, passes. No product defect was reproduced. Risk: item 3 (removing a plugin setting contract). This change remains uncommitted.
