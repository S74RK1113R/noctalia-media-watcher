# Noctalia one-click lifecycle integration
Objective: make enabling Media Watcher install its VLC integration and make Noctalia plugin removal clean up owned integration files, with optional data removal.
Branch: `feat/media-watcher-implementation`; delivery: `ask-on-risk`; test runner: `tests/run.sh`.

## Specs

### S1 — Plugin-managed VLC activation and removal
- User request: “Ahora como preparo el repositorio para que la experiencia sea one click ir a los ajustes de noctalia entrar a los plugins añadir la fuente desde git y que cuando se active se active todo por completo desde el plugin en noctalia como la integración de VLC para la deteción, y cuando presione en eliminar se elimine todo también dejando algo para marcar la opción remove data?”
- Implement the agreed local flow: after adding the repository as a Git source and enabling Media Watcher, Noctalia installs/enables the VLC tracking interface for ordinary VLC launches, while preserving unrelated VLC preferences and refusing unsafe conflicts.
- When an enabled plugin is removed, clean up only Media Watcher-owned VLC integration artifacts and the external cleanup helper.
- Add a Noctalia setting, off by default, to opt into removing Media Watcher folder settings, shared configuration, and episode history on plugin removal. Without it, preserve data.
- Plugin lifecycle cleanup must be idempotent and offer a documented/manual retry path. Lifecycle callbacks cannot clean up an already-disabled plugin; preserve the previously agreed limitation and document that `./uninstall.sh` remains the fallback.
- Do not publish the Git source or change user data in the live environment.

## Tasks
- T1 — S1: Integrate activation/removal lifecycle, optional data-removal setting, helper packaging, docs, and isolated regression tests; route: inline; status: partial (live custom-source removal did not clean VLC/helper/config/history; root cause and host-side route unresolved); Risk: item 1 (optional deletion of non-rebuildable episode history), item 3 (plugin settings/lifecycle contract), item 5 (application files and environment integration); commit: `5ff4259`.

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
With the user's authorization, re-added local source `media-watcher-dev`, enabled `s74rk1113r/media-watcher`, and removed the source using Noctalia's source-removal command. Noctalia then listed neither the source nor plugin, but the persistent helper, all three VLC integration artifacts, shared configuration, and episode history remained. No user data was changed by the investigation after the failed cleanup. This shows that the source-removal path did not complete the lifecycle cleanup; whether Noctalia skipped `onExit("uninstall")` or the detached helper failed is not observable from the command result. The exact one-click flow remains partial; next route is to establish whether the Noctalia host can provide/await a plugin-uninstall action. A live Noctalia log query returned no matching entries.
