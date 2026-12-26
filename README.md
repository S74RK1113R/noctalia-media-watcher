# Noctalia Media Watcher

Media Watcher records the filename of each video when VLC starts playing it. When Luciole opens a configured series folder—or changes its window title to a different configured folder—Noctalia can notify you with the last recorded filename.

## Quick setup

1. From this repository, run:

   ```sh
   ./install.sh
   ```

   The installer places the Noctalia plugin and VLC Lua interface in the user data directory. It creates the config and state JSON files only when they do not already exist.

2. Enable the plugin in **Noctalia → Settings → Plugins**, or run:

   ```sh
   noctalia msg plugins enable local/media-watcher
   ```

3. Open the plugin settings and add the **absolute paths** of the series folders. Their final folder names must be unique. The plugin exports the list to `media-watcher.conf`.

4. Close any already-running VLC instance, then launch VLC with the additional Lua interface:

   ```sh
   vlc --extraintf luaintf --lua-intf media_watcher
   ```

5. Start an episode in VLC, then open its configured series folder in Luciole. A notification is shown only if VLC has recorded a filename for that folder.

## Files and state

| File | Owner | Contents |
| --- | --- | --- |
| `~/.config/noctalia-media-watcher/media-watcher.conf` | Noctalia plugin | JSON object with the configured folder paths |
| `~/.config/noctalia-media-watcher/media-watcher-state.json` | VLC Lua interface | JSON object keyed by full folder path; each value contains `last_chapter` |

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

An absent history entry means no episode has been recorded, so Noctalia sends no notification. VLC updates history only after playback starts and only for local files inside a configured folder. The exact filename, including its extension, is stored.

The plugin settings are the supported way to edit the folder list; `media-watcher.conf` is the JSON handoff that VLC reads. When `XDG_CONFIG_HOME` is set, both components use it instead of `~/.config`.

## Requirements and known limits

- Noctalia Shell 5.6.0 or newer (plugin API 54), Hyprland, Luciole, and VLC with Lua interface support.
- Luciole must show the folder name in its window title. The default `show_folder_in_title` behavior satisfies this.
- Two configured paths cannot end in the same folder name: Luciole's title does not provide the full path needed to distinguish them.
- Hyprland `openwindow` detects new Luciole windows; `windowtitlev2` detects title-changing navigation. Activating a view that keeps the same title in an existing window may not produce an event or notification.
- The VLC interface is an additional interface. The command above must be used when launching VLC unless the same options are configured in the user's normal launcher.
- VLC 3.0.24 and Noctalia 5.8.0 are the versions checked during development. Actual episode playback and live Noctalia notification behavior still need a user-session smoke test.

## Uninstall

Disable `local/media-watcher` in Noctalia first, then run:

```sh
./uninstall.sh
```

The uninstaller removes only the plugin files and VLC interface files managed by this project. It leaves unrelated files in those directories and preserves `media-watcher.conf` and `media-watcher-state.json`. If the ownership marker is missing or invalid, it refuses to remove the corresponding component.

## Checks

Run the local test suite with:

```sh
tests/run.sh
```

The suite uses isolated XDG directories for install/uninstall checks and, when VLC is installed, verifies that VLC can discover and load the Lua interface without playing user media.
