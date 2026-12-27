# Noctalia Media Watcher

Media Watcher records the filename of each local video when VLC, MPV, or Haruna starts playing it. When Luciole opens a configured series folder—or changes its window title to a different configured folder—Noctalia can notify you with the last recorded filename.

## Quick setup

1. In **Noctalia → Settings → Plugins → Sources**, choose **Add source** and select one source type:

   ```sh
   # Use this for the current local checkout (including an unmerged feature branch):
   noctalia msg plugins source add media-watcher-dev path "$HOME/Proyectos/noctalia-media-watcher"

   # Or use the private Git repository:
   noctalia msg plugins source add media-watcher git "YOUR_REPOSITORY_URL"
   ```

   Then enable **Media Watcher** in the plugin list, or run:

   ```sh
   noctalia msg plugins enable s74rk1113r/media-watcher
   ```

   Replace `YOUR_REPOSITORY_URL` with the private repository URL. Noctalia's documented Git source accepts a repository location but does not document a branch/ref setting; use the path source to test this checkout before its catalog is on the revision Noctalia fetches. Git source operations are non-interactive, so configure a working SSH or Git credential helper first.

2. Enabling the plugin detects `vlc`, `mpv`, and `haruna` executables available in `PATH` and installs every matching integration. Open **Noctalia → Settings → Plugins**, select the gear on **Media Watcher**, and use the ten **Series folder** fields to choose folders with Noctalia's native picker. Folder names at the end of the paths must be unique. Existing paths stay in **Legacy folder list (migration)** until you select them in the numbered fields and clear that legacy list.

3. Restart any detected player that was already open. Then open an episode from Luciole as usual. VLC loads its interface on normal launches; MPV loads its script from `mpv/scripts`; Haruna gets a startup custom command that loads the same script. A notification is shown only after a player records a filename for that configured folder.

## Files and state

| File | Owner | Contents |
| --- | --- | --- |
| `~/.config/noctalia-media-watcher/media-watcher.conf` | Noctalia service, from plugin folder settings | JSON object with the configured folder paths |
| `~/.config/noctalia-media-watcher/media-watcher-state.json` | VLC, MPV, or Haruna integration | JSON object keyed by full folder path; each value contains `last_chapter` |

The Noctalia source repository is indexed by `catalog.toml`; its `media-watcher/` plugin directory matches the `s74rk1113r/media-watcher` plugin ID. Noctalia handles source discovery, plugin activation, and updates. A path source reads this checkout without Git operations; a Git source fetches the repository. Because Noctalia materializes only the plugin directory, `media-watcher/README.md` is at the plugin root for the add-on store to display; `media-watcher/integration/` contains the installer, uninstaller, VLC launch configurator, VLC and MPV runtime assets, and license needed by the service. When the service starts, it stages a version-matched helper bundle under `XDG_DATA_HOME/noctalia-media-watcher/plugin-integration` so it remains available while Noctalia removes the plugin source.

Example configuration:

```json
{
  "folders": [
    "/home/user/Series/Serie A"
  ]
}
```

Example history:

```json
{
  "/home/user/Series/Serie A": {
    "last_chapter": "Episode 01.mkv"
  }
}
```

An absent history entry means no episode has been recorded, so Noctalia sends no notification. VLC, MPV, and Haruna update history only after playback starts and only for local files inside a configured folder. The exact filename, including its extension, is stored.

The Noctalia service synchronizes the ten native plugin folder settings to `media-watcher.conf`, which VLC reads. The legacy folder-list setting is retained for migration. When `XDG_CONFIG_HOME` is set, both components use it instead of `~/.config`.

## Requirements and known limits

- Noctalia Shell 5.6.0 or newer (plugin API 54), Hyprland, Luciole, and at least one supported player: VLC with Lua interface support, MPV, or Haruna.
- No external folder-picker helper is required; the plugin uses Noctalia's native folder settings.
- Luciole must show the folder name in its window title. The default `show_folder_in_title` behavior satisfies this.
- Two configured paths cannot end in the same folder name: Luciole's title does not provide the full path needed to distinguish them.
- Hyprland `openwindow` detects new Luciole windows; `windowtitlev2` detects title-changing navigation. Activating a view that keeps the same title in an existing window may not produce an event or notification.
- The installer detects native player executables named `vlc`, `mpv`, and `haruna` in `PATH`; Flatpak installations are not detected or configured. VLC's Lua interface is enabled without replacing a different selected interface. Haruna uses its `custom-commands.conf` startup command.
- Removing an enabled plugin removes only integrations owned by Media Watcher and preserves shared history by default. The **Remove configuration and history when uninstalling** setting is off by default; turn it on in the plugin settings to also clear its folder settings, shared files, and episode history. Disabling the plugin and removing it later cannot run the cleanup hook, so use the repository's `./uninstall.sh` (or `./uninstall.sh --remove-data`) as the retry path in that case.
- VLC 3.0.24 and Noctalia 5.8.0 are the versions checked during development. Actual episode playback and live Noctalia notification behavior still need a user-session smoke test.

## Uninstall

The plugin-removal setting above is the one-click cleanup path. For a disabled plugin, a failed cleanup, or manual maintenance, use the repository's uninstaller. By default, it removes the detected player integrations while preserving the shared folder configuration, episode history, and Noctalia folder settings. To also clear this plugin's saved folder settings and episode data, run:

```sh
./uninstall.sh --remove-data
```

The `--remove-data` option clears only the `s74rk1113r/media-watcher` Noctalia setting overrides, `media-watcher.conf`, and `media-watcher-state.json`; it removes the shared config directory if it is empty. The Noctalia shell must be running so its `config-set` IPC can reset the plugin settings. If that reset fails, the shared files are retained and the command can be retried. Neither mode removes the Noctalia plugin or its source; manage those through **Noctalia → Settings → Plugins**. The uninstaller restores VLC launch options only when they have not since been changed, and removes only its Haruna startup command.

## Checks

Run the local test suite with:

```sh
tests/run.sh
```

The suite uses isolated XDG directories for install/uninstall and all-player detection checks, verifies integration cleanup and VLC launch-setting preservation, and checks native folder-setting synchronization and migration. It also exercises the MPV-compatible recorder with deterministic player stubs.

## License

This project is distributed under the MIT License. See [LICENSE](LICENSE).
